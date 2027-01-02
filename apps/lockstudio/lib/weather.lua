-- Weather: IP locate, city lookup, multi-day offline cache, midnight battery-gated refresh, icons.
local M = {}
local CACHE = "weather_cache.json"

local LABELS = {
  [0] = "Clear", [1] = "Mostly Clear", [2] = "Partly Cloudy", [3] = "Overcast",
  [45] = "Fog", [48] = "Fog", [51] = "Drizzle", [53] = "Drizzle", [55] = "Drizzle",
  [61] = "Light Rain", [63] = "Rain", [65] = "Heavy Rain", [71] = "Light Snow",
  [73] = "Snow", [75] = "Heavy Snow", [77] = "Snow", [80] = "Showers",
  [81] = "Showers", [82] = "Heavy Rain", [85] = "Snow", [86] = "Snow",
  [95] = "Storm", [96] = "Storm", [99] = "Storm",
}

function M.codeLabel(c) return LABELS[math.floor(tonumber(c) or 0)] or "Cloudy" end

local function dkey(now)
  if not now or not now.valid then return nil end
  return string.format("%04d-%02d-%02d", now.year or 2026, now.month or 1, now.day or 1)
end

function M.loadCache(ctx)
  local raw = ctx.storage:read(CACHE)
  if not raw or #raw == 0 then return nil end
  local ok, d = pcall(ctx.json.decode, raw)
  return (ok and type(d) == "table") and d or nil
end

local function getJson(ctx, url, interactive)
  if not ctx.net then return nil, "no_net" end
  if interactive and ctx.net.keep_wifi then ctx.net:keep_wifi(180000) end
  local st = ctx.net:status()
  if not st or not st.connected then
    local okConn, reason = ctx.net:connect(15000)
    if not okConn then return nil, tostring(reason or "no_wifi") end
    if interactive and ctx.net.keep_wifi then ctx.net:keep_wifi(180000) end
  end
  st = nil
  if ctx.gc then ctx:gc() end
  local resp = nil
  ctx.net:request({ url = url, method = "GET", timeout_ms = 10000 }, function(_, r) resp = r end)
  if not resp then return nil, "request_failed" end
  if resp.error == "no_saved_wifi" or resp.error == "wifi_timeout" or resp.error == "low_memory" or
     resp.error == "permission_denied" then
    local e = resp.error; resp = nil; return nil, e
  end
  if resp.error == "no_network" then resp = nil; return nil, "no_wifi" end
  local okReq, status, body, errStr = resp.ok, tonumber(resp.status or 0), resp.body, resp.error
  resp = nil
  if not okReq or status ~= 200 or not body or #body == 0 then
    return nil, tostring(errStr or ("http_" .. tostring(status or 0)))
  end
  if ctx.gc then ctx:gc() end
  local ok, parsed = pcall(ctx.json.decode, body)
  body = nil
  if ctx.gc then ctx:gc() end
  if not ok or type(parsed) ~= "table" then
    return nil, (not ok and tostring(parsed):find("memory", 1, true)) and "low_memory" or "bad_json"
  end
  return parsed, nil
end

local function fmtCity(city, reg, lat, lon)
  city, reg = tostring(city or ""), tostring(reg or "")
  if #city > 0 and #reg > 0 then return city .. ", " .. reg end
  return (#city > 0) and city or string.format("%.2f,%.2f", lat, lon)
end

function M.locateByIp(ctx)
  -- Try plain HTTP first (zero wolfSSL TLS ~35 KB RAM spike on ESP32-C3).
  local d, err = getJson(ctx, "http://ip-api.com/json/?fields=status,lat,lon,city,region,countryCode", true)
  if err == "no_saved_wifi" or err == "wifi_timeout" or err == "low_memory" or err == "permission_denied" or
     err == "no_wifi" or err == "no_net" then
    return nil, err
  end
  if d and d.status == "success" then
    local lat, lon = tonumber(d.lat), tonumber(d.lon)
    if lat and lon then
      local city = fmtCity(d.city, d.region or d.countryCode, lat, lon)
      d = nil
      return { lat = lat, lon = lon, city = city, mode = "ip" }, nil
    end
  end
  d = nil
  if ctx.gc then ctx:gc() end
  local d2, err2 = getJson(ctx, "https://ipwho.is/", true)
  if d2 and d2.success ~= false then
    local lat, lon = tonumber(d2.latitude), tonumber(d2.longitude)
    if lat and lon then
      local city = fmtCity(d2.city, d2.region_code or d2.country_code, lat, lon)
      d2 = nil
      return { lat = lat, lon = lon, city = city, mode = "ip" }, nil
    end
  end
  d2 = nil
  return nil, err2 or err or "ip_fail"
end

function M.searchCity(ctx, q)
  q = tostring(q or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if #q < 2 then return nil, "short" end
  local enc = ctx.url and ctx.url:encode(q) or q:gsub(" ", "%%20")
  -- Plain HTTP primary avoids the ~35 KB wolfSSL TLS heap spike on ESP32-C3.
  local d, err = getJson(ctx, "http://geocoding-api.open-meteo.com/v1/search?name=" .. enc .. "&count=3&language=en&format=json", true)
  if not d and err ~= "no_saved_wifi" and err ~= "wifi_timeout" and err ~= "no_wifi" and err ~= "no_net" and err ~= "permission_denied" then
    d, err = getJson(ctx, "https://geocoding-api.open-meteo.com/v1/search?name=" .. enc .. "&count=3&language=en&format=json", true)
  end
  if not d then return nil, err end
  local out = {}
  if type(d.results) == "table" then
    for _, r in ipairs(d.results) do
      local lat, lon = tonumber(r.latitude), tonumber(r.longitude)
      if lat and lon then
        local nm, ad, cc = tostring(r.name or q), tostring(r.admin1 or ""), tostring(r.country_code or "")
        local lbl = (#ad > 0 and ad ~= nm) and (nm .. ", " .. ad) or (#cc > 0 and (nm .. ", " .. cc) or nm)
        out[#out + 1] = { lat = lat, lon = lon, city = lbl, mode = "city" }
      end
    end
  end
  d = nil
  if ctx.gc then ctx:gc() end
  if #out == 0 then return nil, "not_found" end
  return out, nil
end

function M.fetchForecast(ctx, cfg, bg)
  if not cfg.weather_lat or not cfg.weather_lon then return nil, "no_loc" end
  local days = math.max(1, math.min(14, math.floor(tonumber(cfg.weather_days) or 7)))
  local u = (cfg.weather_unit == "C") and "celsius" or "fahrenheit"
  -- Plain HTTP primary avoids the ~35 KB wolfSSL TLS heap spike on ESP32-C3.
  local qs = string.format(
    "api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,weather_code,relative_humidity_2m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&temperature_unit=%s&forecast_days=%d&timezone=auto",
    tonumber(cfg.weather_lat), tonumber(cfg.weather_lon), u, days)
  local d, err = getJson(ctx, "http://" .. qs, not bg)
  if not d and err ~= "no_saved_wifi" and err ~= "wifi_timeout" and err ~= "no_wifi" and err ~= "no_net" and err ~= "permission_denied" then
    d, err = getJson(ctx, "https://" .. qs, not bg)
  end
  if not d then return nil, err end
  local now = ctx.clock:now()
  local cur = type(d.current) == "table" and d.current or {}
  local dl = type(d.daily) == "table" and d.daily or {}
  local ts, cs, mx, mn, pm = dl.time or {}, dl.weather_code or {}, dl.temperature_2m_max or {}, dl.temperature_2m_min or {}, dl.precipitation_probability_max or {}
  local out = {}
  for i = 1, #ts do
    out[#out + 1] = {
      date = tostring(ts[i] or ""), code = math.floor(tonumber(cs[i]) or 0),
      hi = math.floor((tonumber(mx[i]) or 0) + 0.5), lo = math.floor((tonumber(mn[i]) or 0) + 0.5),
      rain = math.floor((tonumber(pm[i]) or 0) + 0.5),
    }
  end
  local cache = {
    city = tostring(cfg.weather_city or ""), unit = (cfg.weather_unit == "C") and "C" or "F",
    fetched_date = dkey(now) or (out[1] and out[1].date or ""),
    fetched_epoch = (now and now.valid) and (now.epoch_sec or 0) or 0,
    current_temp = math.floor((tonumber(cur.temperature_2m) or (out[1] and out[1].hi or 0)) + 0.5),
    current_code = math.floor(tonumber(cur.weather_code) or (out[1] and out[1].code or 0)),
    humidity = math.floor((tonumber(cur.relative_humidity_2m) or 0) + 0.5),
    days = out,
  }
  d, cur, dl, ts, cs, mx, mn, pm = nil, nil, nil, nil, nil, nil, nil, nil
  if ctx.gc then ctx:gc() end
  local ok, raw = pcall(ctx.json.encode, cache)
  if ok and type(raw) == "string" then ctx.storage:write(CACHE, raw) end
  raw = nil
  if ctx.gc then ctx:gc() end
  return cache, nil
end

function M.maybeAutoRefresh(ctx, cfg, hasWeather)
  if not hasWeather or not cfg.weather_lat or not cfg.weather_lon or cfg.weather_refresh == "manual" then return false end
  local b = ctx.device:battery()
  local minB = tonumber(cfg.weather_min_batt) or 30
  if b and not b.charging and (tonumber(b.percent) or 0) <= minB then return false end
  local now = ctx.clock:now()
  if not now or not now.valid then return false end
  local today = dkey(now)
  local c = M.loadCache(ctx)
  local due = false
  if not c or type(c.days) ~= "table" or #c.days == 0 then
    due = true
  elseif cfg.weather_refresh == "every_6h" then
    due = ((now.epoch_sec or 0) - (tonumber(c.fetched_epoch) or 0)) >= 21600
  else
    local hasToday = false
    for _, dd in ipairs(c.days) do if dd.date == today then hasToday = true; break end end
    due = (now.hour == 0 and c.fetched_date ~= today) or (not hasToday)
  end
  if not due then return false end
  return M.fetchForecast(ctx, cfg, true) ~= nil
end

function M.resolveDisplay(c, now)
  if not c or type(c.days) ~= "table" or #c.days == 0 then return nil end
  local today, idx, exact = dkey(now), 1, false
  if today then
    for i, dd in ipairs(c.days) do if dd.date == today then idx = i; exact = true; break end end
  end
  local e = c.days[idx]
  local live = (today ~= nil and c.fetched_date == today)
  local up = {}
  for i = idx + 1, math.min(#c.days, idx + 4) do up[#up + 1] = c.days[i] end
  return {
    city = c.city or "", unit = c.unit or "F",
    temp = live and c.current_temp or e.hi, code = live and c.current_code or e.code,
    label = M.codeLabel(live and c.current_code or e.code),
    hi = e.hi, lo = e.lo, rain = e.rain, humidity = live and c.humidity or nil,
    isLiveToday = live, exactToday = exact, daysLeft = #c.days - idx, upcoming = up,
  }
end

function M.drawIcon(g, x, y, sz, code, ui)
  local fg, bg = (ui and ui.fg) or "black", (ui and ui.bg) or "white"
  code = math.floor(tonumber(code) or 0)
  local cx, cy, r = math.floor(x + sz / 2), math.floor(y + sz / 2), math.max(5, math.floor(sz * 0.23))
  local function sun(sx, sy, sr)
    g:circle(sx, sy, sr, { fill = false, thickness = 2, color = fg })
    local r1, r2 = sr + 3, sr + math.max(5, math.floor(sz * 0.14))
    for i = 0, 7 do
      local a = i * math.pi / 4
      g:line(math.floor(sx + math.cos(a) * r1 + 0.5), math.floor(sy + math.sin(a) * r1 + 0.5),
        math.floor(sx + math.cos(a) * r2 + 0.5), math.floor(sy + math.sin(a) * r2 + 0.5), { thickness = 2, color = fg })
    end
  end
  local function cloud(bx, by, bw, bh)
    local cr = math.max(5, math.floor(bh * 0.44))
    local ty = by + math.floor(bh * 0.36)
    local th = math.floor(bh * 0.64)
    g:round_rect(bx, ty, bw, th, cr, { fill = true, color = bg })
    g:circle(bx + math.floor(bw * 0.35), by + math.floor(bh * 0.38), cr, { fill = true, color = bg })
    g:circle(bx + math.floor(bw * 0.64), by + math.floor(bh * 0.46), math.max(4, cr - 2), { fill = true, color = bg })
    g:circle(bx + math.floor(bw * 0.35), by + math.floor(bh * 0.38), cr, { thickness = 2, color = fg })
    g:circle(bx + math.floor(bw * 0.64), by + math.floor(bh * 0.46), math.max(4, cr - 2), { thickness = 2, color = fg })
    g:round_rect(bx, ty, bw, th, cr, { thickness = 2, color = fg })
    g:rect(bx + 4, by + math.floor(bh * 0.42), bw - 8, math.floor(bh * 0.48), { fill = true, color = bg })
  end
  if code <= 1 then sun(cx, cy, r)
  elseif code == 2 then
    sun(cx - math.floor(sz * 0.14), cy - math.floor(sz * 0.14), math.max(4, r - 2))
    cloud(x + math.floor(sz * 0.18), y + math.floor(sz * 0.32), math.floor(sz * 0.72), math.floor(sz * 0.44))
  elseif code == 3 then
    cloud(x + math.floor(sz * 0.10), y + math.floor(sz * 0.24), math.floor(sz * 0.80), math.floor(sz * 0.50))
  elseif code == 45 or code == 48 then
    for i = 0, 3 do
      local p = (i % 2 == 0) and 4 or 10
      g:line(x + p, y + math.floor(sz * (0.26 + i * 0.15)), x + sz - p, y + math.floor(sz * (0.26 + i * 0.15)), { thickness = 2, color = fg })
    end
  elseif (code >= 71 and code <= 77) or code == 85 or code == 86 then
    cloud(x + math.floor(sz * 0.12), y + math.floor(sz * 0.10), math.floor(sz * 0.76), math.floor(sz * 0.46))
    for i = 0, 2 do g:circle(x + math.floor(sz * (0.26 + i * 0.24)), y + math.floor(sz * 0.76), 2, { fill = true, color = fg }) end
  elseif code >= 95 then
    cloud(x + math.floor(sz * 0.12), y + math.floor(sz * 0.08), math.floor(sz * 0.76), math.floor(sz * 0.44))
    local bx, by = cx + 2, y + math.floor(sz * 0.54)
    g:polyline({ { bx, by }, { bx - 6, by + 10 }, { bx + 2, by + 10 }, { bx - 4, by + 20 } }, { thickness = 2, color = fg })
  else
    cloud(x + math.floor(sz * 0.12), y + math.floor(sz * 0.08), math.floor(sz * 0.76), math.floor(sz * 0.45))
    local ry = y + math.floor(sz * 0.62)
    for i = 0, 2 do
      local rx = x + math.floor(sz * (0.28 + i * 0.22))
      g:line(rx, ry, rx - 3, ry + math.floor(sz * 0.22), { thickness = 2, color = fg })
    end
  end
end

local WDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local function wdayOf(ds)
  local y, m, d = tostring(ds or ""):match("^(%d+)%-(%d+)%-(%d+)$")
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not y or not m or not d then return "" end
  local t = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
  if m < 3 then y = y - 1 end
  return WDAYS[(y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) + t[m] + d) % 7 + 1] or ""
end

function M.drawCard(ctx, g, x, y, w, h, _, now, ui)
  local fg = ui.fg or "black"
  local sm = (w < 260)
  local info = M.resolveDisplay(M.loadCache(ctx), now)
  local hdr = (info and not sm and #info.city > 0) and ui.clip(g, "WEATHER - " .. info.city, "small", w - 108, true) or "WEATHER"
  local badge = info and (info.isLiveToday and ((info.daysLeft + 1) .. "d cache") or (info.exactToday and "Offline" or "Cached")) or ""
  ui.card(g, x, y, w, h, hdr, badge)
  local ix, iy, iw, ih = x + 12, y + 34, w - 24, h - 42
  if not info then
    g:text(ix, iy + 8, "Weather not set", { font = "medium", bold = true, color = fg })
    g:text_box(ix, iy + 34, iw, ih - 34, "Open Weather Setup to IP locate or pick a city.", { font = "small", color = fg })
    return
  end
  local deg = "°" .. info.unit
  if sm then
    M.drawIcon(g, ix, iy + 2, 42, info.code, ui)
    g:text(ix + 48, iy + 4, info.temp .. deg, { font = "large", bold = true, color = fg })
    g:text(ix + 48, iy + 30, ui.clip(g, info.label, "small", iw - 48, false), { font = "small", color = fg })
    g:text(ix, iy + 56, ui.clip(g, string.format("H:%d° L:%d° %d%%", info.hi, info.lo, info.rain), "small", iw, false), { font = "small", color = fg })
    if #info.city > 0 and ih >= 92 then g:text(ix, iy + 76, ui.clip(g, info.city, "small", iw, true), { font = "small", bold = true, color = fg }) end
    if #info.upcoming > 0 and ih >= 116 then
      local nx = info.upcoming[1]
      g:text(ix, iy + 96, ui.clip(g, string.format("%s %d°/%d° %d%%", wdayOf(nx.date), nx.hi, nx.lo, nx.rain), "small", iw, false), { font = "small", color = fg })
    end
    return
  end
  local isz = (ih >= 145) and 54 or 46
  M.drawIcon(g, ix, iy + 2, isz, info.code, ui)
  local tx = ix + isz + 14
  g:text(tx, iy + 2, ui.clip(g, string.format("%d%s  %s", info.temp, deg, info.label), "large", iw - isz - 14, true), { font = "large", bold = true, color = fg })
  local sub = string.format("H %d%s | L %d%s | Rain %d%%", info.hi, deg, info.lo, deg, info.rain)
  if info.humidity and info.humidity > 0 then sub = sub .. " | RH " .. info.humidity .. "%" end
  g:text(tx, iy + 32, ui.clip(g, sub, "small", iw - isz - 14, false), { font = "small", color = fg })
  if #info.upcoming > 0 and ih >= 95 then
    local fy, n = iy + isz + 12, math.min(4, #info.upcoming)
    local cw = math.floor(iw / n)
    g:line(ix, fy - 4, ix + iw, fy - 4, { thickness = 1, color = fg })
    for i = 1, n do
      local d, cx = info.upcoming[i], ix + (i - 1) * cw
      if i > 1 then g:line(cx - 4, fy, cx - 4, y + h - 10, { thickness = 1, color = fg }) end
      g:text(cx + 2, fy + 2, wdayOf(d.date), { font = "small", bold = true, color = fg })
      g:text(cx + 2, fy + 20, string.format("%d°/%d°", d.hi, d.lo), { font = "medium", bold = true, color = fg })
      if ih >= 132 then g:text(cx + 2, fy + 44, d.rain .. "% rain", { font = "small", color = fg }) end
    end
  end
end

return M

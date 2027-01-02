-- Lightweight network-only weather module for Lockscreen Studio (~3.3 KB).
-- Loaded on demand during Weather Setup / midnight sync so the 11 KB vector
-- icon & card renderer stays out of RAM while ESP32-C3 Wi-Fi is active.
local M = {}
local CACHE = "weather_cache.json"

local function dkey(now)
  if not now or not now.valid then return nil end
  return string.format("%04d-%02d-%02d", now.year or 2026, now.month or 1, now.day or 1)
end

local function loadCache(ctx)
  local raw = ctx.storage:read(CACHE)
  if not raw or #raw == 0 then return nil end
  local ok, d = pcall(ctx.json.decode, raw)
  return (ok and type(d) == "table") and d or nil
end

local function isFatalNetErr(err)
  return err == "no_saved_wifi" or err == "wifi_timeout" or err == "permission_denied" or
         err == "no_wifi" or err == "no_net" or
         (type(err) == "string" and err:sub(1, 10) == "low_memory")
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
  if isFatalNetErr(resp.error) then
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
    return nil, (not ok and tostring(parsed):find("memory", 1, true)) and "low_memory_json" or "bad_json"
  end
  return parsed, nil
end

local function fmtCity(city, reg, lat, lon)
  city, reg = tostring(city or ""), tostring(reg or "")
  if #city > 0 and #reg > 0 then return city .. ", " .. reg end
  return (#city > 0) and city or string.format("%.2f,%.2f", lat, lon)
end

function M.parseIpPrimary(d)
  if type(d) == "table" and d.status == "success" then
    local lat, lon = tonumber(d.lat), tonumber(d.lon)
    if lat and lon then
      return { lat = lat, lon = lon, city = fmtCity(d.city, d.region or d.countryCode, lat, lon), mode = "ip" }
    end
  end
  return nil
end

function M.parseIpFallback(d)
  if type(d) == "table" and d.success ~= false then
    local lat, lon = tonumber(d.latitude), tonumber(d.longitude)
    if lat and lon then
      return { lat = lat, lon = lon, city = fmtCity(d.city, d.region_code or d.country_code, lat, lon), mode = "ip" }
    end
  end
  return nil
end

function M.parseCityResults(d, q)
  local out = {}
  if type(d) == "table" and type(d.results) == "table" then
    for _, r in ipairs(d.results) do
      local lat, lon = tonumber(r.latitude), tonumber(r.longitude)
      if lat and lon then
        local nm, ad, cc = tostring(r.name or q), tostring(r.admin1 or ""), tostring(r.country_code or "")
        local lbl = (#ad > 0 and ad ~= nm) and (nm .. ", " .. ad) or (#cc > 0 and (nm .. ", " .. cc) or nm)
        out[#out + 1] = { lat = lat, lon = lon, city = lbl, mode = "city" }
      end
    end
  end
  return out
end

function M.forecastUrl(cfg)
  if not cfg.weather_lat or not cfg.weather_lon then return nil, "no_loc" end
  local days = math.max(1, math.min(14, math.floor(tonumber(cfg.weather_days) or 7)))
  local u = (cfg.weather_unit == "C") and "celsius" or "fahrenheit"
  return string.format(
    "http://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,weather_code,relative_humidity_2m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&temperature_unit=%s&forecast_days=%d&timezone=auto",
    tonumber(cfg.weather_lat), tonumber(cfg.weather_lon), u, days)
end

function M.saveForecastData(ctx, cfg, d)
  if type(d) ~= "table" then return nil, "bad_json" end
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
  local ok, raw = pcall(ctx.json.encode, cache)
  if ok and type(raw) == "string" then ctx.storage:write(CACHE, raw) end
  return cache, nil
end

function M.locateByIp(ctx)
  local d, err = getJson(ctx, "http://ip-api.com/json/?fields=status,lat,lon,city,region,countryCode", true)
  if isFatalNetErr(err) then return nil, err end
  local loc = M.parseIpPrimary(d)
  d = nil
  if loc then return loc, nil end
  if ctx.gc then ctx:gc() end
  local d2, err2 = getJson(ctx, "http://ipwho.is/", true)
  loc = M.parseIpFallback(d2)
  d2 = nil
  if loc then return loc, nil end
  return nil, err2 or err or "ip_fail"
end

function M.searchCity(ctx, q)
  q = tostring(q or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if #q < 2 then return nil, "short" end
  local enc = ctx.url and ctx.url:encode(q) or q:gsub(" ", "%%20")
  local d, err = getJson(ctx, "http://geocoding-api.open-meteo.com/v1/search?name=" .. enc .. "&count=3&language=en&format=json", true)
  if not d then return nil, err end
  local out = M.parseCityResults(d, q)
  d = nil
  if ctx.gc then ctx:gc() end
  if #out == 0 then return nil, "not_found" end
  return out, nil
end

function M.fetchForecast(ctx, cfg, bg)
  local url, uerr = M.forecastUrl(cfg)
  if not url then return nil, uerr end
  local d, err = getJson(ctx, url, not bg)
  if not d then return nil, err end
  local cache, cerr = M.saveForecastData(ctx, cfg, d)
  d = nil
  if ctx.gc then ctx:gc() end
  return cache, cerr
end

function M.maybeAutoRefresh(ctx, cfg, hasWeather)
  if not hasWeather or not cfg.weather_lat or not cfg.weather_lon or cfg.weather_refresh == "manual" then return false end
  local b = ctx.device:battery()
  local minB = tonumber(cfg.weather_min_batt) or 30
  if b and not b.charging and (tonumber(b.percent) or 0) <= minB then return false end
  local now = ctx.clock:now()
  if not now or not now.valid then return false end
  local today = dkey(now)
  local c = loadCache(ctx)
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

return M

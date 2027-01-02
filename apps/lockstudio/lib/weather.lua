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

-- Network helpers live in lib/weather_net.lua so Weather Setup never loads the
-- 11 KB icon/card drawing code while ESP32-C3 Wi-Fi is active.
function M.locateByIp(ctx) return require("lib/weather_net").locateByIp(ctx) end
function M.searchCity(ctx, q) return require("lib/weather_net").searchCity(ctx, q) end
function M.fetchForecast(ctx, cfg, bg) return require("lib/weather_net").fetchForecast(ctx, cfg, bg) end
function M.maybeAutoRefresh(ctx, cfg, hasWeather) return require("lib/weather_net").maybeAutoRefresh(ctx, cfg, hasWeather) end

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

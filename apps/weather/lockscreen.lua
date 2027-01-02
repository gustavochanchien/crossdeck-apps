local W, H, MAX_W, SLACK = 480, 800, 3600, 120
local DAYS = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }
local SHAPE = { 0.1, 1, 0.9, 1, 1, 0.75, 0.88, 0.45, 0.68, 0.42, 0.6, 0.1, 0.35, 0.05, 0.22, 0.35, 0.05, 0.5, 0, 0.8, 0.1, 1 }
local SEG = { ['0'] = 'abcdef', ['1'] = 'bc', ['2'] = 'abged', ['3'] = 'abgcd', ['4'] = 'fgbc', ['5'] = 'afgcd', ['6'] = 'afgedc', ['7'] = 'abc', ['8'] = 'abcdefg', ['9'] = 'abcdfg', ['-'] = 'g' }
local pend, asked, hold = false, false, false

local function sread(n) local a = ctx.storage; if not a then return nil end; local o, s = pcall(a.read, a, n); return (o and type(s) == 'string') and s or nil end
local function swrite(n, s) local a = ctx.storage; if a then pcall(a.write, a, n, s) end end
local function gf(n) return ctx.fonts and ctx.fonts[n] end
local function nsec() local c = ctx.clock; local o, t = c and pcall(c.now, c) or false, nil; return (o and type(t) == 'table' and tonumber(t.epoch_sec)) and math.floor(tonumber(t.epoch_sec)) or 0, t end
local function rnd(x) return x and math.floor(x + 0.5) or nil end

local function wx_kind(c)
  c = tonumber(c) or 0
  if c == 0 then return 'sun', 'Clear' elseif c == 1 then return 'sun', 'Mainly clear'
  elseif c == 2 then return 'partly', 'Partly cloudy' elseif c == 3 then return 'cloud', 'Overcast'
  elseif c == 45 or c == 48 then return 'fog', 'Fog' elseif c >= 51 and c <= 57 then return 'rain', 'Drizzle'
  elseif c >= 61 and c <= 67 then return 'rain', c >= 65 and 'Heavy rain' or 'Rain'
  elseif c >= 71 and c <= 77 then return 'snow', 'Snow' elseif c >= 80 and c <= 82 then return 'rain', 'Showers'
  elseif c == 85 or c == 86 then return 'snow', 'Snow showers' elseif c >= 95 then return 'storm', 'Thunderstorm' end
  return 'cloud', 'Cloudy'
end
local function wday(dt)
  local y, m, d = dt:match('^(%d+)-(%d+)-(%d+)')
  y, m, d = tonumber(y), tonumber(m), tonumber(d); if not y then return '' end
  if m < 3 then y, m = y - 1, m + 12 end
  return DAYS[((d + (13 * (m + 1)) // 5 + y + y // 4 - y // 100 + y // 400) % 7 + 6) % 7 + 1]
end
local function parse_cache(tx)
  if not tx then return nil end
  local t = {}; for k, v in tx:gmatch('([%w_]+)=([^\n]*)') do t[k] = v end
  if not t.place then return nil end
  local f = { place = t.place, unit = t.unit or 'C', updated = tonumber(t.updated), now_t = tonumber(t.now_t), now_code = tonumber(t.now_code) or 0, days = {} }
  for k = 0, 6 do
    local v = t['d' .. k]
    if v then local a, b, c, d, e = v:match('^([^;]*);([^;]*);([^;]*);([^;]*);([^;]*)$'); if a then f.days[#f.days + 1] = { date = a, code = tonumber(b) or 0, lo = tonumber(c), hi = tonumber(d), rain = tonumber(e) } end end
  end
  return f
end
local function cache_text(d, pl, un, nw)
  local c = d.current or {}
  local o = { 'place=' .. pl, 'unit=' .. un, 'updated=' .. nw, 'now_t=' .. (rnd(c.temperature_2m) or ''),
              'now_feel=' .. (rnd(c.apparent_temperature) or ''), 'now_code=' .. (c.weather_code or 0),
              'now_hum=' .. (rnd(c.relative_humidity_2m) or ''), 'now_wind=' .. (rnd(c.wind_speed_10m) or '') }
  local h = d.hourly or {}; local ts = h.time or {}
  local cu, fi = tostring(c.time or ''):sub(1, 13), 1
  for i, t in ipairs(ts) do if tostring(t):sub(1, 13) >= cu then fi = i; break end end
  for k = 0, 11 do local i = fi + k; if ts[i] then o[#o + 1] = 'h' .. k .. '=' .. tostring(ts[i]):sub(12, 16) .. ';' .. (rnd((h.temperature_2m or {})[i]) or '') .. ';' .. ((h.precipitation_probability or {})[i] or '') .. ';' .. ((h.weather_code or {})[i] or 0) end end
  local dd = d.daily or {}
  for i, t in ipairs(dd.time or {}) do o[#o + 1] = 'd' .. (i - 1) .. '=' .. t .. ';' .. ((dd.weather_code or {})[i] or 0) .. ';' .. (rnd((dd.temperature_2m_min or {})[i]) or '') .. ';' .. (rnd((dd.temperature_2m_max or {})[i]) or '') .. ';' .. ((dd.precipitation_probability_max or {})[i] or '') end
  return table.concat(o, '\n')
end

local function dcloud(g, cx, cy, w)
  local h, p = w * 0.55, {}
  for i = 1, #SHAPE, 2 do p[#p + 1] = math.floor(cx + SHAPE[i] * w); p[#p + 1] = math.floor(cy + SHAPE[i + 1] * h) end
  g:polyline(p)
end
local function dicon(g, kd, x, y, s)
  if kd == 'sun' then
    local cx, cy, r = x + s // 2, y + s // 2, s // 5
    g:circle(cx, cy, r); g:circle(cx, cy, r - 1)
    for k = 0, 7 do local a = k * 0.7854; g:line(math.floor(cx + math.cos(a) * r * 1.5), math.floor(cy + math.sin(a) * r * 1.5), math.floor(cx + math.cos(a) * r * 2.2), math.floor(cy + math.sin(a) * r * 2.2)) end
  elseif kd == 'partly' then
    local cx, cy, r = x + s * 0.35, y + s * 0.3, s // 7; g:circle(math.floor(cx), math.floor(cy), r)
    for k = 0, 4 do local a = (0.75 + k * 0.25) * 3.1416; g:line(math.floor(cx + math.cos(a) * r * 1.5), math.floor(cy + math.sin(a) * r * 1.5), math.floor(cx + math.cos(a) * r * 2.2), math.floor(cy + math.sin(a) * r * 2.2)) end
    dcloud(g, x + s * 0.2, y + s * 0.35, s * 0.75)
  elseif kd == 'fog' then
    for k = 0, 3 do g:line(x + s // 8 + (k % 2) * 6, y + s // 3 + k * s // 8, x + s - s // 8 - (k % 2) * 6, y + s // 3 + k * s // 8) end
  else
    dcloud(g, x + s * 0.08, y + s * 0.12, s * 0.84)
    local by = math.floor(y + s * 0.72)
    if kd == 'rain' then for k = 0, 2 do local lx = math.floor(x + s * (0.3 + k * 0.2)); g:line(lx, by, lx - 5, by + s // 5) end
    elseif kd == 'snow' then for k = 0, 2 do local lx = math.floor(x + s * (0.3 + k * 0.2)); g:line(lx - 4, by + 6, lx + 4, by + 6); g:line(lx, by + 2, lx, by + 10) end
    elseif kd == 'storm' then local lx = math.floor(x + s * 0.5); g:polyline({ lx + 4, by - 2, lx - 6, by + s // 8, lx + 4, by + s // 8, lx - 6, by + s // 4 }) end
  end
end
local function bnum(g, s, x, y, h)
  local w, t, hf, OF = h // 2, math.max(4, h // 10), h // 2, { fill = true }
  for ch in s:gmatch('.') do
    local sg = SEG[ch]
    if sg then
      for c in sg:gmatch('.') do
        if c == 'a' then g:rect(x, y, w, t, OF) elseif c == 'b' then g:rect(x + w - t, y, t, hf, OF)
        elseif c == 'c' then g:rect(x + w - t, y + hf, t, h - hf, OF) elseif c == 'd' then g:rect(x, y + h - t, w, t, OF)
        elseif c == 'e' then g:rect(x, y + hf, t, h - hf, OF) elseif c == 'f' then g:rect(x, y, t, hf, OF)
        elseif c == 'g' then g:rect(x, y + hf - t // 2, w, t, OF) end
      end
      x = x + w + t * 2
    end
  end
  return x
end

local function try_ref(fc)
  if asked or not ctx.net then return end
  local t = {}; for k, v in (sread('settings.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = v end
  local lat, lon = tonumber(t.lat), tonumber(t.lon); if not lat then return end
  asked = true
  local un = t.unit == 'F' and 'F' or 'C'
  local u = 'https://api.open-meteo.com/v1/forecast?latitude=' .. lat .. '&longitude=' .. lon ..
    '&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m&hourly=temperature_2m,precipitation_probability,weather_code' ..
    '&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&forecast_days=4&timezone=auto&wind_speed_unit=kmh' .. (un == 'F' and '&temperature_unit=fahrenheit' or '')
  local ok, j = pcall(ctx.net.request, ctx.net, { url = u, method = 'GET', timeout_ms = 30000 }, function(_, r)
    pend = false
    if type(r) == 'table' and type(r.body) == 'string' and r.ok ~= false then
      local cd = tonumber(r.status) or tonumber(r.code)
      if not cd or cd < 400 then
        local okj, d = ctx.json and pcall(ctx.json.decode, ctx.json, r.body) or false, nil
        if okj and type(d) == 'table' then swrite('forecast.txt', cache_text(d, t.name or fc.place, un, nsec())) end
      end
    end
    ctx:invalidate()
  end)
  pend = ok and j ~= nil
end

function on_draw(_, g)
  if not g then return end
  g:clear(0)
  local fl, fm, fs = gf('large'), gf('medium'), gf('small')
  local fc = parse_cache(sread('forecast.txt'))
  if not fc then g:text(24, 380, 'Weather: open the app once to choose a place.', { font = fm })
  else
    local nw, tm = nsec()
    local age = nw - (fc.updated or 0)
    g:text(24, 24, fc.place, { font = fl })
    local kd, tx = wx_kind(fc.now_code)
    local x = bnum(g, fc.now_t and tostring(fc.now_t) or '-', 24, 90, 150)
    g:text(x + 4, 86, '°' .. fc.unit, { font = fl })
    dicon(g, kd, W - 190, 80, 170)
    g:text(24, 262, tx, { font = fl })
    local d1 = fc.days[1]
    if d1 then g:text(24, 302, 'Today ' .. (d1.lo or '-') .. '° / ' .. (d1.hi or '-') .. '°   rain ' .. (d1.rain or 0) .. '%', { font = fm }) end
    g:line(24, 346, W - 24, 346)
    for k = 2, math.min(4, #fc.days) do
      local d, y = fc.days[k], 366 + (k - 2) * 110
      g:text(24, y + 30, wday(d.date), { font = fl })
      dicon(g, (wx_kind(d.code)), 140, y, 90)
      g:text(260, y + 30, (d.lo or '-') .. '° / ' .. (d.hi or '-') .. '°', { font = fl })
      g:text(260, y + 66, 'rain ' .. (d.rain or 0) .. '%', { font = fs })
    end
    if tm and tonumber(tm.hour) then
      local wl = tonumber(tm.hour) * 3600 + (tonumber(tm.minute) or 0) * 60 + (tonumber(tm.second) or 0) - age
      local ds = -(wl // 86400); local hm = string.format('%02d:%02d', wl % 86400 // 3600, wl % 3600 // 60)
      g:text(24, H - 40, ds <= 0 and ('updated ' .. hm) or (ds == 1 and ('updated yesterday ' .. hm) or ('updated ' .. ds .. ' days ago')), { font = fs })
    end
  end
  if not pend and not hold and ctx.lock then pcall(ctx.lock.done, ctx.lock) end
end

function on_load()
  local fc = parse_cache(sread('forecast.txt'))
  local ev = (tonumber((sread('settings.txt') or ''):match('every=(%d+)')) or 60) * 60
  local nw, tm = nsec()
  if fc and ev > 0 then
    if nw - (fc.updated or 0) >= ev - SLACK then try_ref(fc)
    elseif tm and tm.valid and tonumber(tm.year) and fc.days[1] and fc.days[1].date < string.format('%04d-%02d-%02d', tm.year, tm.month, tm.day) then try_ref(fc) end
  end
  local lk = ctx.lock
  if lk and lk.reason == 'timer' and tm and tonumber(tm.hour) then
    local iv = tonumber(lk.interval_sec) or MAX_W
    local rem = (iv - (tonumber(tm.hour) * 3600 + (tonumber(tm.minute) or 0) * 60 + (tonumber(tm.second) or 0)) % iv) % iv
    if rem > 0 and rem <= SLACK then
      local ok, tmr = pcall(ctx.after, ctx, (rem + 2) * 1000, function() hold = false; ctx:invalidate() end)
      hold = ok and tmr ~= nil
    end
  end
  if lk then pcall(lk.set_interval, lk, (fc and ev > 0) and math.min(ev, MAX_W) or MAX_W) end
end
function on_tick() end
function on_input() return false end

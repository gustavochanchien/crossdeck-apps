local W, H, BY, BH, STALE = 480, 800, 704, 64, 1800
local UA = 'XteinkLicoriceWeather/1.0'
local DAYS = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }
local SHAPE = { 0.1, 1, 0.9, 1, 1, 0.75, 0.88, 0.45, 0.68, 0.42, 0.6, 0.1, 0.35, 0.05, 0.22, 0.35, 0.05, 0.5, 0, 0.8, 0.1, 1 }
local SEG = { ['0'] = 'abcdef', ['1'] = 'bc', ['2'] = 'abged', ['3'] = 'abgcd', ['4'] = 'fgbc', ['5'] = 'afgcd', ['6'] = 'afgedc', ['7'] = 'abc', ['8'] = 'abcdefg', ['9'] = 'abcdfg', ['-'] = 'g' }
local EV = { { 15, 'Every 15 min' }, { 30, 'Every 30 min' }, { 60, 'Every hour' }, { 180, 'Every 3 hours' }, { 360, 'Every 6 hours' }, { 0, 'Never' } }

local cfg = { name = nil, lat = nil, lon = nil, unit = 'C', lock = false, every = 60 }
local fc, scr, pls, st, busy, pend, rcb = nil, 'main', {}, nil, nil, nil, nil
local modal, msel, bsel, pz, psel = nil, 1, 1, 'list', 1

local function gf(n) local f = ctx.fonts; return f and f[n] or nil end
local function tw(f, s) return f and f:measure(s) or #s * 11 end
local function lh(n) local f = gf(n); return (f and tonumber(f.line_height)) or (n == 'large' and 30 or n == 'small' and 20 or 24) end
local function dlast(s) return (s:gsub('[%z\1-\127\192-\255][\128-\191]*$', '')) end
local function short(s, n) s = tostring(s); return #s <= n and s or (s:sub(1, n - 1) .. '~') end
local function wrap(s, n, m)
  local f, o = gf(n), {}
  for p in (tostring(s) .. '\n'):gmatch('([^\n]*)\n') do
    local l = ''
    for w in p:gmatch('[^ \t]+') do local c = l == '' and w or (l .. ' ' .. w); if l ~= '' and tw(f, c) > m then o[#o + 1] = l; l = w else l = c end end
    o[#o + 1] = l
  end
  return o
end
local function sread(n) local a = ctx.storage; if not a then return nil end; local o, s = pcall(a.read, a, n); return (o and type(s) == 'string') and s or nil end
local function swrite(n, s) local a = ctx.storage; if a then pcall(a.write, a, n, s) end end
local function nsec() local c = ctx.clock; local o, t = c and pcall(c.now, c) or false, nil; return (o and type(t) == 'table' and tonumber(t.epoch_sec)) and math.floor(tonumber(t.epoch_sec)) or 0, t end
local function rnd(x) return x and math.floor(x + 0.5) or nil end

local function wx_k(c)
  c = tonumber(c) or 0
  if c == 0 then return 'sun', 'Clear' elseif c == 1 then return 'sun', 'Mainly clear'
  elseif c == 2 then return 'partly', 'Partly cloudy' elseif c == 3 then return 'cloud', 'Overcast'
  elseif c == 45 or c == 48 then return 'fog', 'Fog' elseif c >= 51 and c <= 57 then return 'rain', 'Drizzle'
  elseif c >= 61 and c <= 67 then return 'rain', c >= 65 and 'Heavy rain' or 'Rain'
  elseif c >= 71 and c <= 77 then return 'snow', 'Snow' elseif c >= 80 and c <= 82 then return 'rain', 'Showers'
  elseif c == 85 or c == 86 then return 'snow', 'Snow showers' elseif c >= 95 then return 'storm', 'Thunderstorm' end
  return 'cloud', 'Cloudy'
end
local function wday(s)
  local y, m, d = s:match('^(%d+)-(%d+)-(%d+)')
  y, m, d = tonumber(y), tonumber(m), tonumber(d); if not y then return '' end
  if m < 3 then y, m = y - 1, m + 12 end
  return DAYS[((d + (13 * (m + 1)) // 5 + y + y // 4 - y // 100 + y // 400) % 7 + 6) % 7 + 1]
end

local function ctext(d, p, u, w)
  local c = d.current or {}
  local o = { 'place=' .. p, 'unit=' .. u, 'updated=' .. w, 'now_t=' .. (rnd(c.temperature_2m) or ''),
              'now_feel=' .. (rnd(c.apparent_temperature) or ''), 'now_code=' .. (c.weather_code or 0),
              'now_hum=' .. (rnd(c.relative_humidity_2m) or ''), 'now_wind=' .. (rnd(c.wind_speed_10m) or '') }
  local h = d.hourly or {}; local ts = h.time or {}
  local cu, f = tostring(c.time or ''):sub(1, 13), 1
  for i, t in ipairs(ts) do if tostring(t):sub(1, 13) >= cu then f = i; break end end
  for k = 0, 11 do
    local i = f + k
    if ts[i] then o[#o + 1] = 'h' .. k .. '=' .. tostring(ts[i]):sub(12, 16) .. ';' .. (rnd((h.temperature_2m or {})[i]) or '') .. ';' .. ((h.precipitation_probability or {})[i] or '') .. ';' .. ((h.weather_code or {})[i] or 0) end
  end
  local dd = d.daily or {}
  for i, t in ipairs(dd.time or {}) do
    o[#o + 1] = 'd' .. (i - 1) .. '=' .. t .. ';' .. ((dd.weather_code or {})[i] or 0) .. ';' .. (rnd((dd.temperature_2m_min or {})[i]) or '') .. ';' .. (rnd((dd.temperature_2m_max or {})[i]) or '') .. ';' .. ((dd.precipitation_probability_max or {})[i] or '')
  end
  return table.concat(o, '\n')
end

local function pcache(s)
  if not s then return nil end
  local t = {}; for k, v in s:gmatch('([%w_]+)=([^\n]*)') do t[k] = v end
  if not t.place then return nil end
  local f = { place = t.place, unit = t.unit or 'C', updated = tonumber(t.updated), now_t = tonumber(t.now_t),
              now_feel = tonumber(t.now_feel), now_code = tonumber(t.now_code) or 0, now_hum = tonumber(t.now_hum),
              now_wind = tonumber(t.now_wind), hours = {}, days = {} }
  for k = 0, 11 do local v = t['h' .. k]; if v then local a, b, c, d = v:match('^([^;]*);([^;]*);([^;]*);([^;]*)$'); if a then f.hours[#f.hours + 1] = { time = a, temp = tonumber(b), rain = tonumber(c), code = tonumber(d) or 0 } end end end
  for k = 0, 6 do local v = t['d' .. k]; if v then local a, b, c, d, e = v:match('^([^;]*);([^;]*);([^;]*);([^;]*);([^;]*)$'); if a then f.days[#f.days + 1] = { date = a, code = tonumber(b) or 0, lo = tonumber(c), hi = tonumber(d), rain = tonumber(e) } end end end
  return f
end

local function dcloud(g, x, y, w)
  local h, p = w * 0.55, {}
  for i = 1, #SHAPE, 2 do p[#p + 1] = math.floor(x + SHAPE[i] * w); p[#p + 1] = math.floor(y + SHAPE[i + 1] * h) end
  g:polyline(p)
end
local function dicon(g, k, x, y, s)
  if k == 'sun' then
    local a, b, r = x + s // 2, y + s // 2, s // 5; g:circle(a, b, r); g:circle(a, b, r - 1)
    for i = 0, 7 do local z = i * 0.7854; g:line(math.floor(a + math.cos(z) * r * 1.5), math.floor(b + math.sin(z) * r * 1.5), math.floor(a + math.cos(z) * r * 2.2), math.floor(b + math.sin(z) * r * 2.2)) end
  elseif k == 'partly' then
    local a, b, r = x + s * 0.35, y + s * 0.3, s // 7; g:circle(math.floor(a), math.floor(b), r)
    for i = 0, 4 do local z = (0.75 + i * 0.25) * 3.1416; g:line(math.floor(a + math.cos(z) * r * 1.5), math.floor(b + math.sin(z) * r * 1.5), math.floor(a + math.cos(z) * r * 2.2), math.floor(b + math.sin(z) * r * 2.2)) end
    dcloud(g, x + s * 0.2, y + s * 0.35, s * 0.75)
  elseif k == 'fog' then
    for i = 0, 3 do g:line(x + s // 8 + (i % 2) * 6, y + s // 3 + i * s // 8, x + s - s // 8 - (i % 2) * 6, y + s // 3 + i * s // 8) end
  else
    dcloud(g, x + s * 0.08, y + s * 0.12, s * 0.84)
    local b = math.floor(y + s * 0.72)
    if k == 'rain' then for i = 0, 2 do local a = math.floor(x + s * (0.3 + i * 0.2)); g:line(a, b, a - 5, b + s // 5) end
    elseif k == 'snow' then for i = 0, 2 do local a = math.floor(x + s * (0.3 + i * 0.2)); g:line(a - 4, b + 6, a + 4, b + 6); g:line(a, b + 2, a, b + 10) end
    elseif k == 'storm' then local a = math.floor(x + s * 0.5); g:polyline({ a + 4, b - 2, a - 6, b + s // 8, a + 4, b + s // 8, a - 6, b + s // 4 }) end
  end
end

local function bnum(g, s, x, y, h)
  local w, t, f, o = h // 2, math.max(4, h // 10), h // 2, { fill = true }
  for a in s:gmatch('.') do
    local b = SEG[a]
    if b then
      for c in b:gmatch('.') do
        if c == 'a' then g:rect(x, y, w, t, o) elseif c == 'b' then g:rect(x + w - t, y, t, f, o)
        elseif c == 'c' then g:rect(x + w - t, y + f, t, h - f, o) elseif c == 'd' then g:rect(x, y + h - t, w, t, o)
        elseif c == 'e' then g:rect(x, y + f, t, h - f, o) elseif c == 'f' then g:rect(x, y, t, f, o)
        elseif c == 'g' then g:rect(x, y + f - t // 2, w, t, o) end
      end
      x = x + w + t * 2
    end
  end
  return x
end

local function scfg() swrite('settings.txt', 'name=' .. (cfg.name or '') .. '\nlat=' .. (cfg.lat or '') .. '\nlon=' .. (cfg.lon or '') .. '\nunit=' .. cfg.unit .. '\nlock=' .. tostring(cfg.lock) .. '\nevery=' .. cfg.every) end

local function on_rsp(_, r)
  local f = rcb; rcb, pend, busy = nil, nil, nil
  if f then
    if type(r) ~= 'table' or type(r.body) ~= 'string' then f(nil, 'no answer')
    else
      local c = tonumber(r.status) or tonumber(r.code)
      if c and c >= 400 then f(nil, 'HTTP ' .. c)
      else
        local j = ctx.json; local o, d = j and pcall(j.decode, j, r.body) or false, nil
        if o and type(d) == 'table' then f(d) else f(nil, 'not JSON') end
      end
    end
  end
  ctx:invalidate()
end
local function get_j(u, l, f)
  if pend or not ctx.net then return end
  pcall(ctx.net.keep_wifi, ctx.net, 300000); busy, pend, rcb = l, true, f
  local o, e = pcall(ctx.net.request, ctx.net, { url = u, method = 'GET', headers = { ['User-Agent'] = UA }, timeout_ms = 30000 }, on_rsp)
  if not o then pend, busy, rcb, st = nil, nil, nil, 'Request failed: ' .. short(e, 30) end
end
local function on_fc(d, e)
  if not d then st = 'Forecast failed: ' .. tostring(e); return end
  local s = ctext(d, cfg.name, cfg.unit, nsec()); swrite('forecast.txt', s); fc, st = pcache(s), nil
end
local function ref_fc()
  if not cfg.lat then st = 'Choose a place first.'; return end
  local u = 'https://api.open-meteo.com/v1/forecast?latitude=' .. cfg.lat .. '&longitude=' .. cfg.lon ..
    '&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m&hourly=temperature_2m,precipitation_probability,weather_code' ..
    '&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&forecast_days=4&timezone=auto&wind_speed_unit=kmh' .. (cfg.unit == 'F' and '&temperature_unit=fahrenheit' or '')
  get_j(u, 'Getting the forecast...', on_fc)
end
local function on_src(d, e)
  if not d then st = 'Search failed: ' .. tostring(e); return end
  pls = {}
  for _, p in ipairs(d.results or {}) do
    local w = {}; if p.admin1 then w[#w + 1] = tostring(p.admin1) end; if p.country then w[#w + 1] = tostring(p.country) end
    pls[#pls + 1] = { name = tostring(p.name), lat = tonumber(p.latitude), lon = tonumber(p.longitude), where = table.concat(w, ', ') }
  end
  scr, st = 'places', #pls == 0 and 'No place by that name.' or nil
end
local function on_pl(_, s)
  if s and s:match('%S') then get_j('https://geocoding-api.open-meteo.com/v1/search?count=8&language=en&format=json&name=' .. (ctx.url and ctx.url:encode(s) or s), 'Looking for ' .. short(s, 20) .. '...', on_src) end
  ctx:invalidate()
end

local function slock(on)
  local k = ctx.lockscreen; cfg.lock = on; scfg()
  if not k then st = 'No app lock screen.'; return end
  local o, d = pcall(k.is_default, k)
  if on then
    if not (o and d == true) then pcall(k.set_default, k) end
    local e = cfg.every < 60 and (cfg.every .. ' min') or (cfg.every == 60 and 'hour' or ((cfg.every // 60) .. ' hours'))
    st = 'Lock screen: ' .. (cfg.every > 0 and ('every ' .. e) or 'not updated') .. '.'
  else if o and d == true then pcall(k.clear_default, k) end; st = 'Lock screen: off.' end
end
local function llbl()
  if not cfg.lock then return 'Lock' end
  if cfg.every == 0 then return 'Lock only' end
  return 'Lock ' .. (cfg.every < 60 and (cfg.every .. ' m') or ((cfg.every // 60) .. ' h'))
end
local function dbtn(g, x, y, w, h, s, f)
  local fn = gf('medium'); s = tostring(s); while #s > 1 and tw(fn, s) > w - 10 do s = dlast(s) end
  local a, b = x + (w - tw(fn, s)) // 2, y + (h - lh('medium')) // 2
  g:rect(x, y, w, h, f and { fill = true, color = 1 } or { line_width = 2 })
  g:text(a, b, s, f and { font = fn, color = 0, bold = true } or { font = fn })
end
local function mlay(m)
  local o, h = {}, 0
  if m.title then for _, l in ipairs(wrap(m.title, 'medium', 400)) do o[#o + 1] = { l, 'medium' } end end
  for _, s in ipairs(m.lines or {}) do for _, l in ipairs(wrap(s, 'small', 400)) do o[#o + 1] = { l, 'small' } end end
  for _, l in ipairs(o) do h = h + lh(l[2]) + 4 end
  local mh = 44 + h + #m.rows * 66; local y = math.max(60, (H - mh) // 2); local b, z = {}, y + 34 + h
  for _, r in ipairs(m.rows) do
    local n = #r; local w = (400 - (n - 1) * 10) // n
    for k, v in ipairs(r) do b[#b + 1] = { x = 40 + (k - 1) * (w + 10), y = z, w = w, h = 56, b = v } end
    z = z + 66
  end
  return o, b, y, mh
end
local function deg(v) return v and (tostring(v) .. '°') or '-' end
local function btns() return scr == 'places' and { 'Back', 'Search again' } or { 'Refresh', 'Place', '°' .. (cfg.unit == 'C' and 'F' or 'C'), llbl() } end
local function brect(k, n) local w = (W - 24 - (n - 1) * 8) // n; return 12 + (k - 1) * (w + 8), BY, w, BH end

function on_draw(_, g)
  if not g then return end
  g:clear(0)
  local fl, fm, fs = gf('large'), gf('medium'), gf('small')
  local ol, om, os = { font = fl }, { font = fm }, { font = fs }
  if modal then
    local a, b, y, h = mlay(modal); if #b > 0 and (msel < 1 or msel > #b) then msel = 1 end
    g:rect(20, y, 440, h, { fill = true, color = 0 }); g:rect(20, y, 440, h); g:rect(23, y + 3, 434, h - 6)
    local z = y + 20; for _, l in ipairs(a) do g:text(40, z, l[1], l[2] == 'medium' and om or os); z = z + lh(l[2]) + 4 end
    for k, v in ipairs(b) do dbtn(g, v.x, v.y, v.w, v.h, v.b[1], k == msel) end
    return
  end
  if scr == 'places' then
    g:text(16, 16, 'Choose the place', ol); g:line(0, 80, W, 80)
    if psel < 1 or psel > #pls then psel = 1 end
    local s1, im, is = { fill = true, color = 1 }, { font = fm, color = 0, bold = true }, { font = fs, color = 0 }
    for k, p in ipairs(pls) do
      local y, s = 90 + (k - 1) * 74, (pz == 'list' and psel == k)
      if s then g:rect(12, y, 456, 66, s1) end
      g:text(20, y + 6, short(p.name, 30), s and im or om)
      g:text(20, y + 36, short(p.where, 46), s and is or os)
      if not s then g:line(16, y + 68, 464, y + 68) end
    end
  elseif not fc then
    g:text(16, 16, 'Weather', ol); g:text(16, 140, cfg.lat and 'Tap Refresh for the forecast.' or 'Tap Place to choose where.', om)
  else
    local nw, tm = nsec(); local hm = ''
    if fc.updated and tm and tonumber(tm.hour) then local w = (tonumber(tm.hour) * 3600 + (tonumber(tm.minute) or 0) * 60 - (nw - fc.updated)) % 86400; hm = string.format('%02d:%02d', w // 3600, (w % 3600) // 60) end
    g:text(16, 12, short(fc.place, 24), ol)
    g:text(16, 50, 'updated ' .. hm .. (nw - (fc.updated or 0) > STALE and '  (old)' or ''), os)
    g:line(0, 80, W, 80)
    local k, t = wx_k(fc.now_code); local x = bnum(g, fc.now_t and tostring(fc.now_t) or '-', 24, 104, 96)
    g:text(x + 2, 100, '°' .. fc.unit, ol); dicon(g, k, 340, 92, 120)
    g:text(24, 212, t, ol)
    g:text(24, 250, 'feels ' .. deg(fc.now_feel) .. '   humidity ' .. (fc.now_hum or '-') .. '%   wind ' .. (fc.now_wind or '-') .. ' km/h', os)
    g:line(0, 282, W, 282)
    for i = 1, 6 do
      local h = fc.hours[(i - 1) * 2 + 1]
      if h then local a = (i - 1) * 80; g:text(a + 10, 292, h.time, os); dicon(g, (wx_k(h.code)), a + 14, 316, 48); g:text(a + 14, 370, deg(h.temp), om); g:text(a + 14, 398, (h.rain or 0) .. '%', os) end
    end
    g:line(0, 428, W, 428)
    for i, d in ipairs(fc.days) do
      local y = 440 + (i - 1) * 62
      g:text(16, y + 16, i == 1 and 'Today' or wday(d.date), om); dicon(g, (wx_k(d.code)), 110, y + 4, 52)
      g:text(180, y + 16, deg(d.lo) .. ' / ' .. deg(d.hi), om); g:text(340, y + 18, 'rain ' .. (d.rain or 0) .. '%', os)
    end
  end
  if busy or st then g:text(12, 674, short(busy or st, 48), os) end
  local b = btns(); if bsel < 1 or bsel > #b then bsel = 1 end
  local f = (scr ~= 'places') or (pz == 'bar') or (#pls == 0)
  for k, s in ipairs(b) do local x, y, w, h = brect(k, #b); dbtn(g, x, y, w, h, s, f and bsel == k) end
end

local function act_b(b)
  st = nil
  if b == 'Refresh' then ref_fc()
  elseif b == 'Place' or b == 'Search again' then pz, psel = 'list', 1; ctx.input:text({ title = 'Place (city or town)', text = '' }, on_pl)
  elseif b == 'Back' then scr, bsel = 'main', 1
  elseif b == llbl() then
    local r = {}; for k = 1, #EV, 2 do r[#r + 1] = { { EV[k][2], EV[k][1] }, { EV[k + 1][2], EV[k + 1][1] } } end
    if cfg.lock then r[#r + 1] = { { 'Lock screen off', -1 } } end
    modal, msel = { title = 'Lock screen', lines = { 'Fetch forecast while locked:' }, rows = r }, 1
  else cfg.unit = cfg.unit == 'C' and 'F' or 'C'; scfg(); ref_fc() end
end
local function pick_p(p) if not p then return end; cfg.name, cfg.lat, cfg.lon = p.name, p.lat, p.lon; scfg(); scr, bsel = 'main', 1; ref_fc() end
local function pick_m(v) modal, msel = nil, 1; if v == -1 then slock(false) elseif v ~= nil then cfg.every = v; slock(true) end end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  local h = true
  if (e.type == 'pointer' or e.type == 'touch') and e.phase == 'up' then
    local x, y = e.x or 0, e.y or 0
    if modal then
      local _, b, m, hh = mlay(modal)
      for _, v in ipairs(b) do if x >= v.x and x < v.x + v.w and y >= v.y and y < v.y + v.h then pick_m(v.b[2]); ctx:invalidate(); return true end end
      if y < m or y > m + hh then modal, msel = nil, 1 end
    else
      local b = btns(); for k, s in ipairs(b) do local a, c, w, hh = brect(k, #b); if x >= a and x < a + w and y >= c and y < c + hh then bsel = k; act_b(s); ctx:invalidate(); return true end end
      if scr == 'places' and y >= 90 then pick_p(pls[(y - 90) // 74 + 1]) end
    end
  elseif e.type == 'key' then
    local p = e.phase or e.action or e.state
    local ok = not (p == 'up' or p == 'release' or p == 'released' or e.pressed == false or e.down == false)
    if modal then
      if e.key == 'back' then if e.phase == 'up' or e.phase == nil then modal, msel = nil, 1; ctx:invalidate() end; return true end
      if not ok then return true end
      local _, b = mlay(modal); local d = (e.key == 'left' or e.key == 'up') and -1 or ((e.key == 'right' or e.key == 'down') and 1 or 0)
      if d ~= 0 and #b > 0 then msel = ((msel - 1 + d) % #b) + 1 elseif e.key == 'ok' and b[msel] then pick_m(b[msel].b[2]) end
      ctx:invalidate(); return true
    end
    if e.key == 'back' then if e.phase ~= 'up' and e.phase ~= nil then return true end; if scr == 'places' then scr, bsel = 'main', 1 else h = false end; if h then ctx:invalidate() end; return h end
    if not ok then return true end
    local b = btns(); if bsel < 1 or bsel > #b then bsel = 1 end
    if scr == 'places' and #pls > 0 and pz == 'list' then
      if e.key == 'up' then if psel > 1 then psel = psel - 1 else pz = 'bar' end
      elseif e.key == 'down' then if psel < #pls then psel = psel + 1 else pz = 'bar' end
      elseif e.key == 'left' or e.key == 'right' then pz = 'bar'
      elseif e.key == 'ok' then pick_p(pls[psel]) end
    else
      if e.key == 'left' or e.key == 'up' then if scr == 'places' and #pls > 0 and e.key == 'up' then pz, psel = 'list', #pls else bsel = ((bsel - 2) % #b) + 1 end
      elseif e.key == 'right' or e.key == 'down' then if scr == 'places' and #pls > 0 and e.key == 'down' then pz, psel = 'list', 1 else bsel = (bsel % #b) + 1 end
      elseif e.key == 'ok' and b[bsel] then act_b(b[bsel]) end
    end
  end
  ctx:invalidate(); return h
end

function on_load()
  local t = {}; for k, v in (sread('settings.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = (v:gsub('%s+$', '')) end
  cfg.name = (t.name and t.name ~= '') and t.name or nil; cfg.lat, cfg.lon = tonumber(t.lat), tonumber(t.lon)
  cfg.unit = t.unit == 'F' and 'F' or 'C'; cfg.lock = t.lock == 'true'; cfg.every = tonumber(t.every) or 60
  fc = pcache(sread('forecast.txt'))
  if cfg.lat and (not fc or nsec() - (fc.updated or 0) > STALE) then ref_fc() end
end
function on_leave() if ctx.net then pcall(ctx.net.keep_wifi, ctx.net, 1) end end

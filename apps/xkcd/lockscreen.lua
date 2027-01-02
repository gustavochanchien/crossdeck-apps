local W, H, MAX_W, SLACK, SITE = 480, 800, 3600, 120, 'https://xkcd.com/'
local pend, drawn, asked, hold, quiet, shown = false, false, false, false, false, nil

local function sread(n) local a = ctx.storage; if not a then return nil end; local o, s = pcall(a.read, a, n); return (o and type(s) == 'string') and s or nil end
local function swrite(n, s) local a = ctx.storage; if a then pcall(a.write, a, n, s) end end
local function srem(n) local a = ctx.storage; if a then pcall(a.remove, a, n) end end
local function gf(n) return ctx.fonts and ctx.fonts[n] end
local function tw(f, s) return f and f:measure(s) or #s * 11 end
local function short(s, n) s = tostring(s); return #s <= n and s or (s:sub(1, n - 1) .. '~') end
local function wrap(s, f, m)
  local o, l = {}, ''
  for w in tostring(s):gmatch('[^ \t]+') do local c = l == '' and w or (l .. ' ' .. w); if l ~= '' and tw(f, c) > m then o[#o + 1] = l; l = w else l = c end end
  o[#o + 1] = l; return o
end
local function clk() local c = ctx.clock; local o, t = c and pcall(c.now, c) or false, nil; return (o and type(t) == 'table') and t or {} end
local function nsec() return math.floor(tonumber(clk().epoch_sec) or 0) end
local function uoff()
  local t = clk(); if not tonumber(t.hour) then return 0 end
  local o = (t.hour * 3600 + (t.minute or 0) * 60 + (t.second or 0) - nsec() % 86400) % 86400
  if o > 50400 then o = o - 86400 end; return math.floor(o / 900 + 0.5) * 900
end
local function cln(s) return (tostring(s or ''):gsub('[\t\r\n]+', ' ')) end
local function xline(c) return table.concat({ c.num, cln(c.title), cln(c.alt), cln(c.img), cln(c.date), c.interactive and '1' or '0' }, '\t') end
local function pline(s)
  local n, t, a, i, d, x = tostring(s or ''):match('^(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([01])$')
  return n and { num = tonumber(n), title = t, alt = a, img = i, date = d, interactive = x == '1' } or nil
end
local function to_comic(d)
  if type(d) ~= 'table' then return nil end; local n = tonumber(d.num); if not n then return nil end
  local im = type(d.img) == 'string' and d.img or ''; local lw = im:lower()
  local y, m, dd = tonumber(d.year), tonumber(d.month), tonumber(d.day)
  return { num = math.floor(n), title = tostring(d.safe_title or d.title or ''), alt = tostring(d.alt or ''), img = im,
           date = (y and m and dd) and string.format('%04d-%02d-%02d', y, m, dd) or '',
           interactive = (not (lw:match('%.png$') or lw:match('%.jpe?g$'))) or d.extra_parts ~= nil }
end
local function saved()
  local s = sread('lock.txt'); if not s then return nil end
  local kd, rs = s:match('^(%a+)\t([^\n]*)'); local c = rs and pline(rs)
  return c and { kind = kd, c = c, at = tonumber(s:match('\nat=(%d+)')) } or nil
end
local function save_l(kd, c, at, nm) swrite(nm or 'lock.txt', kd .. '\t' .. xline(c) .. '\nat=' .. at) end

local function fin()
  pend = false
  if quiet then if drawn and ctx.lock then pcall(ctx.lock.done, ctx.lock) end; return end
  ctx:invalidate()
end
local function req(u, sv, fn, rg)
  if not ctx.net then return false end
  local rq = { url = u, method = 'GET', timeout_ms = 30000, headers = { ['User-Agent'] = 'XteinkLicoriceXKCD/1.0' } }
  if sv then rq.save = { to = 'storage', name = sv } end
  if rg then rq.headers.Range = rg end
  local o, j = pcall(ctx.net.request, ctx.net, rq, function(_, r) local ok = pcall(fn, r); if not ok then fin() end end)
  return o and j ~= nil
end
local function bad(r) return (type(r) ~= 'table' or r.ok == false or (tonumber(r.status) or 0) >= 400) end
local function fetch_pic(c, to)
  to = to or { pic = 'lock.png', txt = 'lock.txt' }
  if not req(c.img, nil, function(r)
    if bad(r) then fin(); return end
    local sw, sh
    if type(r.body) == 'string' and #r.body >= 24 and r.body:sub(1, 8) == '\137PNG\r\n\26\n' and r.body:sub(13, 16) == 'IHDR' then sw, sh = string.unpack('>I4I4', r.body, 17) end
    local tr = sw and sh and sw > 0 and sh > 0 and math.min(464 / sh, 680 / sw) >= math.min(464 / sw, 680 / sh) * 1.25
    local bw, bh = tr and 680 or 464, tr and 464 or 680
    if sw and sh and sw > 0 and sh > 0 then bw, bh = math.min(bw, 2 * sw), math.min(bh, 2 * sh) end
    local ue = ctx.url and ctx.url:encode(c.img) or c.img
    if not req('https://images.weserv.nl/?url=' .. ue .. '&w=' .. math.floor(bw) .. '&h=' .. math.floor(bh) .. '&fit=inside&output=png&filt=greyscale&con=100' .. (tr and '&ro=90' or ''), to.pic, function(r2)
      if bad(r2) or not r2.saved then fin(); return end
      if to.pic == 'lock.png' then srem('lock.jpg') end
      save_l('png', c, nsec(), to.txt); fin()
    end) then fin() end
  end, 'bytes=0-63') then fin() end
end

local function fetch_rnd(to, tr)
  if not req(SITE .. 'info.0.json', nil, function(r)
    if bad(r) then fin(); return end
    local o, d = ctx.json and pcall(ctx.json.decode, ctx.json, r.body) or false, nil
    local lt = o and to_comic(d); if not lt then fin(); return end
    local n = math.min(lt.num, math.floor(math.random() * lt.num) + 1); if n == 404 then n = lt.num > 404 and 405 or 403 end
    if not req(SITE .. n .. '/info.0.json', nil, function(r2)
      if bad(r2) then fin(); return end
      local o2, d2 = ctx.json and pcall(ctx.json.decode, ctx.json, r2.body) or false, nil
      local c = o2 and to_comic(d2); if not c then fin(); return end
      if c.interactive and (tr or 0) < 1 then fetch_rnd(to, (tr or 0) + 1); return end
      if c.interactive then save_l('none', c, nsec(), to.txt); fin(); return end
      fetch_pic(c, to)
    end) then fin() end
  end) then fin() end
end

function on_draw(_, g)
  if not g then return end
  drawn = true
  if shown then pcall(shown.release, shown); shown = nil end
  g:clear(0)
  local fm, fs = gf('medium'), gf('small')
  local s = saved()
  if not s then
    local y = 300; for _, l in ipairs(wrap('xkcd: open the app once (with Wi-Fi) to show the latest comic here.', fm, W - 48)) do g:text(24, y, l, { font = fm }); y = y + 32 end
  else
    g:text(24, 20, short('xkcd ' .. s.c.num .. ': ' .. s.c.title, 34), { font = fm })
    g:line(24, 58, W - 24, 58)
    if s.kind ~= 'none' then
      local b = sread(s.kind == 'png' and 'lock.png' or 'lock.jpg')
      local ok, im = (b and ctx.image) and pcall(ctx.image.decode, ctx.image, b, { max_w = W - 16, max_h = H - 120 }) or false, nil
      if ok and im then
        local iw, ih = tonumber(im.width) or 0, tonumber(im.height) or 0
        pcall(g.image, g, im, (W - iw) // 2, 70 + (H - 120 - ih) // 2)
        shown = im
      else g:text(24, 300, short('picture: ' .. tostring(b and 'not decoded' or 'missing'), 40), { font = fs }) end
    else g:text(24, 300, 'An interactive comic: open it in the app.', { font = fm }) end
    if s.at then
      local of = uoff(); local ds = (nsec() + of) // 86400 - (s.at + of) // 86400
      local hm = string.format('%02d:%02d', (s.at + of) % 86400 // 3600, (s.at + of) % 3600 // 60)
      local st = ds <= 0 and ('updated ' .. hm) or (ds == 1 and ('updated yesterday ' .. hm) or ('updated ' .. ds .. ' days ago'))
      g:text(W - 24 - tw(fs, st), H - 34, st, { font = fs })
    end
  end
  if not pend and not hold and ctx.lock then pcall(ctx.lock.done, ctx.lock) end
end

function on_load()
  local cfg = sread('settings.txt') or ''
  local hrs = tonumber(cfg:match('lockevery=(%d+)')) or 6; if hrs <= 0 then hrs = 6 end
  local s = saved()
  local rnd = cfg:match('lockpick=random') ~= nil
  local lk = ctx.lock
  if rnd then
    if not (lk and lk.reason == 'timer') and ctx.net then
      local nx = sread('lock_next.txt')
      if nx then
        local ok = true
        if nx:match('^png\t') then local b = sread('lock_next.png'); ok = b ~= nil; if ok then swrite('lock.png', b); srem('lock.jpg') end end
        if ok then swrite('lock.txt', (nx:gsub('\nat=%d+', '')) .. '\nat=' .. nsec()) end
        srem('lock_next.txt'); srem('lock_next.png')
      end
      pend, asked = true, true
      local to = { pic = 'lock.png', txt = 'lock.txt' }
      if saved() then quiet = true; to = { pic = 'lock_next.png', txt = 'lock_next.txt' } end
      fetch_rnd(to)
    end
  elseif (not s or not s.at or nsec() - s.at >= hrs * 3600 - SLACK) and not asked and ctx.net then
    asked, pend = true, true
    if not req(SITE .. 'info.0.json', nil, function(r)
      if bad(r) then fin(); return end
      local o, d = ctx.json and pcall(ctx.json.decode, ctx.json, r.body) or false, nil
      local c = o and to_comic(d); if not c then fin(); return end
      if s and s.c.num >= c.num then save_l(s.kind, s.c, nsec()); fin()
      elseif c.interactive then save_l('none', c, nsec()); fin()
      else fetch_pic(c) end
    end) then pend = false end
  end
  if not rnd and lk and lk.reason == 'timer' then
    local iv = tonumber(lk.interval_sec) or MAX_W
    local rem = (iv - (nsec() + uoff()) % iv) % iv
    if rem > 0 and rem <= SLACK then local o, t = pcall(ctx.after, ctx, (rem + 2) * 1000, function() hold = false; ctx:invalidate() end); hold = o and t ~= nil end
  end
  if lk then pcall(lk.set_interval, lk, MAX_W) end
end
function on_tick() end
function on_input() return false end

local W, H, SITE, MS = 480, 800, 'https://xkcd.com/', 1024
local EV = { { '0', 'Off' }, { '3', 'Every 3 hours' }, { '6', 'Every 6 hours' }, { '12', 'Every 12 hours' } }
local B1, B2, B3, B4, B5 = { 'Close' }, { 'Back' }, { 'Back', 'Prev', 'Next' }, { 'Reload' }, { 'Prev', 'Random', 'Alt', 'More', 'Next' }
local cfg = { l = nil, e = '6', p = 'latest' }
local S, C, L, LD, ST, OF, JB, RT, QR, ZM, DN, FP, CB = 'comic', nil, nil, nil, nil, false, nil, nil, nil, nil, nil, 1, nil
local M, MS1, FZ, BS, FS = nil, 1, 'v', 1, 1

local function tw(f, s) return f and f:measure(s) or #s * 11 end
local function lh(n) local f = ctx.fonts and ctx.fonts[n]; return (f and tonumber(f.line_height)) or (n == 'large' and 30 or n == 'small' and 20 or 24) end
local function sh(s, n) s = tostring(s); return #s <= n and s or (s:sub(1, n - 1) .. '~') end
local function wp(s, n, m)
  local f, o = ctx.fonts and ctx.fonts[n], {}
  for p in (tostring(s) .. '\n'):gmatch('([^\n]*)\n') do
    local l = ''
    for w in p:gmatch('[^ \t]+') do local c = l == '' and w or (l .. ' ' .. w); if l ~= '' and tw(f, c) > m then o[#o + 1] = l; l = w else l = c end end
    o[#o + 1] = l
  end
  return o
end
local function sr(n) local a = ctx.storage; if not a then return nil end; local o, s = pcall(a.read, a, n); return (o and type(s) == 'string') and s or nil end
local function sw(n, s) local a = ctx.storage; if a then pcall(a.write, a, n, s) end end
local function ns() local c = ctx.clock; local o, t = c and pcall(c.now, c) or false, nil; return (o and type(t) == 'table' and t.valid ~= false and tonumber(t.epoch_sec)) and math.floor(tonumber(t.epoch_sec)) or nil end

local function wu(i, a, b, x, y, r)
  if r then a, b = b, a end
  local w, h = a, b; if x and y and x > 0 and y > 0 then w, h = math.min(a, 2 * x), math.min(b, 2 * y) end
  return 'https://images.weserv.nl/?url=' .. (ctx.url and ctx.url:encode(tostring(i)) or tostring(i)) .. '&w=' .. math.floor(w) .. '&h=' .. math.floor(h) .. '&fit=inside&output=png&filt=greyscale&con=100' .. (r and '&ro=90' or '')
end
local function psz(b) if type(b) == 'string' and #b >= 24 and b:sub(1, 8) == '\137PNG\r\n\26\n' and b:sub(13, 16) == 'IHDR' then return string.unpack('>I4I4', b, 17) end end
local function xln(c)
  local a = { c.num, c.title, c.alt, c.img, c.date, c.interactive and '1' or '0' }
  for i = 2, 5 do a[i] = (tostring(a[i] or ''):gsub('[\t\r\n]+', ' ')) end
  return table.concat(a, '\t')
end
local function toc(d)
  if type(d) ~= 'table' then return nil end; local n = tonumber(d.num); if not n then return nil end
  local i = type(d.img) == 'string' and d.img or ''; local l = i:lower()
  local y, m, a = tonumber(d.year), tonumber(d.month), tonumber(d.day)
  return { num = math.floor(n), title = tostring(d.safe_title or d.title or ''), alt = tostring(d.alt or ''), img = i,
           date = d.date and tostring(d.date) or ((y and m and a) and string.format('%04d-%02d-%02d', y, m, a) or ''),
           interactive = d.interactive == true or (not (l:match('%.png$') or l:match('%.jpe?g$'))) or d.extra_parts ~= nil }
end
local function cl(n)
  local o = {}
  for l in (sr('cache.txt') or ''):gmatch('[^\n]+') do
    local a, b = l:match('^([^\t]+)\t(.*)$')
    local u, t, al, i, dt, ix = (b or ''):match('^(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([01])$')
    local x, y = a and a:match(':(%d+)x(%d+)'); local k = a and a:match('^%a+')
    if u and (k == 'none' or x) then
      local e = { k = k, c = { num = tonumber(u), title = t, alt = al, img = i, date = dt, interactive = ix == '1' }, x = tonumber(x), y = tonumber(y) }
      if n then if e.c.num == n then return e end else o[#o + 1] = e end
    end
  end
  if not n then return o end
end
local function cput(c, k, x, y)
  local a, b = cl(), { k .. ((x and y) and (':' .. x .. 'x' .. y) or '') .. '\t' .. xln(c) }
  for _, e in ipairs(a) do
    if e.c.num ~= c.num then
      if #b < 20 then b[#b + 1] = e.k .. ((e.x and e.y) and (':' .. e.x .. 'x' .. e.y) or '') .. '\t' .. xln(e.c)
      elseif e.k ~= 'none' and ctx.storage then pcall(ctx.storage.remove, ctx.storage, 'c_' .. e.c.num .. (e.k == 'png' and '.png' or '.jpg')) end
    end
  end
  sw('cache.txt', table.concat(b, '\n'))
end
local function fv(n, tg)
  local o, d = {}, false
  for u, t in (sr('favourites.txt') or ''):gmatch('(%d+)\t([^\n]*)') do
    u = tonumber(u)
    if tg then if u == tg.num then d = true else o[#o + 1] = u .. '\t' .. t end
    elseif n then if u == n then return true end
    else o[#o + 1] = { n = u, t = t } end
  end
  if tg then if not d then o[#o + 1] = tg.num .. '\t' .. (tg.title:gsub('[\t\n]', ' ')) end; sw('favourites.txt', table.concat(o, '\n'))
  elseif n then return false else return o end
end
local function scfg() sw('settings.txt', 'last=' .. tostring(cfg.l or '') .. '\nlockevery=' .. cfg.e .. '\nlockpick=' .. cfg.p) end
local function als(c)
  local l = wp(c.alt, 'small', W - 24)
  if #l > 6 then l[6] = sh(l[6], math.max(4, #l[6] - 3)) .. '..'; for k = #l, 7, -1 do l[k] = nil end end
  return l
end
local function area(c) c = c or (C and C.c); local b = H - 102; if W <= H and c then b = b - #als(c) * (lh('small') + 2) - 8 end; return 0, 62, W, math.max(40, b - 62) end
local function turn(l) if (W > H) ~= l and ctx.screen then local o, r = pcall(ctx.screen.set_orientation, ctx.screen, l and 'landscape' or 'portrait'); if o and r then W, H = H, W end end end
local function drop() if JB then pcall(JB.cancel, JB) end; if RT then pcall(RT.cancel, RT) end; JB, LD, RT, CB = nil, nil, nil, nil end
local function rel(a) if ZM and ZM.i then pcall(ZM.i.release, ZM.i) end; ZM = nil; if a and C and C.i then pcall(C.i.release, C.i) end end
local function fail(r) if type(r) ~= 'table' or r.ok == false then return 'net' end; local c = tonumber(r.status) or 0; return c >= 400 and ('HTTP ' .. c) or nil end

local function on_net(_, r) local f = CB; JB, LD, CB = nil, nil, nil; if f then pcall(f, r) end; ctx:invalidate() end
local greq
function greq(u, sv, lb, fn, hd, tr)
  drop(); LD, CB = lb, fn
  local q = { url = u, method = 'GET', timeout_ms = 30000, headers = { ['User-Agent'] = 'XteinkLicoriceXKCD/1.0' } }
  if hd then for k, v in pairs(hd) do q.headers[k] = v end end
  if sv then q.save = { to = 'storage', name = sv } end
  local o, j, w = ctx.net and pcall(ctx.net.request, ctx.net, q, on_net) or false, nil, nil
  if o and j then JB = j; return end
  if o and w == 'busy' and (tr or 0) < 15 then
    local a, t = pcall(ctx.after, ctx, 600, function() RT = nil; greq(u, sv, lb, fn, hd, (tr or 0) + 1); ctx:invalidate() end)
    if a and t then RT = t; return end
  end
  LD, CB = nil, nil; pcall(fn, nil)
end

local function disp(c, k, x, y)
  rel(true); ST, OF, S = nil, false, 'comic'; cfg.l = c.num; scfg()
  if k ~= 'none' and not ctx.image then turn(false); C = { c = c, k = 'none', e = 'no image_decode' }; return end
  if k == 'none' then
    turn(false); C = { c = c, k = 'none' }; cput(c, 'none')
    if L and c.num >= L and not (sr('lock.txt') or ''):match('^%a+\t' .. c.num .. '\t') then sw('lock.txt', 'none\t' .. xln(c) .. '\nat=' .. (ns() or 0)) end
    return
  end
  local f = 'c_' .. c.num .. (k == 'png' and '.png' or '.jpg'); local b = sr(f); local w, h = psz(b)
  if b and not w then local o, i = pcall(ctx.image.decode, ctx.image, b, { max_w = MS, max_h = MS }); if o and i then w, h = tonumber(i.width), tonumber(i.height); pcall(i.release, i) end end
  if not w then turn(false); C = { c = c, k = 'none', e = 'missing' }; return end
  turn(w > h); C = { c = c, f = f, k = k, x = x, y = y, r = (x or 0) > MS or (y or 0) > MS }
  local _, _, aw, ah = area()
  local o, i, e = pcall(ctx.image.decode, ctx.image, b, { max_w = aw, max_h = ah })
  if o and i then C.i = i else C.k, C.e = 'none', tostring(o and e or i) end
  cput(c, k, x, y)
  if L and c.num >= L and not (sr('lock.txt') or ''):match('^%a+\t' .. c.num .. '\t') then
    local r = x and y and x > 0 and y > 0 and math.min(464 / y, 680 / x) >= math.min(464 / x, 680 / y) * 1.25
    greq(wu(c.img, 464, 680, x, y, r), 'lock.png', nil, function(a)
      if not fail(a) and a.saved then if ctx.storage then pcall(ctx.storage.remove, ctx.storage, 'lock.jpg') end; sw('lock.txt', 'png\t' .. xln(c) .. '\nat=' .. (ns() or 0)) end
    end)
  end
end

local function fpic(c)
  if not ctx.image then rel(true); turn(false); ST, OF, S = nil, false, 'comic'; C = { c = c, k = 'none', e = 'no image_decode' }; return end
  greq(c.img, nil, 'Loading...', function(r)
    local f = fail(r); if f == 'net' then C = C or { c = c, k = 'none' }; ST = 'No network.'; return end
    local x, y = not f and psz(r.body) or nil, nil
    turn(x and y and x > y or false); local _, _, w, h = area(c)
    greq(wu(c.img, w, h, x, y), 'c_' .. c.num .. '.png', 'Loading...', function(a)
      if fail(a) or not a.saved then C = C or { c = c, k = 'none' }; ST = 'Picture failed.' else disp(c, 'png', x, y) end
    end)
  end, { Range = 'bytes=0-63' })
end

local function showc(n)
  drop(); ST = nil
  if n then local e = cl(n); if e then disp(e.c, e.k, e.x, e.y); return end end
  greq(n and (SITE .. n .. '/info.0.json') or (SITE .. 'info.0.json'), nil, n and ('Loading #' .. n .. '...') or 'Loading...', function(r)
    local f = fail(r)
    if f then
      if not C then
        local e = cfg.l and cl(cfg.l)
        if not e then for _, x in ipairs(cl()) do if not e or x.c.num > e.c.num then e = x end end end
        if e then disp(e.c, e.k, e.x, e.y); if not n then ST = 'Offline.' end; return end
        OF = true; return
      end
      ST = f == 'net' and 'Needs Wi-Fi.' or ('Error ' .. f); return
    end
    local o, d = ctx.json and pcall(ctx.json.decode, ctx.json, r.body) or false, nil
    local c = o and toc(d); if not c then ST = 'Bad comic.'; return end
    if not n then L = c.num end
    local e = cl(c.num)
    if e then disp(e.c, e.k, e.x, e.y) elseif c.interactive then disp(c, 'none') else fpic(c) end
  end)
end

local function step(d)
  if not C then return end; rel(false)
  local n = C.c.num + d; if n == 404 then n = n + d end
  if n < 1 then ST = 'First comic.' elseif d > 0 and L and n > L then ST = 'Latest comic.' else showc(n) end
end
local function dbtn(g, x, y, w, h, s, lw, f)
  local fn = ctx.fonts and ctx.fonts.medium; s = tostring(s)
  while #s > 1 and tw(fn, s) > w - 10 do s = (s:gsub('[%z\1-\127\192-\255][\128-\191]*$', '')) end
  g:rect(x, y, w, h, f and { fill = true, color = 1 } or { line_width = lw or 2 })
  g:text(x + (w - tw(fn, s)) // 2, y + (h - lh('medium')) // 2, s, f and { font = fn, color = 0, bold = true } or { font = fn })
end
local function mlay(m)
  local h = lh('medium') + 4; local mh = 44 + h + #m.r * 66; local y = math.max(60, (H - mh) // 2); local b, z = {}, y + 34 + h
  for _, r in ipairs(m.r) do local n = #r; local w = (W - 80 - (n - 1) * 10) // n; for k, v in ipairs(r) do b[#b + 1] = { x = 40 + (k - 1) * (w + 10), y = z, w = w, h = 56, b = v } end; z = z + 66 end
  return b, y, mh
end
local function dqr(g, u, y, z)
  if not QR or QR.u ~= u then
    if QR and QR.i then pcall(QR.i.release, QR.i) end
    local o, i = ctx.qr and pcall(ctx.qr.encode, ctx.qr, u) or false, nil; QR = { u = u, i = o and i or nil }
  end
  if QR.i then local w = tonumber(QR.i.width) or 0; local s = w > 0 and w * math.max(1, z // w) or z; pcall(g.image, g, QR.i, (W - s) // 2, y, { w = s, h = s }) end
end
local function pan(dx, dy) ZM.x, ZM.y = math.floor(math.max(0, math.min(ZM.x - dx, ZM.w - ZM.v))), math.floor(math.max(0, math.min(ZM.y - dy, ZM.h - ZM.u))) end
local function zmin(x, y, s)
  s = s or (((ctx.api and tonumber(ctx.api.minor) or 0) >= 37) and 2048 or MS)
  local c, a, b = C.c, tonumber(C.i.width) or 1, tonumber(C.i.height) or 1
  local w, h = math.max(C.x or 0, 2 * a), math.max(C.y or 0, 2 * b); local k = math.min(1, s / w, s / h)
  greq(wu(c.img, math.floor(w * k), math.floor(h * k)), 'zoom.png', 'Zooming...', function(r)
    if not (C and C.c.num == c.num and C.i) then return end
    local f = fail(r); if f == 'net' then ST = 'Zoom needs Wi-Fi.'; return end
    if (f or not r.saved) and s > MS then zmin(x, y, MS); return end
    local d = not f and r.saved and sr('zoom.png') or nil
    local o, i = (d and ctx.image) and pcall(ctx.image.decode, ctx.image, d, { max_w = s, max_h = s }) or false, nil
    if (not o or not i) and s > MS then zmin(x, y, MS); return end
    if not o or not i then ST = 'Zoom failed.'; return end
    local fw, fh = tonumber(i.width), tonumber(i.height); local vw, vh = math.min(W, fw), math.min(H - 164, fh)
    local ax, ay, aw, ah = area(); local dx, dy = ax + (aw - a) // 2, ay + (ah - b) // 2
    ZM = { i = i, w = fw, h = fh, v = vw, u = vh, x = 0, y = 0 }; pan(-(x - dx) / a * fw + vw / 2, -(y - dy) / b * fh + vh / 2)
  end)
end

function on_draw(_, g)
  if not g then return end
  local sc = ctx.screen; W = (sc and tonumber(sc.width)) or 480; H = (sc and tonumber(sc.height)) or 800; g:clear(0)
  local fl, fm, fs = ctx.fonts and ctx.fonts.large, ctx.fonts and ctx.fonts.medium, ctx.fonts and ctx.fonts.small
  local ol, om, os = { font = fl }, { font = fm }, { font = fs }
  if M then
    local b, y, h = mlay(M); if #b > 0 and (MS1 < 1 or MS1 > #b) then MS1 = 1 end
    g:rect(20, y, W - 40, h, { fill = true, color = 0 }); g:rect(20, y, W - 40, h); g:rect(23, y + 3, W - 46, h - 6); g:text(40, y + 20, M.t, om)
    for k, v in ipairs(b) do local e = v.b[3] ~= false; dbtn(g, v.x, v.y, v.w, v.h, e and v.b[1] or ('(' .. v.b[1] .. ')'), e and 2 or 1, e and k == MS1) end
    return
  end
  if S == 'favs' then
    g:text(12, 14, 'Favourites', ol)
    local a, fp = fv(), math.max(1, (H - 154) // 56); local pgs = math.max(1, (#a + fp - 1) // fp); FP = math.min(FP, pgs)
    if #a == 0 then g:text(12, 80, 'No favourites yet.', om)
    else
      local d, n = (FP - 1) * fp, math.min(fp, #a - (FP - 1) * fp); if FS < 1 then FS = 1 elseif FS > n then FS = n end
      for k = 1, n do
        local f, y = a[d + k], 70 + (k - 1) * 56; local s = sh(f.n .. ': ' .. f.t, 40)
        if FZ == 'l' and FS == k then g:rect(10, y + 2, W - 20, 52, { fill = true, color = 1 }); g:text(16, y + 14, s, { font = fm, color = 0, bold = true })
        else g:text(12, y + 14, s, om); g:line(12, y + 55, W - 12, y + 55) end
      end
      if pgs > 1 then g:text(W - 90, H - 94, FP .. ' / ' .. pgs, os) end
    end
  elseif S == 's' then
    g:text(12, 14, 'Settings', ol)
    local k = ctx.lockscreen; local o, v = k and pcall(k.is_default, k) or false, false
    dbtn(g, 12, 80, W - 24, 64, not (o and v == true) and 'Sleep screen: off' or (cfg.p == 'random' and 'Sleep screen: random' or ('Sleep screen: every ' .. cfg.e .. 'h')), 2, FZ == 'k')
    local y = 156; for _, l in ipairs(wp('xkcd by Randall Munroe · xkcd.com · CC BY-NC 2.5. Last 20 offline.', 'small', W - 24)) do g:text(12, y, l, os); y = y + 22 end
  elseif S == 'alt' and C then
    local c = C.c; g:text(12, 12, sh(c.num .. ': ' .. c.title, 40), om)
    local y, d, m = 52, lh('medium') + 4, H - 68 - (C.r and 230 or 20)
    for _, l in ipairs(wp(c.alt, 'medium', W - 24)) do if y + d > m then break end; g:text(12, y, l, om); y = y + d end
    if C.r then g:text(12, m + 8, 'Full size QR:', os); dqr(g, SITE .. c.num .. '/', m + 32, 180) end
  elseif C then
    local c = C.c; local s = c.num .. ': ' .. c.title; while #s > 4 and tw(fm, s) > W - 84 do s = (s:gsub('[%z\1-\127\192-\255][\128-\191]*$', '')) end
    g:text(12, 8, s, om); g:text(12, 36, c.date .. (C.r and ' (reduced)' or '') .. (ZM and ' (zoomed)' or ''), os)
    local p = {}; for k = 0, 9 do local a = -1.5708 + k * 0.6283; local r = (k % 2 == 0) and 20 or 8; p[#p + 1] = math.floor(W - 34 + r * math.cos(a) + 0.5); p[#p + 1] = math.floor(30 + r * math.sin(a) + 0.5) end
    if fv(c.num) then g:polygon(p, { fill = true }) else p[#p + 1], p[#p + 2] = p[1], p[2]; g:polyline(p, { line_width = 2 }) end
    if ZM then g:image(ZM.i, (W - ZM.v) // 2, 62 + (H - 164 - ZM.u) // 2, { src = { x = ZM.x, y = ZM.y, w = ZM.v, h = ZM.u } })
    else
      local ax, ay, aw, ah = area()
      if C.i then g:image(C.i, ax + (aw - (tonumber(C.i.width) or aw)) // 2, ay + (ah - (tonumber(C.i.height) or ah)) // 2)
      else
        local y = ay + 10; local m = C.e == 'no image_decode' and 'No image decode. Scan QR:' or (C.e and ('Error: ' .. C.e) or 'Interactive comic:')
        for _, l in ipairs(wp(m, 'medium', W - 24)) do g:text(12, y, l, om); y = y + 28 end
        dqr(g, SITE .. c.num .. '/', y + 8, math.min(200, ah - (y - ay) - 30))
      end
      if W <= H then local y = ay + ah + 8; for _, l in ipairs(als(c)) do g:text(12, y, l, os); y = y + lh('small') + 2 end end
    end
  else g:text(16, 200, OF and 'Needs Wi-Fi. Press Reload.' or 'xkcd', OF and om or ol) end
  local bs = S == 'alt' and B1 or S == 's' and B2 or S == 'favs' and B3 or not C and B4 or B5
  if BS < 1 or BS > #bs then BS = 1 end
  local f, n = FZ == 'b' or S == 'alt' or (S == 'favs' and #fv() == 0), #bs
  local w = (W - 24 - (n - 1) * 8) // n
  for k, v in ipairs(bs) do dbtn(g, 12 + (k - 1) * (w + 8), H - 68, w, 60, v, 2, f and BS == k) end
  if LD or ST then g:text(12, H - 92, sh(LD or ST, 60), os) end
end

local function on_num(_, s)
  if type(s) == 'string' then
    local n = tonumber((s:gsub('^%s+', ''):gsub('%s+$', '')))
    if not n or n ~= math.floor(n) then ST = 'Type a number.' elseif n < 1 or n == 404 or (L and n > L) then ST = 'No comic.' else rel(false); showc(math.floor(n)) end
  end
  ctx:invalidate()
end
local function lkm() local r = {}; for _, e in ipairs(EV) do r[#r + 1] = { { e[2], 'k' .. e[1] } } end; r[#r + 1] = { { 'Random comic', 'kr' } }; M, MS1 = { t = 'Sleep screen', r = r }, 1 end
local function act(a)
  M, MS1 = nil, 1
  local lk = ctx.lockscreen
  if a == 'g' then ctx.input:text({ title = 'Go to comic #', text = '', max_bytes = 8 }, on_num)
  elseif a == 'l' then rel(false); showc(nil)
  elseif a == 'f' then if C and C.c then fv(nil, C.c) end
  elseif a == 'z' then if ZM then rel(false) elseif C and C.i then zmin(W // 2, 62 + (H - 164) // 2) end
  elseif a == 'v' then FP, FS, S = 1, 1, 'favs'; FZ = #fv() > 0 and 'l' or 'b'
  elseif a == 's' then S, FZ = 's', 'k'
  elseif a == 'k0' then if lk then pcall(lk.clear_default, lk) end
  elseif a == 'kr' or (type(a) == 'string' and a:sub(1, 1) == 'k') then
    if a == 'kr' then cfg.p = 'random' else cfg.e, cfg.p = a:sub(2), 'latest' end
    scfg(); if lk then local o, v = pcall(lk.is_default, lk); if not (o and v == true) then pcall(lk.set_default, lk) end end
  end
end
local function press(b)
  ST = nil
  if S == 'favs' then local fp = math.max(1, (H - 154) // 56); if b == 'Back' then S = 'comic' elseif b == 'Prev' then FP = math.max(1, FP - 1) elseif b == 'Next' then FP = math.min(math.max(1, (#fv() + fp - 1) // fp), FP + 1) end; return end
  if b == 'Prev' then step(-1) elseif b == 'Next' then step(1)
  elseif b == 'Random' then
    rel(false)
    if L then local n = math.min(L, math.floor(math.random() * L) + 1); if n == 404 then n = L > 404 and 405 or 403 end; showc(n)
    else local a = cl(); if #a > 0 then local e = a[math.random(1, #a)]; disp(e.c, e.k, e.x, e.y) end end
  elseif b == 'Alt' then rel(false); S = 'alt'
  elseif b == 'More' then
    M, MS1 = { t = 'xkcd', r = { { { 'Go to #', 'g' }, { 'Latest', 'l' } },
      { { (C and C.c and fv(C.c.num)) and 'Unstar' or 'Star', 'f', C ~= nil and C.c ~= nil }, { ZM and 'Unzoom' or 'Zoom', 'z', ZM ~= nil or (C ~= nil and C.i ~= nil) } },
      { { 'Favourites', 'v' }, { 'Settings', 's' } }, { { 'Close', 'x' } } } }, 1
  elseif b == 'Close' or b == 'Back' then S = 'comic' elseif b == 'Reload' then OF = false; showc(nil) end
end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  local sc = ctx.screen; W = (sc and tonumber(sc.width)) or 480; H = (sc and tonumber(sc.height)) or 800
  local h, fp = true, math.max(1, (H - 154) // 56)
  local bs = S == 'alt' and B1 or S == 's' and B2 or S == 'favs' and B3 or not C and B4 or B5
  if e.type == 'key' then
    local p, k = e.phase or e.action or e.state, e.key
    local ok = not (p == 'up' or p == 'release' or p == 'released' or e.pressed == false or e.down == false)
    if M then
      if k == 'back' then if e.phase == 'up' or e.phase == nil then M, MS1 = nil, 1; ctx:invalidate() end; return true end
      if not ok then return true end
      local b = mlay(M); local d = (k == 'left' or k == 'up') and -1 or ((k == 'right' or k == 'down') and 1 or 0)
      if d ~= 0 and #b > 0 then for _ = 1, #b do MS1 = ((MS1 - 1 + d) % #b) + 1; if b[MS1].b[3] ~= false then break end end
      elseif k == 'ok' and b[MS1] and b[MS1].b[3] ~= false then act(b[MS1].b[2]) end
      ctx:invalidate(); return true
    end
    if k == 'back' then
      if e.phase ~= 'up' and e.phase ~= nil then return true end
      if ZM then rel(false) elseif S ~= 'comic' then S, FZ = 'comic', 'v' elseif FZ == 'b' then FZ = 'v' else h = false end
      if h then ctx:invalidate() end; return h
    end
    if not ok then return true end
    if BS < 1 or BS > #bs then BS = 1 end
    if S == 's' then
      if k == 'up' or k == 'down' then FZ = FZ == 'k' and 'b' or 'k'
      elseif k == 'ok' then if FZ == 'k' then lkm() elseif bs[BS] then press(bs[BS]) end end
    elseif S == 'favs' then
      local a = fv(); local d = (FP - 1) * fp; local n = math.max(0, math.min(fp, #a - d))
      if FZ == 'l' and n > 0 then
        if k == 'up' then if FS > 1 then FS = FS - 1 else FZ = 'b' end elseif k == 'down' then if FS < n then FS = FS + 1 else FZ = 'b' end
        elseif k == 'left' or k == 'right' then FZ = 'b'
        elseif k == 'ok' then local f = a[d + FS]; if f then S, FZ = 'comic', 'v'; rel(false); showc(f.n) end end
      else
        if k == 'left' then BS = ((BS - 2) % #bs) + 1 elseif k == 'right' then BS = (BS % #bs) + 1
        elseif (k == 'up' or k == 'down') and n > 0 then FZ, FS = 'l', k == 'up' and n or 1
        elseif k == 'ok' and bs[BS] then press(bs[BS]) end
      end
    elseif S == 'alt' then if k == 'ok' and bs[BS] then press(bs[BS]) end
    elseif ZM then
      if k == 'ok' then rel(false)
      else pan(k == 'left' and 90 or (k == 'right' and -90 or 0), k == 'up' and 90 or (k == 'down' and -90 or 0)) end
    elseif FZ == 'b' then
      if k == 'left' then BS = ((BS - 2) % #bs) + 1 elseif k == 'right' then BS = (BS % #bs) + 1
      elseif k == 'up' then FZ = 'v' elseif k == 'ok' and bs[BS] then press(bs[BS]) end
    else
      if k == 'right' then step(1) elseif k == 'left' then step(-1) elseif k == 'down' or k == 'ok' then FZ = 'b'
      elseif k == 'up' then if C and C.c then fv(nil, C.c) else FZ = 'b' end end
    end
  elseif (e.type == 'pointer' or e.type == 'touch') and e.phase == 'down' then DN = { x = e.x or 0, y = e.y or 0 }; return true
  elseif (e.type == 'pointer' or e.type == 'touch') and e.phase == 'up' then
    local x, y, d = e.x or 0, e.y or 0, DN; DN = nil
    if ZM and S == 'comic' and not M and d and (x - d.x) ^ 2 + (y - d.y) ^ 2 > 400 then pan(x - d.x, y - d.y)
    elseif not ZM and S == 'comic' and (e.gesture == 'swipe_left' or e.gesture == 'swipe_right') then step(e.gesture == 'swipe_left' and 1 or -1)
    elseif M then
      local b, m, hh = mlay(M)
      for _, v in ipairs(b) do if x >= v.x and x < v.x + v.w and y >= v.y and y < v.y + v.h then if v.b[3] ~= false then act(v.b[2]) end; ctx:invalidate(); return true end end
      if y < m or y > m + hh then M, MS1 = nil, 1 end
    else
      local n = #bs; local w = (W - 24 - (n - 1) * 8) // n
      for k, v in ipairs(bs) do local a = 12 + (k - 1) * (w + 8); if x >= a and x < a + w and y >= H - 68 and y < H - 8 then press(v); ctx:invalidate(); return true end end
      if S == 'favs' and y >= 70 and y < 70 + fp * 56 then local f = fv()[(FP - 1) * fp + (y - 70) // 56 + 1]; if f then S = 'comic'; rel(false); showc(f.n) end
      elseif S == 's' and x >= 12 and x < W - 12 and y >= 80 and y < 144 then lkm()
      elseif S == 'comic' and C then
        if x >= W - 60 and x < W - 8 and y >= 4 and y < 56 then fv(nil, C.c)
        elseif y >= 62 and y <= H - 102 then if ZM then rel(false) elseif C.i then zmin(x, y) end end
      end
    end
  end
  ctx:invalidate(); return h
end

function on_load()
  local sc = ctx.screen; W = (sc and tonumber(sc.width)) or 480; H = (sc and tonumber(sc.height)) or 800
  local t = {}; for k, v in (sr('settings.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = (v:gsub('%s+$', '')) end
  cfg.l = tonumber(t.last)
  if t.lockevery == '0' or t.lockevery == '3' or t.lockevery == '6' or t.lockevery == '12' then cfg.e = t.lockevery end
  if t.lockpick == 'random' then cfg.p = 'random' end
  local ok, raw = false, sr('resume.txt')
  if raw and ctx.json then
    local o, d = pcall(ctx.json.decode, ctx.json, raw)
    local n = (o and type(d) == 'table' and d.v == 1) and tonumber(d.num) or nil
    local w, tm = ns(), o and type(d) == 'table' and tonumber(d.t) or nil
    if n and n >= 1 and n == math.floor(n) and (not w or not tm or (w - tm <= 3600 and w >= tm)) then
      L = tonumber(d.latest); local e = cl(n); local c = e and e.c or toc(d.c)
      if c then
        if e then disp(e.c, e.k, e.x, e.y) end
        if not e or (e.k ~= 'none' and C and not C.i and C.e ~= 'no image_decode') then if c.interactive then disp(c, 'none') else rel(true); C = nil; fpic(c) end
        else if d.screen == 'alt' or d.screen == 'favs' then S = d.screen end; FP = math.max(1, math.floor(tonumber(d.fav_page) or 1)) end
        ok = true
      end
    end
  end
  if not ok then drop(); rel(true); C, ZM, L, S, FP, ST = nil, nil, nil, 'comic', 1, nil; showc(nil) end
end
function on_resume() ctx:invalidate() end
function on_leave()
  if C and C.c and ctx.json then
    local s = (S == 'alt' or S == 'favs') and S or 'comic'
    local d = { v = 1, t = ns(), screen = s, num = C.c.num, c = C.c, latest = L, fav_page = FP }
    local o, j = pcall(ctx.json.encode, ctx.json, d); if not o then d.c = nil; o, j = pcall(ctx.json.encode, ctx.json, d) end
    if o and type(j) == 'string' then sw('resume.txt', j) elseif ctx.storage then pcall(ctx.storage.remove, ctx.storage, 'resume.txt') end
  elseif ctx.storage then pcall(ctx.storage.remove, ctx.storage, 'resume.txt') end
  drop(); rel(true); if QR and QR.i then pcall(QR.i.release, QR.i) end
end

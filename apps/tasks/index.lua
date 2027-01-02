local W, H, TOP, RH, ROWS, BY, BH, PY = 480, 800, 96, 64, 9, 704, 64, 614
local LBTNS = { 'New list', 'Sync', 'Sources', 'Help' }
local IBTNS = { 'Back', 'Add', 'Clear done', 'List' }
local LW = { 92, 92, 168, 92 }
local MO = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }
local WD = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }
local UN = { d = 'day', day = 'day', days = 'day', w = 'week', week = 'week', weeks = 'week', m = 'month', month = 'month', months = 'month' }

local lists, scr, cur, top = {}, 'lists', 1, 1
local lkn, lke, msg, R, okey, modal, msel = nil, 60, nil, nil, nil, nil, 1
local fz, rsel, bsel, ldone, sup, ask_cb, m_ctx, m_idx = 'rows', 1, 1, false, false, nil, nil, 0

local function gf(n) local f = ctx.fonts; return f and (type(n) == 'number' and f:size(n) or f[n]) or nil end
local function tw(f, s) return f and f:measure(s) or #s * 11 end
local function lh(n) local f = gf(n); return (f and tonumber(f.line_height)) or (n == 'large' and 30 or n == 'small' and 20 or 24) end
local function dlast(s) return (s:gsub('[%z\1-\127\192-\255][\128-\191]*$', '')) end
local function short(s, n)
  s = tostring(s); if #s <= n then return s end
  local t = s:sub(1, n)
  while #t > n - 1 or (#t > 0 and t:sub(-1):byte() >= 128 and not utf8.len(t)) do t = dlast(t) end
  return t .. '~'
end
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
local function close_m() local c = modal and modal.on_close; modal, msel = nil, 1; if c then c() end end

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
local function dbtn(g, x, y, w, h, s, lw, foc)
  local f = gf('medium'); s = tostring(s); while #s > 1 and tw(f, s) > w - 10 do s = dlast(s) end
  local a, b = x + (w - tw(f, s)) // 2, y + (h - lh('medium')) // 2
  g:rect(x, y, w, h, foc and { fill = true, color = 1 } or { line_width = lw or 2 })
  g:text(a, b, s, foc and { font = f, color = 0, bold = true } or { font = f })
end

local function all_l()
  if not R then return lists end
  local o = {}; for _, l in ipairs(lists) do o[#o + 1] = l end; for _, l in ipairs(R.lists()) do o[#o + 1] = l end; return o
end
local function key_of(l) return l.src and ((l.acc or l.src) .. ':' .. tostring(l.rid)) or l.name end
local function cur_l() return all_l()[cur] or lists[1] end

local function d2c(y, m, d)
  y = m <= 2 and y - 1 or y; local e = (y >= 0 and y or y - 399) // 400; local a = y - e * 400
  return e * 146097 + a * 365 + a // 4 - a // 100 + (153 * (m > 2 and m - 3 or m + 9) + 2) // 5 + d - 719469
end
local function c2d(z)
  z = z + 719468; local e = (z >= 0 and z or z - 146096) // 146097; local a = z - e * 146097
  local b = (a - a // 1460 + a // 36524 - a // 146096) // 365; local c = a - (365 * b + b // 4 - b // 100)
  local p = (5 * c + 2) // 153; local m = p < 10 and p + 3 or p - 9
  return b + e * 400 + (m <= 2 and 1 or 0), m, c - (153 * p + 2) // 5 + 1
end
local function lday()
  local k = ctx.clock; local o, t = k and pcall(k.now, k) or false, nil
  if not o or type(t) ~= 'table' or not tonumber(t.epoch_sec) then return d2c(2026, 11, 1) end
  local e = math.floor(tonumber(t.epoch_sec))
  if tonumber(t.hour) then
    local d = (tonumber(t.hour) * 3600 + (tonumber(t.minute) or 0) * 60 + (tonumber(t.second) or 0) - e % 86400) % 86400
    if d > 50400 then d = d - 86400 end
    return (e + math.floor(d / 900 + 0.5) * 900) // 86400
  end
  return e // 86400
end
local function ev_lbl(v) return v.n == 1 and ('every ' .. v.unit) or ('every ' .. v.n .. ' ' .. v.unit .. 's') end
local function due(t)
  if not (t.every and t.last) then return nil end; local v = t.every
  if v.unit == 'day' then return t.last + v.n elseif v.unit == 'week' then return t.last + 7 * v.n end
  local y, m, d = c2d(t.last); m = m - 1 + v.n; y, m = y + m // 12, m % 12 + 1
  return d2c(y, m, math.min(d, d2c(m == 12 and y + 1 or y, m == 12 and 1 or m + 1, 1) - d2c(y, m, 1)))
end
local function rep_st(t)
  local s, d = ev_lbl(t.every), due(t); if not d then return s end
  local _, m, a = c2d(d); local l = WD[(d + 4) % 7 + 1] .. ' ' .. a .. ' ' .. MO[m]
  if t.done then return s .. ', next ' .. l end
  local k = lday() - d
  return k > 0 and (s .. ', late ' .. k .. (k == 1 and ' day' or ' days')) or (s .. (k == 0 and ', due today' or (', due ' .. l)))
end

local function wlock()
  if not lkn then return end
  for _, l in ipairs(all_l()) do
    if key_of(l) == lkn then
      local o = {}
      for _, t in ipairs(l.items) do local d = due(t); if not t.done then o[#o + 1] = t.text elseif d then o[#o + 1] = d .. '\t' .. t.text end end
      swrite('lock.txt', l.name .. '\n' .. table.concat(o, '\n')); return
    end
  end
end
local function save()
  local o = {}
  for _, l in ipairs(lists) do
    o[#o + 1] = '# ' .. l.name
    for _, t in ipairs(l.items) do
      local z = ''
      if t.every then
        local s = ''
        if t.last then local y, m, d = c2d(t.last); s = string.format(', done %04d-%02d-%02d', y, m, d) end
        z = ' {' .. ev_lbl(t.every) .. s .. '}'
      end
      o[#o + 1] = (t.done and '[x] ' or '[ ] ') .. t.text .. z
    end
    o[#o + 1] = ''
  end
  swrite('lists.txt', table.concat(o, '\n'))
  swrite('settings.txt', 'lock=' .. (lkn or '') .. '\nopen=' .. cur .. '\nevery=' .. lke)
  wlock()
end
local function set_lock(l, e)
  if e ~= nil then lke = e end
  local k = ctx.lockscreen
  if lkn == key_of(l) then
    lkn = nil; if ctx.storage then pcall(ctx.storage.remove, ctx.storage, 'lock.txt') end
    if k then local o, d = pcall(k.is_default, k); if o and d == true then pcall(k.clear_default, k) end end
    msg = 'Lock screen: off.'; save(); return
  end
  lkn = key_of(l); save()
  if not k then msg = 'No app lock screen.'; return end
  local o, d = pcall(k.is_default, k); if not (o and d == true) then pcall(k.set_default, k) end
  msg = 'Lock screen: ' .. l.name .. '.'
end
local function unld_r()
  if R and not R.busy() and #R.accounts() == 0 then R = nil; if ctx.unload then ctx:unload('lib.remote') end; if ctx.gc then ctx:gc() end end
end
local function remote()
  if R then return R end
  R = require('lib.remote')({
    kit = { read = sread, write = swrite, refresh = function() ctx:invalidate() end, show = function(m) modal, msel = m, 1 end, close = close_m, short = short,
            files_dir = function(b) local p = ctx.files and ctx.files.path; return (type(p) == 'string' and p ~= '') and (p:gsub('^/', '')) or b end },
    changed = function()
      if okey then local a = all_l(); for k, l in ipairs(a) do if key_of(l) == okey then cur = k end end; if cur > #a then cur, scr = 1, 'lists' end end; wlock()
    end,
    set_msg = function(m) msg = m end, set_lock = set_lock, unload = unld_r, days_from_civil = d2c, civil = c2d, local_day = lday,
  })
  R.load(); if ctx.gc then ctx:gc() end; return R
end

local function on_ask(_, s)
  local f = ask_cb; ask_cb = nil; s = (s or ''):gsub('^%s+', ''):gsub('%s+$', ''):gsub('\n', ' ')
  if s ~= '' and f then pcall(f, s); save() end; ctx:invalidate()
end
local function ask(t, v, f) ask_cb = f; ctx.input:text({ title = t, text = v or '', max_bytes = 256 }, on_ask) end

local open_menu
local function on_modal(a)
  local m = m_ctx
  if m == 'rep' then
    local t = cur_l().items[m_idx]
    if a == 7 then open_menu('item', m_idx); return end
    close_m()
    if a == 5 then
      ask('Repeat every (e.g. 3 days)', t.every and ev_lbl(t.every):gsub('^every ', '') or '', function(s)
        local n, u = s:lower():gsub('^%s*every%s*', ''):match('^%s*(%d*)%s*(%a+)%s*$')
        u = u and UN[u]; n = tonumber(n ~= '' and n or 1)
        if not (u and n and n >= 1 and n <= 999) then msg = 'Bad repeat: ' .. s; return end
        t.every = { n = n, unit = u }; if not t.last and t.done then t.last = lday() end
      end)
      return
    end
    local v = a == 1 and { n = 1, unit = 'day' } or a == 2 and { n = 1, unit = 'week' } or a == 3 and { n = 2, unit = 'week' } or a == 4 and { n = 1, unit = 'month' } or nil
    t.every = v; if v and not t.last and t.done then t.last = lday() end; save()
  elseif m == 'item' then
    local l = cur_l(); local i = m_idx; local t = l.items[i]
    if a == 5 then
      m_ctx, modal, msel = 'rep', {
        title = 'Repeat ' .. short(t.text, 30), lines = { t.every and ('Now: ' .. ev_lbl(t.every) .. '.') or 'Now: off.' },
        rows = { { { 'Every day', 1 }, { 'Every week', 2 } }, { { 'Every 2 weeks', 3 }, { 'Every month', 4 } },
                 { { 'Other', 5 }, { 'Off', 6, t.every ~= nil } }, { { 'Back', 7 } } }, on = on_modal
      }, 1; return
    end
    close_m()
    if a == 1 then ask('Edit', t.text, function(s) t.text = s end)
    elseif a == 2 then table.remove(l.items, i); save()
    elseif a == 3 and i > 1 then l.items[i], l.items[i - 1] = l.items[i - 1], t; save()
    elseif a == 4 and i < #l.items then l.items[i], l.items[i + 1] = l.items[i + 1], t; save() end
  elseif m == 'list' then
    local l = all_l()[m_idx]; close_m()
    if a == 1 then ask('Rename list', l.name, function(s) if lkn == l.name then lkn = s end; l.name = s end)
    elseif a == 3 then set_lock(l)
    elseif a == 2 then
      m_ctx, modal, msel = 'del_l', { title = 'Delete ' .. l.name .. '?', lines = { #l.items .. ' items go with it.' },
                                      rows = { { { 'Delete', 1 }, { 'Cancel', 0 } } }, on = on_modal }, 1
    end
  elseif m == 'del_l' then
    local l = all_l()[m_idx]; close_m()
    if a == 1 then
      if lkn == l.name then set_lock(l) end
      for i, x in ipairs(lists) do if x == l then table.remove(lists, i); break end end
      if #lists == 0 then lists = { { name = 'To do', items = {} } } end; cur = 1; save()
    end
  elseif m == 'clr' then
    close_m()
    if a == 1 then
      local l, k = cur_l(), {}
      for _, t in ipairs(l.items) do if not t.done or t.every then k[#k + 1] = t end end
      msg = (#l.items - #k) .. ' cleared.'; l.items = k; save()
    end
  end
end

function open_menu(kind, k)
  m_ctx, m_idx = kind, k
  if kind == 'item' then
    local l = cur_l(); local t = l.items[k]
    if l.src then remote().item_menu(l, t); return end
    modal, msel = { title = short(t.text, 40), lines = t.every and { rep_st(t) } or {},
      rows = { { { 'Edit', 1 }, { 'Delete', 2 } }, { { 'Up', 3, k > 1 }, { 'Down', 4, k < #l.items } }, { { 'Repeat', 5 }, { 'Close', 0 } } }, on = on_modal }, 1
  else
    local l = all_l()[k]; local c = lkn == key_of(l)
    if l.src then remote().list_menu(l, c, lke); return end
    modal, msel = { title = l.name, lines = { c and 'On lock screen.' or 'Lock screen: show open items.' },
      rows = { { { 'Rename', 1 }, { 'Delete', 2 } }, { { c and 'Lock screen off' or 'Lock screen', 3 }, { 'Close', 0 } } }, on = on_modal }, 1
  end
end

local function brect(k, n)
  if n == 4 and scr == 'list' then local x = 12; for i = 1, k - 1 do x = x + LW[i] + 8 end; return x, BY, LW[k], BH end
  local w = (W - 24 - (n - 1) * 8) // n; return 12 + (k - 1) * (w + 8), BY, w, BH
end
local function clamp()
  local n = #(scr == 'lists' and all_l() or cur_l().items)
  if n == 0 then rsel, top, fz = 1, 1, 'bar'; return end
  if rsel < 1 then rsel = 1 elseif rsel > n then rsel = n end
  local p = n > ROWS and ROWS - 1 or ROWS
  if rsel < top then top = rsel elseif rsel >= top + p then top = math.max(1, rsel - p + 1) end
end
local function press(b)
  msg = nil
  if b == 'New list' then ask('New list', '', function(s) lists[#lists + 1] = { name = s, items = {} }; cur = #lists; scr = 'list'; top = 1; okey = s end)
  elseif b == 'Sync' then local r = remote(); if r.configured() then r.sync() else r.sources() end
  elseif b == 'Sources' then remote().sources()
  elseif b == 'Help' then
    modal, msel = { title = 'Tasks', lines = { 'OK/tap opens or ticks; Right/long-press opens options.', 'File: XTApps/tasks/files/lists.txt', 'Sources: Todoist, Google Tasks & TickTick.' }, rows = { { { 'Close', close_m } } } }, 1
  elseif b == 'Back' then scr, top, okey = 'lists', 1, nil
  elseif b == 'Add' then
    local l = cur_l(); if l.filter then msg = 'Add in a project list.'; return end
    ask('New item', '', function(s) if l.src then remote().add(l, s) else l.items[#l.items + 1] = { text = s, done = false } end end)
  elseif b == 'Clear done' then
    local l = cur_l(); if l.src then msg = 'Clear done in ' .. R.label(l) .. '.'; return end
    local n = 0; for _, t in ipairs(l.items) do if t.done and not t.every then n = n + 1 end end
    if n == 0 then msg = 'Nothing to clear.'; return end
    m_ctx, modal, msel = 'clr', { title = 'Clear ' .. n .. ' done?', lines = { 'Removed from ' .. l.name .. '.' }, rows = { { { 'Clear', 1 }, { 'Cancel', 0 } } }, on = on_modal }, 1
  elseif b == 'List' then open_menu('list', cur) end
end

local function counts(l) local o, d = 0, 0; for _, t in ipairs(l.items) do if t.done then d = d + 1 else o = o + 1 end end; return o, d end

function on_draw(_, g)
  if not g then return end
  clamp(); g:clear(0)
  local fl, fm, fs = gf('large'), gf('medium'), gf('small')
  local ol, om, os = { font = fl }, { font = fm }, { font = fs }
  if scr == 'lists' then
    local n = #all_l(); g:text(12, 12, 'Tasks', ol)
    g:text(12, 52, short((R and R.status()) or (n .. ' list' .. (n == 1 and '' or 's') .. ' · OK: open · Right: opt'), 48), os)
  else
    local l = cur_l(); local o, d = counts(l)
    local s = l.src and (R.label(l) .. (l.filter and ' filter' or '')) or ''
    g:text(12, 12, short(l.name, 26), ol)
    g:text(12, 52, l.err and (s .. ': ' .. l.err) or (o .. ' to do, ' .. d .. ' done · OK: tick · Right: edit' .. (lkn == key_of(l) and ' · Lock' or '')), os)
  end
  g:line(0, 88, W, 88)
  if modal then
    local a, b, y, h = mlay(modal); if #b > 0 and (msel < 1 or msel > #b) then msel = 1 end
    g:rect(20, y, 440, h, { fill = true, color = 0 }); g:rect(20, y, 440, h); g:rect(23, y + 3, 434, h - 6)
    local z = y + 20; for _, l in ipairs(a) do g:text(40, z, l[1], l[2] == 'medium' and om or os); z = z + lh(l[2]) + 4 end
    for k, v in ipairs(b) do local e = v.b[3] ~= false; dbtn(g, v.x, v.y, v.w, v.h, e and v.b[1] or ('(' .. v.b[1] .. ')'), e and 2 or 1, e and k == msel) end
    return
  end
  local a = scr == 'lists' and all_l() or cur_l().items; local p = #a > ROWS and ROWS - 1 or ROWS
  local s1, im, is, l3 = { fill = true, color = 1 }, { font = fm, color = 0, bold = true }, { font = fs, color = 0 }, { line_width = 3 }
  for k = top, math.min(#a, top + p - 1) do
    local y, r = TOP + (k - top) * RH, a[k]; local c = (fz == 'rows' and rsel == k)
    if scr == 'lists' then
      local o, d = counts(r); local s = r.src and (R.label(r) .. (r.filter and ' filter' or '')) or ''
      local u = r.err and (s .. ': ' .. r.err) or ((r.src and (s .. ', ') or '') .. o .. ' to do, ' .. d .. ' done' .. (lkn == key_of(r) and ', lock screen' or ''))
      if c then g:rect(10, y + 2, 460, 58, s1) end
      g:text(20, y + 8, short(r.name, 30), c and im or om); g:text(20, y + 36, u, c and is or os)
    else
      if c then g:rect(8, y + 2, 464, 58, l3) end
      local d = 24 * (r.depth or 0); local x, z = 16 + d, y + 14; g:rect(x, z, 34, 34, l3)
      if r.done then for o = 0, 2 do g:line(x + 6, z + 17 + o, x + 14, z + 26 + o); g:line(x + 14, z + 26 + o, x + 29, z + 8 + o) end end
      local m, w = 64 + d, 390 - d
      local st = r.every and rep_st(r) or ((r.due or r.rec) and R and R.due_status(r)) or nil
      if r.proj then st = short(short(r.proj, 20) .. (st and (', ' .. st) or ''), 44) end
      if st then
        local s = r.text; while #s > 1 and tw(fm, s) > w do s = dlast(s) end
        if s ~= r.text then s = dlast(dlast(s)) .. '..' end
        g:text(m, y + 4, s, om); g:text(m, y + 36, st, os)
        if r.done then g:line(m, y + 16, m + math.min(w, tw(fm, s)), y + 16) end
      else
        local b = wrap(r.text, 'medium', w)
        g:text(m, y + (#b > 1 and 6 or 18), b[1], om)
        if b[2] then g:text(m, y + 32, short(b[2], 34), om) end
        if r.done then g:line(m, y + 30, m + math.min(w, tw(fm, b[1])), y + 30) end
      end
    end
    if not c then g:line(12, y + 62, 468, y + 62) end
  end
  if #a == 0 then local l = scr == 'list' and cur_l() or nil; g:text(20, 116, not l and 'No lists.' or (l.filter and 'No matching tasks.') or 'Nothing to do. Choose Add.', om) end
  if p < ROWS then
    g:text(20, PY + 14, top .. '-' .. math.min(#a, top + p - 1) .. ' of ' .. #a, om)
    dbtn(g, 260, PY, 100, 50, 'Prev', top > 1 and 2 or 1, false); dbtn(g, 368, PY, 100, 50, 'Next', top + p <= #a and 2 or 1, false)
  end
  if msg then g:text(12, 674, short(msg, 36), os) end
  local b = scr == 'lists' and LBTNS or IBTNS; if bsel < 1 or bsel > #b then bsel = 1 end
  for k, s in ipairs(b) do local x, y, w, h = brect(k, #b); dbtn(g, x, y, w, h, s, 2, fz == 'bar' and bsel == k) end
end

local function tick(t)
  local l = cur_l(); if l.src then remote().tick(l, t); wlock(); return end
  t.done = not t.done; if t.done and t.every then t.last = lday() end; save()
end
local function fire(v) if v and v.b[3] ~= false then local a = v.b[2]; if type(a) == 'function' then a() elseif modal and modal.on then modal.on(a) end end end
local function page(d) local n = #(scr == 'lists' and all_l() or cur_l().items); local p = n > ROWS and ROWS - 1 or ROWS; if d > 0 and top + p <= n then top = top + p elseif d < 0 and top > 1 then top = math.max(1, top - p) end end

local function tap(x, y, lg)
  if modal then
    local _, b, m, h = mlay(modal)
    for _, v in ipairs(b) do if x >= v.x and x < v.x + v.w and y >= v.y and y < v.y + v.h then fire(v); return end end
    if y < m or y > m + h then close_m() end; return
  end
  local b = scr == 'lists' and LBTNS or IBTNS
  for k, s in ipairs(b) do local a, c, w, h = brect(k, #b); if x >= a and x < a + w and y >= c and y < c + h then press(s); return end end
  local a = scr == 'lists' and all_l() or cur_l().items; local p = #a > ROWS and ROWS - 1 or ROWS
  if p < ROWS and y >= PY and y < PY + 50 then if x >= 260 and x < 360 then page(-1); return elseif x >= 368 and x < 468 then page(1); return end end
  if y < TOP or y >= TOP + p * RH then return end
  local k = top + (y - TOP) // RH; if not a[k] then return end; msg = nil
  if scr == 'lists' then if lg then open_menu('list', k) else cur, scr, top = k, 'list', 1; okey = key_of(all_l()[k]); save() end
  else if x < 60 and not lg then tick(cur_l().items[k]) else open_menu('item', k) end end
end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  local d, c = lday(), false
  for _, l in ipairs(lists) do for _, t in ipairs(l.items) do local v = due(t); if t.done and v and d >= v then t.done = false; c = true end end end
  if c then save() end
  local p = e.phase or e.action or e.state
  local ok = not (p == 'up' or p == 'release' or p == 'released' or e.pressed == false or e.down == false)
  if e.type == 'pointer' or e.type == 'touch' then
    local x, y = e.x or 0, e.y or 0
    if e.phase == 'down' or e.phase == 'move' then if e.phase == 'down' then ldone = false end; return true end
    if (e.gesture == 'long' or e.phase == 'hold') and not modal then
      if not ldone then tap(x, y, true) end; ldone = e.phase ~= 'up'; sup = e.phase ~= 'up'; ctx:invalidate(); return true
    end
    if e.phase ~= 'up' then return true end
    ldone = false; if sup then sup = false; return true end
    local s = e.gesture or ''
    if s:find('^swipe') then if not modal then page((s == 'swipe_up' or s == 'swipe_left') and 1 or -1) end else tap(x, y, false) end
    ctx:invalidate(); return true
  elseif e.type == 'key' then
    if modal then
      if e.key == 'back' then if e.phase == 'up' or e.phase == nil then close_m(); ctx:invalidate() end; return true end
      if not ok then return true end
      local _, b = mlay(modal)
      if #b > 0 then
        local z = (e.key == 'left' or e.key == 'up') and -1 or ((e.key == 'right' or e.key == 'down') and 1 or 0)
        if z ~= 0 then for _ = 1, #b do msel = ((msel - 1 + z) % #b) + 1; if b[msel].b[3] ~= false then break end end
        elseif e.key == 'ok' then fire(b[msel]) end
      end
      ctx:invalidate(); return true
    end
    if e.key == 'back' then
      if e.phase ~= 'up' and e.phase ~= nil then return true end
      if fz == 'bar' and #(scr == 'lists' and all_l() or cur_l().items) > 0 then fz = 'rows'
      elseif scr == 'list' then scr, top, okey, rsel, fz = 'lists', 1, nil, cur, 'rows' else return false end
      ctx:invalidate(); return true
    end
    if not ok then return true end
    clamp()
    local a, b = scr == 'lists' and all_l() or cur_l().items, scr == 'lists' and LBTNS or IBTNS
    if bsel < 1 or bsel > #b then bsel = 1 end
    if fz == 'rows' and #a > 0 then
      if e.key == 'up' then if rsel > 1 then rsel = rsel - 1; clamp() else fz = 'bar' end
      elseif e.key == 'down' then if rsel < #a then rsel = rsel + 1; clamp() else fz = 'bar' end
      elseif e.key == 'left' then if top > 1 then page(-1); rsel = top else fz = 'bar' end
      elseif e.key == 'right' then open_menu(scr == 'lists' and 'list' or 'item', rsel)
      elseif e.key == 'ok' then
        msg = nil
        if scr == 'lists' then cur, scr, top, rsel, fz = rsel, 'list', 1, 1, 'rows'; okey = key_of(all_l()[cur]); save()
        else local t = cur_l().items[rsel]; if t then tick(t) end end
      end
    else
      if e.key == 'left' then bsel = ((bsel - 2) % #b) + 1 elseif e.key == 'right' then bsel = (bsel % #b) + 1
      elseif e.key == 'up' then if #a > 0 then fz = 'rows'; clamp() end
      elseif e.key == 'down' then if #a > 0 then fz = 'rows'; rsel = top; clamp() end
      elseif e.key == 'ok' and b[bsel] then press(b[bsel]) end
    end
    ctx:invalidate()
  end
  return true
end

function on_load()
  lists = {}
  for r in ((sread('lists.txt') or '') .. '\n'):gmatch('([^\n]*)\n') do
    local l = r:gsub('\r', ''); local n = l:match('^#%s*(.-)%s*$')
    if n and n ~= '' then lists[#lists + 1] = { name = n, items = {} }
    else
      local m, t = l:match('^%[([ xX])%]%s?(.*)$')
      if m and t:match('%S') then
        if #lists == 0 then lists[1] = { name = 'Tasks', items = {} } end
        local o = { text = t, done = m ~= ' ' }
        local b, z = t:match('^(.-)%s*{([^{}]*)}%s*$')
        local k, u = z and (z:match('^%s*([^,]*)') or ''):lower():gsub('^%s*every%s*', ''):match('^%s*(%d*)%s*(%a+)%s*$')
        u = u and UN[u]; k = tonumber(k ~= '' and k or 1)
        if u and k and k >= 1 and k <= 999 and b:match('%S') then
          o.text, o.every = b, { n = k, unit = u }
          local y, a, d = z:match('done%s+(%d%d%d%d)%-(%d%d?)%-(%d%d?)')
          if y then o.last = d2c(tonumber(y), tonumber(a), tonumber(d)) end
        end
        local v = lists[#lists].items; v[#v + 1] = o
      end
    end
  end
  if #lists == 0 then lists = { { name = 'To do', items = {} } } end
  local t = {}; for k, v in (sread('settings.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = (v:gsub('%s+$', '')) end
  lkn = (t.lock and t.lock ~= '') and t.lock or nil; lke = tonumber(t.every) or 60
  cur = math.max(1, math.min(#lists, tonumber(t.open) or 1))
  local d, ch = lday(), false
  for _, l in ipairs(lists) do for _, v in ipairs(l.items) do local w = due(v); if v.done and w and d >= w then v.done = false; ch = true end end end
  if ch then save() end
  local c, f = false, ctx.files
  if f then
    local o, l = pcall(f.list, f)
    for _, v in ipairs(o and type(l) == 'table' and l or {}) do
      local n = type(v) == 'table' and type(v.name) == 'string' and v.name:lower() or (type(v) == 'string' and v:lower() or '')
      if n:match('^todoist.*%.txt$') or n:match('^google.*%.txt$') or n:match('^ticktick.*%.txt$') then c = true; break end
    end
  end
  if (sread('remote_accounts.json') or '') ~= '' or c then
    local r = remote(); msg = r.import_files()
    if r.configured() then r.sync() else unld_r() end
  end
end
function on_leave() pcall(save) end

local W, H, GY, BTN_Y, BTN_H = 480, 800, 100, 704, 60
local LEVELS = { { name = 'Easy', cols = 8, rows = 10, mines = 10 }, { name = 'Normal', cols = 9, rows = 11, mines = 17 }, { name = 'Hard', cols = 10, rows = 13, mines = 27 } }
local TRIES, TRY_MS, IDLE_MS = 300, 2000, 30000

local lv, cols, rows, n, total = 2, 0, 0, 0, 0
local mine, count, cell, stats, hist = {}, {}, {}, {}, {}
local state, boom, elapsed, lms, mode, hint, msg = 'fresh', nil, 0, nil, 'dig', nil, nil
local sup, ldone, LOGIC = false, false, true
local modal, msel, fz, ccell, bsel = nil, 1, 'grid', 1, 1

local function gf(k) local f = ctx.fonts; return f and f[k] or nil end
local function tw(f, s) return f and f:measure(s) or #s * 11 end
local function lh(k) local f = gf(k); return (f and tonumber(f.line_height)) or (k == 'large' and 30 or k == 'small' and 20 or 24) end
local function dlast(s) return (s:gsub('[%z\1-\127\192-\255][\128-\191]*$', '')) end
local function short(s, m) s = tostring(s); return #s <= m and s or (s:sub(1, m - 1) .. '~') end
local function wrap(s, k, m)
  local f, o = gf(k), {}
  for p in (tostring(s) .. '\n'):gmatch('([^\n]*)\n') do
    local l = ''
    for w in p:gmatch('[^ \t]+') do local c = l == '' and w or (l .. ' ' .. w); if l ~= '' and tw(f, c) > m then o[#o + 1] = l; l = w else l = c end end
    o[#o + 1] = l
  end
  return o
end
local function sread(k) local a = ctx.storage; if not a then return nil end; local o, s = pcall(a.read, a, k); return (o and type(s) == 'string') and s or nil end
local function swrite(k, s) local a = ctx.storage; if a then pcall(a.write, a, k, s) end end
local function now_ms() local c = ctx.clock; local o, t = c and pcall(c.millis, c) or false, nil; return o and tonumber(t) or nil end
local function kok(e) local p = e.phase or e.action or e.state; return not (p == 'up' or p == 'release' or p == 'released' or e.pressed == false or e.down == false) end

local function dbtn(g, x, y, w, h, s, fn, lw, foc)
  local f = gf(fn or 'medium'); s = tostring(s)
  while #s > 1 and tw(f, s) > w - 10 do s = dlast(s) end
  local a, b = x + (w - tw(f, s)) // 2, y + (h - lh(fn or 'medium')) // 2
  g:rect(x, y, w, h, foc and { fill = true, color = 1 } or { line_width = lw or 2 })
  g:text(a, b, s, foc and { font = f, color = 0, bold = true } or { font = f })
end

local function mlay(m)
  local o, h = {}, 0
  if m.title then for _, l in ipairs(wrap(m.title, 'medium', 400)) do o[#o + 1] = { l, 'medium' } end end
  for _, s in ipairs(m.lines or {}) do for _, l in ipairs(wrap(s, 'small', 400)) do o[#o + 1] = { l, 'small' } end end
  for _, l in ipairs(o) do h = h + lh(l[2]) + 4 end
  local mh = 44 + h + #m.rows * 66
  local y = math.max(60, (H - mh) // 2)
  local b, z = {}, y + 34 + h
  for _, r in ipairs(m.rows) do
    local nn = #r; local w = (400 - (nn - 1) * 10) // nn
    for k, v in ipairs(r) do b[#b + 1] = { x = 40 + (k - 1) * (w + 10), y = z, w = w, h = 56, b = v } end
    z = z + 66
  end
  return o, b, y, mh
end

local function each_nbr(i, fn)
  local r, c = (i - 1) // cols, (i - 1) % cols
  for dr = -1, 1 do
    local rr = r + dr
    if rr >= 0 and rr < rows then
      for dc = -1, 1 do
        local cc = c + dc
        if (dr ~= 0 or dc ~= 0) and cc >= 0 and cc < cols then fn(rr * cols + cc + 1) end
      end
    end
  end
end

local function setup(l)
  lv = l; local L = LEVELS[l]
  cols, rows, total = L.cols, L.rows, L.mines; n = cols * rows
  mine, count, cell = {}, {}, {}
  for i = 1, n do cell[i] = 'h'; count[i] = 0 end
  state, boom, elapsed, lms, hint, msg, hist = 'fresh', nil, 0, nil, nil, nil, {}
end

local function set_mines(m)
  mine = m
  for i = 1, n do count[i] = 0 end
  for i = 1, n do
    if m[i] then
      local r, c = (i - 1) // cols, (i - 1) % cols
      for dr = -1, 1 do local rr = r + dr; if rr >= 0 and rr < rows then
        for dc = -1, 1 do local cc = c + dc; if (dr ~= 0 or dc ~= 0) and cc >= 0 and cc < cols then
          local j = rr * cols + cc + 1; count[j] = count[j] + 1
        end end
      end end
    end
  end
end

local function flood(T, i)
  local st = { i }
  while #st > 0 do
    local j = table.remove(st)
    if T[j] ~= 'o' and T[j] ~= 'f' and T[j] ~= 'm' then
      T[j] = 'o'
      if count[j] == 0 then
        local r, c = (j - 1) // cols, (j - 1) % cols
        for dr = -1, 1 do local rr = r + dr; if rr >= 0 and rr < rows then
          for dc = -1, 1 do local cc = c + dc; if (dr ~= 0 or dc ~= 0) and cc >= 0 and cc < cols then
            local x = rr * cols + cc + 1; if T[x] ~= 'o' then st[#st + 1] = x end
          end end
        end end
      end
    end
  end
end

local function deduce(K)
  local cs = {}
  for i = 1, n do
    if K[i] == 'o' and count[i] > 0 then
      local u, s, k = {}, {}, 0
      local r, c = (i - 1) // cols, (i - 1) % cols
      for dr = -1, 1 do local rr = r + dr; if rr >= 0 and rr < rows then
        for dc = -1, 1 do local cc = c + dc; if (dr ~= 0 or dc ~= 0) and cc >= 0 and cc < cols then
          local j = rr * cols + cc + 1
          if K[j] == 'm' then k = k + 1 elseif K[j] ~= 'o' then u[#u + 1] = j; s[j] = true end
        end end
      end end
      if #u > 0 then cs[#cs + 1] = { i = i, u = u, s = s, need = count[i] - k } end
    end
  end
  local safe, ms, seen = {}, {}, {}
  local function add(ls, to) for _, j in ipairs(ls) do if not seen[j] then seen[j] = true; to[#to + 1] = j end end end
  for _, c in ipairs(cs) do if c.need == 0 then add(c.u, safe) elseif c.need == #c.u then add(c.u, ms) end end
  if #safe + #ms > 0 then return safe, ms end
  for _, a in ipairs(cs) do
    local ar, ac = (a.i - 1) // cols, (a.i - 1) % cols
    for _, b in ipairs(cs) do
      local br, bc = (b.i - 1) // cols, (b.i - 1) % cols
      if a ~= b and math.abs(ar - br) <= 2 and math.abs(ac - bc) <= 2 then
        local oa, ob, sh = {}, {}, 0
        for _, j in ipairs(a.u) do if b.s[j] then sh = sh + 1 else oa[#oa + 1] = j end end
        if sh > 0 then
          for _, j in ipairs(b.u) do if not a.s[j] then ob[#ob + 1] = j end end
          if b.need - a.need == #ob then add(ob, ms); add(oa, safe) end
        end
      end
    end
  end
  if #safe + #ms > 0 then return safe, ms end
  local un, kn = {}, 0
  for i = 1, n do if K[i] == 'm' then kn = kn + 1 elseif K[i] ~= 'o' then un[#un + 1] = i end end
  if total - kn == 0 then add(un, safe) elseif total - kn == #un then add(un, ms) end
  return safe, ms
end

local function clears(K)
  while true do
    local sf, ms = deduce(K)
    if #sf + #ms == 0 then break end
    for _, j in ipairs(ms) do K[j] = 'm' end
    for _, j in ipairs(sf) do flood(K, j) end
  end
  for i = 1, n do if not mine[i] and K[i] ~= 'o' then return false end end
  return true
end

local function lay_mines(first)
  local ban = { [first] = true }
  each_nbr(first, function(j) ban[j] = true end)
  local pool = {}; for i = 1, n do if not ban[i] then pool[#pool + 1] = i end end
  local t0 = now_ms()
  LOGIC = false
  for _ = 1, TRIES do
    local nw = now_ms(); if t0 and nw and nw - t0 > TRY_MS then break end
    local m = {}
    for k = 1, total do local r = math.random(k, #pool); pool[k], pool[r] = pool[r], pool[k]; m[pool[k]] = true end
    set_mines(m)
    local K = {}; flood(K, first)
    if clears(K) then LOGIC = true; break end
  end
  if ctx.gc then ctx:gc() end
end

local function save()
  local m, s = {}, {}
  for i = 1, n do if mine[i] then m[#m + 1] = i end end
  for k = 1, #LEVELS do local t = stats[k] or {}; s[#s + 1] = k .. ':' .. (t.played or 0) .. ':' .. (t.won or 0) .. ':' .. (t.best or 0) end
  swrite('game.txt', 'level=' .. lv .. '\nstate=' .. state .. '\nmines=' .. table.concat(m, ',') ..
    '\ncells=' .. table.concat(cell) .. '\nboom=' .. (boom or 0) .. '\nelapsed=' .. elapsed ..
    '\nmode=' .. mode .. '\nstats=' .. table.concat(s, ';'))
end

local function stat() stats[lv] = stats[lv] or { played = 0, won = 0, best = 0 }; return stats[lv] end
local function clk(s) return string.format('%d:%02d', s // 60, s % 60) end
local function snap() hist[#hist + 1] = { table.concat(cell), state, boom }; if #hist > 60 then table.remove(hist, 1) end end
local function tick()
  local nw = now_ms()
  if state == 'play' and nw and lms and nw > lms then elapsed = elapsed + math.min(nw - lms, IDLE_MS) end
  lms = nw
end
local function undo()
  local h = table.remove(hist); if not h then msg = 'Nothing to undo.'; return end
  for i = 1, n do cell[i] = h[1]:sub(i, i) end
  state, boom, hint = h[2], h[3], nil; save()
end

local function check_win()
  for i = 1, n do if not mine[i] and cell[i] ~= 'o' then return end end
  state = 'won'; for i = 1, n do if mine[i] then cell[i] = 'f' end end
  local s, t = stat(), elapsed // 1000; s.won = s.won + 1
  local rec = s.best == 0 or t < s.best; if rec then s.best = t end
  modal, msel = { title = 'Cleared!', lines = { LEVELS[lv].name .. ' in ' .. clk(t) .. (rec and ' (best time)' or ', best ' .. clk(s.best)), 'Won ' .. s.won .. ' of ' .. s.played },
                  rows = { { { 'New', 2 }, { 'Close', 0 } } } }, 1
end

local function open_c(i)
  if mine[i] then
    cell[i], state, boom = 'h', 'lost', i
    modal, msel = { title = 'Boom!', lines = { 'That cell held a mine.', 'Undo takes the move back.' },
                    rows = { { { 'Undo', 1 }, { 'New', 2 } } } }, 1
    return
  end
  flood(cell, i)
end

local function tap_cell(i, lg)
  hint, msg = nil, nil
  if state == 'won' or state == 'lost' then return end
  if state == 'fresh' then
    snap(); lay_mines(i); state = 'play'; stat().played = stat().played + 1; lms = now_ms(); flood(cell, i)
  elseif cell[i] == 'o' then
    local fl, sh = 0, {}
    each_nbr(i, function(j) if cell[j] == 'f' then fl = fl + 1 elseif cell[j] == 'h' then sh[#sh + 1] = j end end)
    if #sh > 0 then
      if fl ~= count[i] then msg = 'Flag ' .. count[i] .. ' mines around it first.'
      else snap(); for _, j in ipairs(sh) do if mine[j] then open_c(j); break end; flood(cell, j) end end
    end
  elseif lg or mode == 'flag' then
    if cell[i] ~= 'o' then snap(); cell[i] = cell[i] == 'f' and 'h' or 'f' end
  elseif cell[i] == 'f' then msg = 'Flagged: long-press to remove.'
  else snap(); open_c(i) end
  if state == 'play' then check_win() end
  save()
end

local function show_hint()
  hint = nil
  if state ~= 'play' then msg = state == 'fresh' and 'Tap any cell to start.' or nil; return end
  for i = 1, n do if cell[i] == 'f' and not mine[i] then hint, msg = i, 'Hint: this flag is wrong.'; return end end
  local K = {}; for i = 1, n do if cell[i] == 'o' then K[i] = 'o' end end
  while true do
    local sf, ms = deduce(K)
    if #sf + #ms == 0 then break end
    for _, j in ipairs(sf) do if cell[j] == 'h' then hint, msg = j, 'Hint: framed cell is safe.'; return end end
    for _, j in ipairs(ms) do K[j] = 'm' end
    for _, j in ipairs(sf) do flood(K, j) end
  end
  for i = 1, n do if mine[i] and cell[i] ~= 'f' then hint, msg = i, 'Hint: framed cell is a mine.'; return end end
  msg = 'No sure move found.'
end

local function act_bar(k)
  if k == 1 then hint = nil; undo()
  elseif k == 2 then show_hint()
  elseif k == 3 then mode = mode == 'dig' and 'flag' or 'dig'; msg = mode == 'flag' and 'Flag mode.' or 'Dig mode.'; save()
  elseif k == 4 then setup(lv); save()
  elseif k == 5 then setup(lv % #LEVELS + 1); save() end
end

local function geom() local cs = math.min(456 // cols, 560 // rows); return cs, (W - cols * cs) // 2, GY end
local function brect(k) local w = (W - 56) // 5; return 12 + (k - 1) * (w + 8), BTN_Y, w, BTN_H end

function on_draw(_, g)
  if not g then return end
  if ccell < 1 or ccell > n then ccell = (rows // 2) * cols + (cols // 2) + 1 end
  g:clear(0)
  local fl, fs = gf('large'), gf('small')
  local flags = 0; for i = 1, n do if cell[i] == 'f' then flags = flags + 1 end end
  local s = stat()
  g:text(12, 12, 'Minesweeper', { font = fl })
  g:text(12, 52, short(cols .. 'x' .. rows .. '    Mines ' .. (total - flags) .. '    Time ' .. clk(elapsed // 1000) .. '    Won ' .. s.won .. '/' .. s.played, 48), { font = fs })
  g:line(0, 90, W, 90)
  if modal then
    local a, b, y, h = mlay(modal)
    if #b > 0 and (msel < 1 or msel > #b) then msel = 1 end
    g:rect(20, y, 440, h, { fill = true, color = 0 }); g:rect(20, y, 440, h); g:rect(23, y + 3, 434, h - 6)
    local z = y + 20
    for _, l in ipairs(a) do g:text(40, z, l[1], { font = gf(l[2]) }); z = z + lh(l[2]) + 4 end
    for k, v in ipairs(b) do dbtn(g, v.x, v.y, v.w, v.h, v.b[1], 'medium', 2, k == msel) end
    return
  end
  local cs, gx, gy = geom()
  local fn = cs >= 44 and 'large' or 'medium'
  local big, blh = gf(fn), lh(fn)
  local O1, O2, O4, OF, OB = { line_width = 1 }, { line_width = 2 }, { line_width = 4 }, { fill = true }, { font = big }
  for i = 1, n do
    local x, y = gx + ((i - 1) % cols) * cs, gy + ((i - 1) // cols) * cs
    g:rect(x, y, cs, cs, O1)
    local v = cell[i]
    if v == 'o' then
      if count[i] > 0 then local t = tostring(count[i]); g:text(x + (cs - tw(big, t)) // 2, y + (cs - blh) // 2, t, OB) end
    else
      g:rect(x + 4, y + 4, cs - 8, cs - 8, O2)
      if state == 'lost' and mine[i] and v ~= 'f' then
        local cx, cy, r = x + cs // 2, y + cs // 2, cs // 5
        g:rect(cx - r * 6 // 10, cy - r * 6 // 10, r * 12 // 10, r * 12 // 10, OF)
        g:circle(cx, cy, r); g:circle(cx, cy, r - 1)
        g:line(cx - r - 4, cy, cx + r + 4, cy); g:line(cx, cy - r - 4, cx, cy + r + 4)
        g:line(cx - r, cy - r, cx + r, cy + r); g:line(cx - r, cy + r, cx + r, cy - r)
      elseif v == 'f' then
        local cx = x + cs // 2 + cs // 10
        g:line(cx, y + cs * 22 // 100, cx, y + cs * 76 // 100); g:line(cx - 1, y + cs * 22 // 100, cx - 1, y + cs * 76 // 100)
        g:rect(cx - cs * 30 // 100, y + cs * 22 // 100, cs * 30 // 100, cs * 20 // 100, OF)
        g:line(cx - cs // 5, y + cs * 76 // 100, cx + cs // 6, y + cs * 76 // 100)
        if state == 'lost' and not mine[i] then g:line(x + 6, y + 6, x + cs - 6, y + cs - 6); g:line(x + 6, y + cs - 6, x + cs - 6, y + 6) end
      end
    end
    if boom == i or (fz == 'grid' and ccell == i) then g:rect(x + 1, y + 1, cs - 2, cs - 2, O4) end
    if hint == i then g:rect(x - 2, y - 2, cs + 4, cs + 4, O4) end
  end
  g:rect(gx - 2, gy - 2, cols * cs + 4, rows * cs + 4, O2)
  local m = msg or (state == 'fresh' and 'Arrows: move  ·  OK: open  ·  Down at bottom: menu' or
    state == 'won' and 'Cleared! Choose New.' or state == 'lost' and 'Boom! Undo or New.' or
    not LOGIC and 'Board may need a guess.' or (mode == 'flag' and 'Flag mode: OK sets flag.' or 'Dig mode: OK opens cell.'))
  g:text(12, BTN_Y - 34, short(m, 48), { font = fs })
  local lbls = { 'Undo', 'Hint', mode == 'dig' and 'Dig' or 'Flag', 'New', LEVELS[lv].name }
  for k = 1, 5 do local x, y, w, h = brect(k); dbtn(g, x, y, w, h, lbls[k], 'small', 2, fz == 'bar' and bsel == k) end
end

local function pick_modal(v)
  modal, msel = nil, 1
  if v == 1 then undo() elseif v == 2 then setup(lv); save() end
end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  tick()
  if ccell < 1 or ccell > n then ccell = (rows // 2) * cols + (cols // 2) + 1 end
  local h = true
  if e.type == 'pointer' or e.type == 'touch' then
    local x, y = e.x or 0, e.y or 0
    if e.phase == 'down' then ldone = false; return true end
    if (e.gesture == 'long' or e.phase == 'hold') and not modal then
      if not ldone then
        local cs, gx, gy = geom()
        if x >= gx and x < gx + cols * cs and y >= gy and y < gy + rows * cs then
          local i = ((y - gy) // cs) * cols + (x - gx) // cs + 1
          ccell, fz = i, 'grid'; tap_cell(i, true)
        end
        ldone = true
      end
      sup = e.phase ~= 'up'; if e.phase == 'up' then ldone = false end
      ctx:invalidate(); return true
    end
    if e.phase ~= 'up' then return true end
    ldone = false; if sup then sup = false; return true end
    if modal then
      local _, b, my, mh = mlay(modal)
      for _, v in ipairs(b) do if x >= v.x and x < v.x + v.w and y >= v.y and y < v.y + v.h then pick_modal(v.b[2]); ctx:invalidate(); return true end end
      if y < my or y > my + mh then modal, msel = nil, 1 end
    else
      for k = 1, 5 do local a, b, w, hh = brect(k); if x >= a and x < a + w and y >= b and y < b + hh then bsel = k; act_bar(k); ctx:invalidate(); return true end end
      local cs, gx, gy = geom()
      if x >= gx and x < gx + cols * cs and y >= gy and y < gy + rows * cs then
        local i = ((y - gy) // cs) * cols + (x - gx) // cs + 1
        ccell, fz = i, 'grid'; tap_cell(i, false)
      end
    end
  elseif e.type == 'key' then
    if modal then
      if e.key == 'back' then if e.phase == 'up' or e.phase == nil then modal, msel = nil, 1; ctx:invalidate() end; return true end
      if not kok(e) then return true end
      local _, b = mlay(modal)
      local d = (e.key == 'left' or e.key == 'up') and -1 or ((e.key == 'right' or e.key == 'down') and 1 or 0)
      if d ~= 0 and #b > 0 then msel = ((msel - 1 + d) % #b) + 1
      elseif e.key == 'ok' and b[msel] then pick_modal(b[msel].b[2]) end
      ctx:invalidate(); return true
    end
    if e.key == 'back' then
      if e.phase ~= 'up' and e.phase ~= nil then return true end
      if fz == 'bar' then fz = 'grid' else h = false end
      if h then ctx:invalidate() end; return h
    end
    if not kok(e) then return true end
    if fz == 'grid' then
      local r, c = (ccell - 1) // cols, (ccell - 1) % cols
      if e.key == 'left' then ccell = r * cols + (c - 1) % cols + 1
      elseif e.key == 'right' then ccell = r * cols + (c + 1) % cols + 1
      elseif e.key == 'up' then if r > 0 then ccell = (r - 1) * cols + c + 1 else fz = 'bar' end
      elseif e.key == 'down' then if r < rows - 1 then ccell = (r + 1) * cols + c + 1 else fz = 'bar' end
      elseif e.key == 'ok' then tap_cell(ccell, false) end
    else
      if e.key == 'left' then bsel = ((bsel - 2) % 5) + 1
      elseif e.key == 'right' then bsel = (bsel % 5) + 1
      elseif e.key == 'up' then fz, ccell = 'grid', (rows - 1) * cols + ((ccell - 1) % cols) + 1
      elseif e.key == 'down' then fz, ccell = 'grid', ((ccell - 1) % cols) + 1
      elseif e.key == 'ok' then act_bar(bsel) end
    end
  end
  ctx:invalidate()
  return h
end

function on_load()
  math.randomseed(now_ms() or 1)
  local t = {}
  for k, v in (sread('game.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = (v:gsub('%s+$', '')) end
  for k, p, w, b in (t.stats or ''):gmatch('(%d+):(%d+):(%d+):(%d+)') do stats[tonumber(k)] = { played = tonumber(p), won = tonumber(w), best = tonumber(b) } end
  local l = tonumber(t.level) or 2; setup(LEVELS[l] and l or 2)
  mode = t.mode == 'flag' and 'flag' or 'dig'
  local cs = t.cells or ''
  if (t.state == 'play' or t.state == 'won' or t.state == 'lost') and #cs == n and cs:match('^[hfo]+$') then
    local m = {}; for i in (t.mines or ''):gmatch('%d+') do m[tonumber(i)] = true end
    set_mines(m)
    for i = 1, n do cell[i] = cs:sub(i, i) end
    state, boom, elapsed = t.state, tonumber(t.boom) ~= 0 and tonumber(t.boom) or nil, tonumber(t.elapsed) or 0
  end
end
function on_leave() tick(); lms = nil; pcall(save) end

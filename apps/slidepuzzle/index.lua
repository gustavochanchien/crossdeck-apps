local W, H, BX, BY, BW, MSG_Y, BTN_Y, BTN_H, IDLE_CAP = 480, 800, 12, 84, 456, 554, 610, 60, 60
local BTNS = { 'New', 'Size', 'Stats', 'Settings' }
local SWIPES = { swipe_left = 'left', swipe_right = 'right', swipe_up = 'up', swipe_down = 'down' }

local cfg = { size = 4, always_new = false }
local best, grid, sz, er, ec, moves, elapsed, started, won_f = {}, {}, 4, 4, 4, 0, 0, false, false
local lms, msg, modal, msel, fz, bsel = nil, nil, nil, 1, 'board', 1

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
local function now_ms() local c = ctx.clock; local o, t = c and pcall(c.millis, c) or false, nil; return o and tonumber(t) or nil end
local function fmt_t(t)
  t = math.floor(tonumber(t) or 0)
  local h, m, s = t // 3600, (t % 3600) // 60, t % 60
  return h > 0 and string.format('%d:%02d:%02d', h, m, s) or string.format('%02d:%02d', m, s)
end

local function is_solved()
  local ex = 1
  for r = 1, sz do
    for c = 1, sz do
      if r == sz and c == sz then if grid[r][c] ~= 0 then return false end
      else if grid[r][c] ~= ex then return false end; ex = ex + 1 end
    end
  end
  return true
end

local function reset_solved(n)
  sz, grid = math.max(3, math.min(7, tonumber(n) or 4)), {}
  local v = 1
  for r = 1, sz do
    grid[r] = {}
    for c = 1, sz do
      if r == sz and c == sz then grid[r][c] = 0 else grid[r][c] = v; v = v + 1 end
    end
  end
  er, ec, moves, elapsed, started, won_f = sz, sz, 0, 0, false, true
end

local function shuffle()
  reset_solved(sz)
  local dirs, opp, last = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }, { 2, 1, 4, 3 }, 0
  for _ = 1, 60 + sz * sz * 20 do
    local cs = {}
    for i, d in ipairs(dirs) do
      local nr, nc = er + d[1], ec + d[2]
      if i ~= opp[last] and nr >= 1 and nr <= sz and nc >= 1 and nc <= sz then cs[#cs + 1] = i end
    end
    if #cs == 0 then break end
    local p = cs[math.random(#cs)]; local d = dirs[p]; local nr, nc = er + d[1], ec + d[2]
    grid[er][ec], grid[nr][nc], er, ec, last = grid[nr][nc], 0, nr, nc, p
  end
  if is_solved() then
    local nr, nc = er - 1, ec
    grid[er][ec], grid[nr][nc], er, ec = grid[nr][nc], 0, nr, nc
  end
  moves, elapsed, started, won_f = 0, 0, false, false
end

local function save_cfg() swrite('settings.txt', 'size=' .. cfg.size .. '\nalways_new=' .. (cfg.always_new and '1' or '0')) end
local function save_best()
  local ls = {}
  for n, b in pairs(best) do ls[#ls + 1] = n .. '=' .. (b.time or '') .. ',' .. (b.moves or '') .. ',' .. (b.plays or 0) end
  table.sort(ls); swrite('best.txt', table.concat(ls, '\n'))
end
local function save_game()
  local rs = {}; for r = 1, sz do rs[r] = table.concat(grid[r], ',') end
  swrite('game' .. sz .. '.txt', 'grid=' .. table.concat(rs, ';') .. '\nmoves=' .. moves .. '\nelapsed=' .. math.floor(elapsed) .. '\nstarted=' .. (started and '1' or '0'))
end
local function load_game(n)
  local t = {}; for k, v in (sread('game' .. n .. '.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = (v:gsub('%s+$', '')) end
  reset_solved(n)
  if not t.grid or cfg.always_new then shuffle(); return end
  local g, sn, fr, fc = {}, {}, nil, nil
  for row in (t.grid .. ';'):gmatch('([^;]*);') do
    local cs = {}; for v in (row .. ','):gmatch('([^,]*),') do cs[#cs + 1] = tonumber(v) end
    g[#g + 1] = cs
  end
  local ok = #g >= sz
  if ok then
    for r = 1, sz do
      if type(g[r]) ~= 'table' then ok = false; break end
      for c = 1, sz do
        local v = tonumber(g[r][c])
        if v == nil or v < 0 or v > sz * sz - 1 or sn[v] then ok = false; break end
        sn[v] = true; grid[r][c] = v; if v == 0 then fr, fc = r, c end
      end
      if not ok then break end
    end
  end
  if not ok or not fr then shuffle(); return end
  er, ec, moves, elapsed, started = fr, fc, tonumber(t.moves) or 0, tonumber(t.elapsed) or 0, t.started == '1'
  won_f = is_solved(); if won_f then shuffle() end
end

local function tick_t()
  local t = now_ms()
  if t and lms and started and not won_f then elapsed = elapsed + math.min(IDLE_CAP, math.max(0, (t - lms) / 1000)) end
  lms = t
end
local function new_puz(n)
  cfg.size = n or cfg.size; save_cfg(); reset_solved(cfg.size); shuffle()
  lms, msg = now_ms(), 'New puzzle — good luck!'; save_game()
end
local function switch_sz(n)
  cfg.size = n; save_cfg(); load_game(n); lms, msg = now_ms(), nil; save_game()
end

local function move_at(r, c)
  if won_f or r < 1 or r > sz or c < 1 or c > sz or grid[r][c] == 0 then return end
  tick_t()
  if math.abs(r - er) + math.abs(c - ec) ~= 1 then msg = 'Only tiles next to the gap can move.'; return end
  grid[er][ec], grid[r][c], er, ec = grid[r][c], 0, r, c
  moves, started, won_f, msg = moves + 1, true, is_solved(), nil
  save_game()
  if won_f then
    local b = best[sz] or { plays = 0 }; b.plays = (b.plays or 0) + 1
    local sc = math.floor(elapsed)
    if not b.time or sc < b.time then b.time = sc end
    if not b.moves or moves < b.moves then b.moves = moves end
    best[sz] = b; save_best()
    msg = 'Solved in ' .. moves .. ' moves and ' .. fmt_t(sc) .. '.'
    modal, msel = { lines = { 'You solved the ' .. sz .. 'x' .. sz .. ' puzzle!\nMoves: ' .. moves .. '\nTime: ' .. fmt_t(sc) },
                    rows = { { { 'New', 'new' }, { 'Close', 'x' } } } }, 1
  end
end

local function slide(dir)
  if won_f then return end
  local nr, nc = er, ec
  if dir == 'left' then nc = nc + 1 elseif dir == 'right' then nc = nc - 1 elseif dir == 'up' then nr = nr + 1 elseif dir == 'down' then nr = nr - 1 else return end
  if nr >= 1 and nr <= sz and nc >= 1 and nc <= sz then move_at(nr, nc) end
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

local function open_settings()
  modal, msel = {
    title = 'Settings',
    rows = {
      { { (cfg.always_new and '[x] ' or '[ ] ') .. 'Always start new on open', 'an' } },
      { { 'Reset best results', 'rst' } },
      { { 'Close', 'x' } },
    }
  }, 1
end

local function act_modal(a)
  if a == 'x' then modal, msel = nil, 1
  elseif a == 'new' then modal, msel = nil, 1; new_puz()
  elseif type(a) == 'number' then modal, msel = nil, 1; save_game(); switch_sz(a)
  elseif a == 'an' then cfg.always_new = not cfg.always_new; save_cfg(); open_settings()
  elseif a == 'rst' then modal, msel = { title = 'Reset all best results?', rows = { { { 'Reset', 'rst2' }, { 'Cancel', 'x' } } } }, 1
  elseif a == 'rst2' then best = {}; save_best(); modal, msel = nil, 1; msg = 'Best results cleared.' end
end

local function act_bar(k)
  if k == 1 then new_puz()
  elseif k == 2 then
    modal, msel = { title = 'Select board size', rows = { { { '3 × 3', 3 }, { '4 × 4', 4 }, { '5 × 5', 5 } },
                                                          { { '6 × 6', 6 }, { '7 × 7', 7 } }, { { 'Cancel', 'x' } } } }, 1
  elseif k == 3 then
    local ls = {}
    for n = 3, 7 do
      local b = best[n]
      if b and (b.plays or 0) > 0 then ls[#ls + 1] = n .. ' × ' .. n .. '  Time ' .. (b.time and fmt_t(b.time) or '--:--') .. '  Moves ' .. (b.moves or '-') .. '  Plays ' .. b.plays end
    end
    if #ls == 0 then ls[1] = 'No games played yet.' end
    modal, msel = { title = 'Records:', lines = ls, rows = { { { 'Close', 'x' } } } }, 1
  elseif k == 4 then open_settings() end
end

local function brect(k) local w = (W - 48) // 4; return 12 + (k - 1) * (w + 8), BTN_Y, w, BTN_H end

function on_draw(_, g)
  if not g then return end
  g:clear(0)
  local fl, fm, fs = gf('large'), gf('medium'), gf('small')
  local OS, OM, OL = { font = fs }, { font = fm }, { font = fl }
  local O2, O3, OF = { line_width = 2 }, { line_width = 3 }, { fill = true, color = 1 }
  g:text(12, 12, short(sz .. 'x' .. sz .. ' Puzzle    Moves: ' .. moves .. '    Time: ' .. fmt_t(elapsed), 60), OS)
  local b = best[sz]
  g:text(12, 40, short((b and b.time) and ('Best: ' .. fmt_t(b.time) .. '    Fewest moves: ' .. (b.moves or '-')) or 'Best: not set yet', 60), OS)
  g:line(0, 72, W, 72)
  if modal then
    local a, bs, y, h = mlay(modal)
    if #bs > 0 and (msel < 1 or msel > #bs) then msel = 1 end
    g:rect(20, y, 440, h, { fill = true, color = 0 }); g:rect(20, y, 440, h); g:rect(23, y + 3, 434, h - 6)
    local z = y + 20
    for _, l in ipairs(a) do g:text(40, z, l[1], l[2] == 'medium' and OM or OS); z = z + lh(l[2]) + 4 end
    for k, v in ipairs(bs) do
      local s = tostring(v.b[1]); while #s > 1 and tw(fm, s) > v.w - 12 do s = dlast(s) end
      local tx = v.x + (v.w - tw(fm, s)) // 2
      if k == msel then g:rect(v.x, v.y, v.w, v.h, OF); g:text(tx, v.y + 15, s, { font = fm, color = 0, bold = true })
      else g:rect(v.x, v.y, v.w, v.h, O2); g:text(tx, v.y + 15, s, OM) end
    end
    return
  end
  local tl, llh = BW // sz, lh('large')
  for r = 1, sz do
    for c = 1, sz do
      local v = grid[r][c]
      if v ~= 0 then
        local x, y = BX + (c - 1) * tl, BY + (r - 1) * tl
        g:rect(x + 3, y + 3, tl - 6, tl - 6, O3)
        if v == (r - 1) * sz + c then local ins = math.max(10, tl // 6); g:rect(x + ins, y + ins, tl - 2 * ins, tl - 2 * ins, O3) end
        local s = tostring(v); local tx, ty = x + (tl - tw(fl, s)) // 2, y + (tl - llh) // 2
        g:text(tx, ty, s, OL); g:text(tx + 1, ty, s, OL)
      end
    end
  end
  g:rect(BX - 2, BY - 2, tl * sz + 4, tl * sz + 4, O2)
  local m = msg or (won_f and 'Solved! Press OK for menu / New.' or
    (fz == 'bar' and 'Menu: Left/Right pick  ·  OK open  ·  Up/Back play' or 'Arrows: slide tile  ·  OK: menu (New / Size / Stats)'))
  for i, l in ipairs(wrap(m, 'small', W - 24)) do if i <= 2 then g:text(12, MSG_Y + (i - 1) * 22, l, OS) end end
  for k, lb in ipairs(BTNS) do
    local x, y, w, h = brect(k); local s = lb
    while #s > 1 and tw(fm, s) > w - 10 do s = dlast(s) end
    local tx = x + (w - tw(fm, s)) // 2
    if fz == 'bar' and bsel == k then g:rect(x, y, w, h, OF); g:text(tx, y + 17, s, { font = fm, color = 0, bold = true })
    else g:rect(x, y, w, h, O2); g:text(tx, y + 17, s, OM) end
  end
end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  local h = true
  if (e.type == 'pointer' or e.type == 'touch') and e.phase == 'up' then
    local x, y = e.x or 0, e.y or 0
    if not modal and SWIPES[e.gesture or ''] then slide(SWIPES[e.gesture])
    elseif modal then
      local _, bs, my, mh = mlay(modal)
      for _, v in ipairs(bs) do if x >= v.x and x < v.x + v.w and y >= v.y and y < v.y + v.h then act_modal(v.b[2]); ctx:invalidate(); return true end end
      if y < my or y > my + mh then modal, msel = nil, 1 end
    else
      for k = 1, 4 do local a, b, w, hh = brect(k); if x >= a and x < a + w and y >= b and y < b + hh then bsel = k; act_bar(k); ctx:invalidate(); return true end end
      local tl = BW // sz
      if x >= BX and x < BX + tl * sz and y >= BY and y < BY + tl * sz then
        fz = 'board'; move_at((y - BY) // tl + 1, (x - BX) // tl + 1)
      end
    end
  elseif e.type == 'key' then
    local p = e.phase or e.action or e.state
    local kok = not (p == 'up' or p == 'release' or p == 'released' or e.pressed == false or e.down == false)
    if modal then
      if e.key == 'back' then if e.phase == 'up' or e.phase == nil then modal, msel = nil, 1; ctx:invalidate() end; return true end
      if not kok then return true end
      local _, bs = mlay(modal)
      local d = (e.key == 'left' or e.key == 'up') and -1 or ((e.key == 'right' or e.key == 'down') and 1 or 0)
      if d ~= 0 and #bs > 0 then msel = ((msel - 1 + d) % #bs) + 1
      elseif e.key == 'ok' and bs[msel] then act_modal(bs[msel].b[2]) end
      ctx:invalidate(); return true
    end
    if e.key == 'back' then
      if e.phase ~= 'up' and e.phase ~= nil then return true end
      if fz == 'bar' then fz = 'board' else h = false end
      if h then ctx:invalidate() end; return h
    end
    if not kok then return true end
    if fz == 'bar' then
      if e.key == 'left' then bsel = ((bsel - 2) % 4) + 1
      elseif e.key == 'right' then bsel = (bsel % 4) + 1
      elseif e.key == 'up' or e.key == 'down' then fz = 'board'
      elseif e.key == 'ok' then fz = 'board'; act_bar(bsel) end
    else
      if e.key == 'left' or e.key == 'right' or e.key == 'up' or e.key == 'down' then slide(e.key)
      elseif e.key == 'ok' then fz = 'bar' end
    end
  end
  ctx:invalidate()
  return h
end

function on_load()
  local s = {}; for k, v in (sread('settings.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do s[k] = (v:gsub('%s+$', '')) end
  cfg.size = math.max(3, math.min(7, tonumber(s.size) or 4))
  cfg.always_new = s.always_new == '1'
  best = {}
  for n, v in (sread('best.txt') or ''):gmatch('(%d+)=([^\n]*)') do
    local t, m, p = v:match('^(%d*),(%d*),(%d*)$')
    if t then best[tonumber(n)] = { time = tonumber(t), moves = tonumber(m), plays = tonumber(p) or 0 } end
  end
  math.randomseed(now_ms() or 1)
  switch_sz(cfg.size)
end
function on_leave() tick_t(); save_game() end

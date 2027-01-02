local W, H, SQ, BX, BY, BTN_Y, BTN_H = 480, 800, 56, 16, 150, 704, 60
local BANKS = {
  { file = 'mate1.txt', label = 'Mate in 1' }, { file = 'mate2.txt', label = 'Mate in 2' },
  { file = 'easy.txt', label = 'Easy' }, { file = 'medium.txt', label = 'Medium' },
  { file = 'hard.txt', label = 'Hard' }, { file = 'expert.txt', label = 'Expert' },
}
local BUTTONS = { 'Hint', 'Show', 'Next' }
local FILES = 'abcdefgh'

local PHEX = {
  k = '0060000f000060000f0001f803cf3c7ef7effffcffffffffff7fffe3fffc1fff80fff00fff01fff83fffc3fffc0000000000',
  q = '000003060c30f0c10608186181cf381ef780fff00fff007fe007fe003fc007fe00fff01fff81fff83fffc3fffc0000000000',
  r = '00000000001cf381cf381fff81fff80fff007fe007fe007fe007fe007fe007fe00fff01fff83fffc3fffc3fffc0000000000',
  b = '000000060000f0000f0001f8003bc0037c0077e007fe007fe003fc001f8003fc001f8003fc007fe01fff81fff80000000000',
  n = '0000000d8001fc003fe0077f00fff01fff83f7fc3e3fc1c3fc003f8007f800ff001ff003ff007ff00fff01fff81fff800000',
  p = '000000000000f0001f8001f8001f8000f0003fc001f8000f0000f0001f8003fc007fe00fff00fff01fff81fff80000000000',
}
local function draw_piece(g, p, x, y, OF)
  local hx = PHEX[p:lower()]; if not hx then return end
  local wh = p:upper() == p
  local pr, cu, nx = 0, tonumber(hx:sub(1, 5), 16), 0
  for r = 1, 20 do
    nx = r < 20 and tonumber(hx:sub(r * 5 + 1, r * 5 + 5), 16) or 0
    local v = wh and (cu & ~(pr & nx & (cu >> 1) & (cu << 1))) or cu
    if v ~= 0 then
      local c = 0
      while c < 20 do
        if (v & (1 << (19 - c))) ~= 0 then
          local e = c
          while e < 19 and (v & (1 << (18 - e))) ~= 0 do e = e + 1 end
          g:rect(x + c * 2, y + (r - 1) * 2, (e - c + 1) * 2, 2, OF)
          c = e + 1
        else c = c + 1 end
      end
    end
    pr, cu = cu, nx
  end
end

local bank, idx, solved, clean, count = 1, {}, {}, {}, {}
local puzzle, board, turn, ply, me = nil, {}, 'w', 1, 'w'
local sel, last, hint, mistakes, shown, msg, done = nil, nil, nil, 0, false, nil, false
local modal, msel, fz, cvc, cvr, bsel = nil, 1, 'grid', 4, 4, 1

local function gf(n) local f = ctx.fonts; return f and f[n] or nil end
local function tw(f, s) return f and f:measure(s) or #s * 11 end
local function lh(n) local f = gf(n); return (f and tonumber(f.line_height)) or (n == 'large' and 30 or n == 'small' and 20 or 24) end
local function dlast(s) return (s:gsub('[%z\1-\127\192-\255][\128-\191]*$', '')) end
local function short(s, n) s = tostring(s); return #s <= n and s or (s:sub(1, n - 1) .. '~') end
local function wrap(s, n, m)
  local f, o = gf(n), {}
  for p in (tostring(s) .. '\n'):gmatch('([^\n]*)\n') do
    local l = ''
    for w in p:gmatch('[^ \t]+') do
      local c = l == '' and w or (l .. ' ' .. w)
      if l ~= '' and tw(f, c) > m then o[#o + 1] = l; l = w else l = c end
    end
    o[#o + 1] = l
  end
  return o
end
local function sread(n) local a = ctx.storage; if not a then return nil end; local o, s = pcall(a.read, a, n); return (o and type(s) == 'string') and s or nil end
local function swrite(n, s) local a = ctx.storage; if a then pcall(a.write, a, n, s) end end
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
    local n = #r; local w = (400 - (n - 1) * 10) // n
    for k, v in ipairs(r) do b[#b + 1] = { x = 40 + (k - 1) * (w + 10), y = z, w = w, h = 56, b = v } end
    z = z + 66
  end
  return o, b, y, mh
end

local function open_bank(file)
  local p = ctx.package; if not p then return nil end
  local o, r = pcall(p.open_text, p, file, { max_bytes = 2000000, max_line_bytes = 512 })
  return (o and r ~= nil and type(r) ~= 'string') and r or nil
end
local function bank_count(k)
  if count[k] then return count[k] end
  local r, n = open_bank(BANKS[k].file), 0
  if r then
    while true do local o, l = pcall(r.read_line, r); if not o or l == nil then break end; if l ~= '' then n = n + 1 end end
    pcall(r.close, r)
  end
  count[k] = n; return n
end
local function read_puzzle(k, i)
  local r = open_bank(BANKS[k].file); if not r then return nil end
  local ln
  for _ = 1, i do local o, l = pcall(r.read_line, r); if not o or l == nil then ln = nil; break end; ln = l end
  pcall(r.close, r)
  if not ln then return nil end
  local rt, fen, mv, th = ln:match('^(%d+)|([^|]+)|([^|]+)|?(.*)$')
  if not rt then return nil end
  local p = { rating = tonumber(rt), fen = fen, moves = {}, themes = th or '' }
  for m in mv:gmatch('%S+') do p.moves[#p.moves + 1] = m end
  return p
end

local function sq(n) return (n:byte(2) - 49) * 8 + (n:byte(1) - 96) end
local function white(p) return p and p:upper() == p end
local function set_fen(fen)
  board = {}
  local rs, sd = fen:match('^(%S+) (%a)')
  local r, f = 8, 1
  for ch in rs:gmatch('.') do
    if ch == '/' then r, f = r - 1, 1
    elseif ch:match('%d') then f = f + tonumber(ch)
    else board[(r - 1) * 8 + f] = ch; f = f + 1 end
  end
  turn = sd
end
local function apply(uci)
  local a, b = sq(uci:sub(1, 2)), sq(uci:sub(3, 4))
  local p = board[a]; if not p then return end
  local df = (b - 1) % 8 - (a - 1) % 8
  if p:lower() == 'k' and math.abs(df) == 2 then
    local rf, rt = df > 0 and (a + 3) or (a - 4), df > 0 and (a + 1) or (a - 1)
    board[rt], board[rf] = board[rf], nil
  end
  if p:lower() == 'p' and df ~= 0 and not board[b] then board[b + (white(p) and -8 or 8)] = nil end
  board[b], board[a] = p, nil
  local pr = uci:sub(5, 5)
  if pr ~= '' then board[b] = white(p) and pr:upper() or pr:lower() end
  turn = turn == 'w' and 'b' or 'w'; last = { a, b }
end

local function save()
  local t = {}
  for k = 1, #BANKS do t[#t + 1] = k .. ':' .. (idx[k] or 1) .. ':' .. (solved[k] or 0) .. ':' .. (clean[k] or 0) end
  swrite('state.txt', 'bank=' .. bank .. '\nbanks=' .. table.concat(t, ';') .. '\nply=' .. ply ..
    '\nmistakes=' .. mistakes .. '\nshown=' .. tostring(shown) .. '\ndone=' .. tostring(done))
end

local function start(k, i, kp)
  bank = k
  local n = bank_count(k)
  if n == 0 then puzzle, msg = nil, 'No puzzles found.'; return end
  i = ((i - 1) % n) + 1; idx[k] = i
  puzzle = read_puzzle(k, i)
  if not puzzle then msg = 'Could not read puzzle ' .. i .. '.'; return end
  set_fen(puzzle.fen)
  me = turn == 'w' and 'b' or 'w'
  apply(puzzle.moves[1])
  ply, sel, hint, msg, mistakes, shown, done = 2, nil, nil, nil, 0, false, false
  if kp and kp > 2 then while ply < kp and puzzle.moves[ply] do apply(puzzle.moves[ply]); ply = ply + 1 end end
  save()
end

local function play_mine()
  apply(puzzle.moves[ply]); ply = ply + 1
  if puzzle.moves[ply] then apply(puzzle.moves[ply]); ply = ply + 1 end
  sel, hint = nil, nil
  if ply > #puzzle.moves then
    done = true; solved[bank] = (solved[bank] or 0) + 1
    if mistakes == 0 and not shown then clean[bank] = (clean[bank] or 0) + 1 end
    local hw = shown and 'with help' or (mistakes == 0 and 'first try' or (mistakes .. ' wrong move' .. (mistakes > 1 and 's' or '')))
    local o = {}; for th in puzzle.themes:gmatch('%S+') do o[#o + 1] = (th:gsub('(%l)(%u)', '%1 %2'):gsub('(%a)(%d)', '%1 %2'):lower()) end
    msg = 'Solved (' .. hw .. '). ' .. table.concat(o, ', ')
  else msg = 'Good. Your move again.' end
  save()
end

local function sq_xy(s)
  local f, r = (s - 1) % 8, (s - 1) // 8
  if me == 'b' then f, r = 7 - f, 7 - r end
  return BX + f * SQ, BY + (7 - r) * SQ
end
local function vis2sq(c, r) return (me == 'w' and (7 - r) or r) * 8 + (me == 'w' and c or (7 - c)) + 1 end
local function brect(k) local w = (W - 48) // 4; return 12 + (k - 1) * (w + 8), BTN_Y, w, BTN_H end

function on_draw(_, g)
  if not g then return end
  g:clear(0)
  local fl, fm, fs = gf('large'), gf('medium'), gf('small')
  local OF = { fill = true }
  local O1, O2, O4 = { line_width = 1 }, { line_width = 2 }, { line_width = 4 }
  g:text(12, 12, 'Chess puzzles', { font = fl })
  g:text(12, 52, short(BANKS[bank].label .. '  ' .. (idx[bank] or 1) .. '/' .. bank_count(bank) .. '    rating ' ..
    (puzzle and puzzle.rating or '-') .. '    solved ' .. (solved[bank] or 0), 48), { font = fs })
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
  if puzzle then
    g:text(12, 106, done and 'Solved! Press OK for next puzzle.' or ((me == 'w' and 'White' or 'Black') .. ' to move: Arrows + OK to move.'), { font = fm })
    for s = 1, 64 do
      local x, y = sq_xy(s)
      if (((s - 1) % 8) + ((s - 1) // 8)) % 2 == 0 then g:rect(x + 3, y + 3, SQ - 6, SQ - 6, O1) end
      local p = board[s]
      if p then draw_piece(g, p, x + 8, y + 8, OF) end
    end
    g:rect(BX - 2, BY - 2, 8 * SQ + 4, 8 * SQ + 4, O2)
    for k = 1, 8 do
      local fli = me == 'w' and k or 9 - k
      g:text(BX + (k - 1) * SQ + 24, BY + 8 * SQ + 4, FILES:sub(fli, fli), { font = fs })
      g:text(2, BY + (k - 1) * SQ + 18, tostring(me == 'w' and (9 - k) or k), { font = fs })
    end
    if last then
      for _, s in ipairs(last) do
        local x, y = sq_xy(s)
        g:rect(x, y, 14, 4, OF); g:rect(x, y, 4, 14, OF)
        g:rect(x + 42, y, 14, 4, OF); g:rect(x + 52, y, 4, 14, OF)
        g:rect(x, y + 52, 14, 4, OF); g:rect(x, y + 42, 4, 14, OF)
        g:rect(x + 42, y + 52, 14, 4, OF); g:rect(x + 52, y + 42, 4, 14, OF)
      end
    end
    if sel then local x, y = sq_xy(sel); g:rect(x + 1, y + 1, 54, 54, O4); g:rect(x + 6, y + 6, 44, 44, O2) end
    if hint then for _, s in ipairs(hint) do local x, y = sq_xy(s); g:rect(x + 1, y + 1, 54, 54, O2); g:rect(x + 6, y + 6, 44, 44, O2) end end
    if fz == 'grid' then local x, y = sq_xy(vis2sq(cvc, cvr)); g:rect(x, y, SQ, SQ, O4) end
  end
  for k, l in ipairs(wrap(msg or 'Arrows: cursor  ·  OK: select/move  ·  Down at bottom: menu', 'small', W - 24)) do
    if k > 2 then break end; g:text(12, BY + 8 * SQ + 30 + (k - 1) * 22, l, { font = fs })
  end
  for k, b in ipairs(BUTTONS) do local x, y, w, h = brect(k); dbtn(g, x, y, w, h, b, 'medium', 2, fz == 'bar' and bsel == k) end
  local x, y, w, h = brect(4); dbtn(g, x, y, w, h, BANKS[bank].label, 'small', 2, fz == 'bar' and bsel == 4)
end

local function act_bar(k)
  if k == 1 then
    if done or not puzzle then return end
    local w = puzzle.moves[ply]
    if not hint then hint, msg = { sq(w:sub(1, 2)) }, 'Hint: move the framed piece.'
    else hint, msg = { sq(w:sub(1, 2)), sq(w:sub(3, 4)) }, 'Hint: from framed square to the other.' end
  elseif k == 2 then if not done and puzzle then shown = true; play_mine() end
  elseif k == 3 then start(bank, (idx[bank] or 1) + 1)
  else
    local r = { {}, {} }
    for i, b in ipairs(BANKS) do local rw = r[i <= 3 and 1 or 2]; rw[#rw + 1] = { b.label, i } end
    modal, msel = { title = 'Puzzles', lines = { 'From the Lichess puzzle database, easiest first.' }, rows = { r[1], r[2], { { 'Cancel', 0 } } } }, 1
  end
end

local function tap_sq(s)
  if done then start(bank, (idx[bank] or 1) + 1); return end
  if not puzzle or not s then sel = nil; return end
  local p = board[s]
  if p and white(p) == (me == 'w') then sel, msg = (sel == s) and nil or s, nil
  elseif sel then
    local w = puzzle.moves[ply]
    if w and sel == sq(w:sub(1, 2)) and s == sq(w:sub(3, 4)) then play_mine()
    else mistakes, sel, msg = mistakes + 1, nil, 'Not the move. Try again.'; save() end
  else msg = 'Pick one of your pieces first.' end
end

local function pick_modal(v)
  modal, msel = nil, 1
  if v and v > 0 then save(); start(v, idx[v] or 1) end
end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  local h = true
  if (e.type == 'pointer' or e.type == 'touch') and e.phase == 'up' then
    local x, y = e.x or 0, e.y or 0
    if modal then
      local _, b, my, mh = mlay(modal)
      for _, v in ipairs(b) do if x >= v.x and x < v.x + v.w and y >= v.y and y < v.y + v.h then pick_modal(v.b[2]); ctx:invalidate(); return true end end
      if y < my or y > my + mh then modal, msel = nil, 1 end
    else
      for k = 1, 4 do
        local a, b, w, hh = brect(k)
        if x >= a and x < a + w and y >= b and y < b + hh then bsel = k; act_bar(k); ctx:invalidate(); return true end
      end
      if not done and puzzle and x >= BX and x < BX + 8 * SQ and y >= BY and y < BY + 8 * SQ then
        local f, r = (x - BX) // SQ, 7 - (y - BY) // SQ
        if me == 'b' then f, r = 7 - f, 7 - r end
        local s = r * 8 + f + 1
        cvc, cvr, fz = me == 'w' and f or (7 - f), me == 'w' and (7 - r) or r, 'grid'
        tap_sq(s)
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
      if sel then sel, msg = nil, nil elseif fz == 'bar' then fz = 'grid' else h = false end
      if h then ctx:invalidate() end; return h
    end
    if not kok(e) then return true end
    if fz == 'grid' then
      if e.key == 'left' then cvc = (cvc - 1) % 8
      elseif e.key == 'right' then cvc = (cvc + 1) % 8
      elseif e.key == 'up' then if cvr > 0 then cvr = cvr - 1 else fz = 'bar' end
      elseif e.key == 'down' then if cvr < 7 then cvr = cvr + 1 else fz = 'bar' end
      elseif e.key == 'ok' then tap_sq(vis2sq(cvc, cvr)) end
    else
      if e.key == 'left' then bsel = ((bsel - 2) % 4) + 1
      elseif e.key == 'right' then bsel = (bsel % 4) + 1
      elseif e.key == 'up' then fz, cvr = 'grid', 7
      elseif e.key == 'down' then fz, cvr = 'grid', 0
      elseif e.key == 'ok' then act_bar(bsel) end
    end
  end
  ctx:invalidate()
  return h
end

function on_load()
  local t = {}
  for k, v in (sread('state.txt') or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = (v:gsub('%s+$', '')) end
  for ks, i, s, c in (t.banks or ''):gmatch('(%d+):(%d+):(%d+):(%d+)') do
    local k = tonumber(ks); if BANKS[k] then idx[k], solved[k], clean[k] = tonumber(i), tonumber(s), tonumber(c) end
  end
  local b = tonumber(t.bank) or 3; if not BANKS[b] then b = 3 end
  start(b, idx[b] or 1, tonumber(t.ply))
  mistakes, shown = tonumber(t.mistakes) or 0, t.shown == 'true'
  done = t.done == 'true' and puzzle and ply > #puzzle.moves
  if ctx.gc then ctx:gc() end
end
function on_leave() pcall(save) end

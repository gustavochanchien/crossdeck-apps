-- Chess vs AI for CrossDeck (Lua XTApp)
-- Full playable Chess with legal move validation, check/checkmate/stalemate, castling,
-- pawn promotion (Queen), 2-ply Alpha-Beta AI + 2-Player mode, undo, and native keypress + touch.

local W, H = 480, 800
local SQ = 54
local BX = (W - 8 * SQ) // 2
local BY = 112
local BAR_Y = H - 72
local BAR_H = 52
local FILES = "abcdefgh"

-- Piece values (centipawns): uppercase = White, lowercase = Black
local VAL = { P = 100, N = 320, B = 330, R = 500, Q = 900, K = 20000 }
local SYM = {
  K = "K", Q = "Q", R = "R", B = "B", N = "N", P = "P",
  k = "k", q = "q", r = "r", b = "b", n = "n", p = "p",
}

local S = nil
local focus = "grid" -- "grid" | "bar"
local cur_c, cur_r = 4, 6 -- 0..7 (col a..h, row 0=rank8 .. 7=rank1)
local sel = nil      -- selected square index 1..64
local legal_targets = {}
local bar_sel = 1    -- 1=New, 2=Undo, 3=Mode
local status_msg = "White to move"

local function is_white(p) return p and p >= "A" and p <= "Z" end
local function is_black(p) return p and p >= "a" and p <= "z" end
local function side_of(p)
  if not p or p == "." then return nil end
  return is_white(p) and "w" or "b"
end

local function sq_idx(r, c) return r * 8 + c + 1 end
local function idx_rc(i) return (i - 1) // 8, (i - 1) % 8 end

local function init_board()
  local rows = {
    "rnbqkbnr",
    "pppppppp",
    "........",
    "........",
    "........",
    "........",
    "PPPPPPPP",
    "RNBQKBNR",
  }
  local b = {}
  for r = 0, 7 do
    for c = 0, 7 do
      local ch = rows[r + 1]:sub(c + 1, c + 1)
      b[sq_idx(r, c)] = (ch == ".") and nil or ch
    end
  end
  return b
end

local function clone_board(b)
  local nb = {}
  for i = 1, 64 do nb[i] = b[i] end
  return nb
end

local function attacked_by(b, tr, tc, by_side)
  -- Pawns
  local pr = (by_side == "w") and (tr + 1) or (tr - 1)
  local pawn = (by_side == "w") and "P" or "p"
  if pr >= 0 and pr <= 7 then
    if tc > 0 and b[sq_idx(pr, tc - 1)] == pawn then return true end
    if tc < 7 and b[sq_idx(pr, tc + 1)] == pawn then return true end
  end
  -- Knights
  local kn = (by_side == "w") and "N" or "n"
  local kdirs = { { -2, -1 }, { -2, 1 }, { -1, -2 }, { -1, 2 }, { 1, -2 }, { 1, 2 }, { 2, -1 }, { 2, 1 } }
  for _, d in ipairs(kdirs) do
    local nr, nc = tr + d[1], tc + d[2]
    if nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 and b[sq_idx(nr, nc)] == kn then return true end
  end
  -- King
  local kg = (by_side == "w") and "K" or "k"
  for dr = -1, 1 do
    for dc = -1, 1 do
      if dr ~= 0 or dc ~= 0 then
        local nr, nc = tr + dr, tc + dc
        if nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 and b[sq_idx(nr, nc)] == kg then return true end
      end
    end
  end
  -- Rook / Queen (orthogonal)
  local rk, qn = (by_side == "w") and "R" or "r", (by_side == "w") and "Q" or "q"
  for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
    local nr, nc = tr + d[1], tc + d[2]
    while nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 do
      local p = b[sq_idx(nr, nc)]
      if p then
        if p == rk or p == qn then return true end
        break
      end
      nr, nc = nr + d[1], nc + d[2]
    end
  end
  -- Bishop / Queen (diagonal)
  local bs = (by_side == "w") and "B" or "b"
  for _, d in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
    local nr, nc = tr + d[1], tc + d[2]
    while nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 do
      local p = b[sq_idx(nr, nc)]
      if p then
        if p == bs or p == qn then return true end
        break
      end
      nr, nc = nr + d[1], nc + d[2]
    end
  end
  return false
end

local function in_check(b, side)
  local kg = (side == "w") and "K" or "k"
  local opp = (side == "w") and "b" or "w"
  for i = 1, 64 do
    if b[i] == kg then
      local r, c = idx_rc(i)
      return attacked_by(b, r, c, opp)
    end
  end
  return false
end

local function apply_move(b, mv)
  local nb = clone_board(b)
  local p = nb[mv.from]
  nb[mv.from] = nil
  if mv.promo then p = mv.promo end
  nb[mv.to] = p
  if mv.castle == "K" then nb[sq_idx(7, 5)] = nb[sq_idx(7, 7)]; nb[sq_idx(7, 7)] = nil
  elseif mv.castle == "Q" then nb[sq_idx(7, 3)] = nb[sq_idx(7, 0)]; nb[sq_idx(7, 0)] = nil
  elseif mv.castle == "k" then nb[sq_idx(0, 5)] = nb[sq_idx(0, 7)]; nb[sq_idx(0, 7)] = nil
  elseif mv.castle == "q" then nb[sq_idx(0, 3)] = nb[sq_idx(0, 0)]; nb[sq_idx(0, 0)] = nil end
  return nb
end

local function gen_moves(b, side, castle_str)
  local out = {}
  local opp = (side == "w") and "b" or "w"
  local function add(from, to, promo, castle)
    local mv = { from = from, to = to, promo = promo, castle = castle }
    local nb = apply_move(b, mv)
    if not in_check(nb, side) then out[#out + 1] = mv end
  end

  for i = 1, 64 do
    local p = b[i]
    if p and side_of(p) == side then
      local r, c = idx_rc(i)
      local up = p:upper()
      if up == "P" then
        local dir = (side == "w") and -1 or 1
        local start_r = (side == "w") and 6 or 1
        local promo_r = (side == "w") and 0 or 7
        local pr_piece = (side == "w") and "Q" or "q"
        local nr = r + dir
        if nr >= 0 and nr <= 7 then
          local fwd = sq_idx(nr, c)
          if not b[fwd] then
            add(i, fwd, (nr == promo_r) and pr_piece or nil)
            if r == start_r then
              local fwd2 = sq_idx(r + 2 * dir, c)
              if not b[fwd2] then add(i, fwd2) end
            end
          end
          for _, dc in ipairs({ -1, 1 }) do
            local nc = c + dc
            if nc >= 0 and nc <= 7 then
              local cap = sq_idx(nr, nc)
              if b[cap] and side_of(b[cap]) == opp then
                add(i, cap, (nr == promo_r) and pr_piece or nil)
              end
            end
          end
        end
      elseif up == "N" then
        for _, d in ipairs({ { -2, -1 }, { -2, 1 }, { -1, -2 }, { -1, 2 }, { 1, -2 }, { 1, 2 }, { 2, -1 }, { 2, 1 } }) do
          local nr, nc = r + d[1], c + d[2]
          if nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 then
            local to = sq_idx(nr, nc)
            if not b[to] or side_of(b[to]) == opp then add(i, to) end
          end
        end
      elseif up == "K" then
        for dr = -1, 1 do
          for dc = -1, 1 do
            if dr ~= 0 or dc ~= 0 then
              local nr, nc = r + dr, c + dc
              if nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 then
                local to = sq_idx(nr, nc)
                if not b[to] or side_of(b[to]) == opp then add(i, to) end
              end
            end
          end
        end
        if castle_str and not in_check(b, side) then
          if side == "w" and r == 7 and c == 4 then
            if castle_str:find("K") and not b[sq_idx(7, 5)] and not b[sq_idx(7, 6)] and b[sq_idx(7, 7)] == "R"
               and not attacked_by(b, 7, 5, "b") and not attacked_by(b, 7, 6, "b") then
              add(i, sq_idx(7, 6), nil, "K")
            end
            if castle_str:find("Q") and not b[sq_idx(7, 3)] and not b[sq_idx(7, 2)] and not b[sq_idx(7, 1)] and b[sq_idx(7, 0)] == "R"
               and not attacked_by(b, 7, 3, "b") and not attacked_by(b, 7, 2, "b") then
              add(i, sq_idx(7, 2), nil, "Q")
            end
          elseif side == "b" and r == 0 and c == 4 then
            if castle_str:find("k") and not b[sq_idx(0, 5)] and not b[sq_idx(0, 6)] and b[sq_idx(0, 7)] == "r"
               and not attacked_by(b, 0, 5, "w") and not attacked_by(b, 0, 6, "w") then
              add(i, sq_idx(0, 6), nil, "k")
            end
            if castle_str:find("q") and not b[sq_idx(0, 3)] and not b[sq_idx(0, 2)] and not b[sq_idx(0, 1)] and b[sq_idx(0, 0)] == "r"
               and not attacked_by(b, 0, 3, "w") and not attacked_by(b, 0, 2, "w") then
              add(i, sq_idx(0, 2), nil, "q")
            end
          end
        end
      else
        local dirs
        if up == "R" then dirs = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }
        elseif up == "B" then dirs = { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }
        else dirs = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } end
        for _, d in ipairs(dirs) do
          local nr, nc = r + d[1], c + d[2]
          while nr >= 0 and nr <= 7 and nc >= 0 and nc <= 7 do
            local to = sq_idx(nr, nc)
            if not b[to] then
              add(i, to)
            else
              if side_of(b[to]) == opp then add(i, to) end
              break
            end
            nr, nc = nr + d[1], nc + d[2]
          end
        end
      end
    end
  end
  return out
end

local function eval_board(b)
  local sc = 0
  for i = 1, 64 do
    local p = b[i]
    if p then
      local r, c = idx_rc(i)
      local v = VAL[p:upper()] or 0
      -- subtle center bonus
      local center = (3.5 - math.abs(c - 3.5)) * 4 + (3.5 - math.abs(r - 3.5)) * 4
      if is_white(p) then sc = sc + v + center else sc = sc - v - center end
    end
  end
  return sc
end

local function ai_choose(b, side, castle_str)
  local moves = gen_moves(b, side, castle_str)
  if #moves == 0 then return nil end
  -- Order captures first for better alpha-beta pruning
  table.sort(moves, function(a, m2) return (b[a.to] ~= nil) and (b[m2.to] == nil) end)
  local opp = (side == "w") and "b" or "w"
  local best_mv, best_sc = moves[1], (side == "w") and -999999 or 999999
  for _, mv in ipairs(moves) do
    local nb = apply_move(b, mv)
    local replies = gen_moves(nb, opp, "")
    local sc
    if #replies == 0 then
      sc = in_check(nb, opp) and ((side == "w") and 100000 or -100000) or 0
    else
      local worst = (side == "w") and 999999 or -999999
      for _, rp in ipairs(replies) do
        local nb2 = apply_move(nb, rp)
        local v = eval_board(nb2)
        if side == "w" then
          if v < worst then worst = v end
          if worst <= best_sc then break end
        else
          if v > worst then worst = v end
          if worst >= best_sc then break end
        end
      end
      sc = worst
    end
    sc = sc + math.random(-4, 4)
    if (side == "w" and sc > best_sc) or (side == "b" and sc < best_sc) then
      best_sc, best_mv = sc, mv
    end
  end
  return best_mv
end

local function board_to_str(b)
  local t = {}
  for i = 1, 64 do t[i] = b[i] or "." end
  return table.concat(t)
end

local function str_to_board(str)
  local b = {}
  for i = 1, 64 do
    local ch = str:sub(i, i)
    b[i] = (ch ~= "." and ch ~= "") and ch or nil
  end
  return b
end

local board = nil
local hist = {}

local function save(ctx)
  S.board = board_to_str(board)
  if ctx then pcall(function() ctx:save_state() end) end
end

local function update_status()
  local moves = gen_moves(board, S.turn, S.castle)
  if #moves == 0 then
    if in_check(board, S.turn) then
      S.over = true
      status_msg = (S.turn == "w" and "Black" or "White") .. " wins by Checkmate!"
    else
      S.over = true
      status_msg = "Stalemate — Draw!"
    end
  else
    local who = (S.turn == "w") and "White" or "Black"
    status_msg = who .. " to move" .. (in_check(board, S.turn) and " (CHECK!)" or "")
  end
end

local function update_castle(mv)
  local p = board[mv.from]
  local c = S.castle or ""
  if p == "K" then c = c:gsub("[KQ]", "")
  elseif p == "k" then c = c:gsub("[kq]", "")
  elseif mv.from == sq_idx(7, 7) or mv.to == sq_idx(7, 7) then c = c:gsub("K", "")
  elseif mv.from == sq_idx(7, 0) or mv.to == sq_idx(7, 0) then c = c:gsub("Q", "")
  elseif mv.from == sq_idx(0, 7) or mv.to == sq_idx(0, 7) then c = c:gsub("k", "")
  elseif mv.from == sq_idx(0, 0) or mv.to == sq_idx(0, 0) then c = c:gsub("q", "") end
  S.castle = c
end

local function commit_move(ctx, mv)
  hist[#hist + 1] = { b = board_to_str(board), turn = S.turn, castle = S.castle, last = S.last }
  if #hist > 24 then table.remove(hist, 1) end
  update_castle(mv)
  board = apply_move(board, mv)
  S.last = { mv.from, mv.to }
  S.turn = (S.turn == "w") and "b" or "w"
  sel = nil
  legal_targets = {}
  update_status()
  save(ctx)
end

local function new_game(ctx)
  board = init_board()
  hist = {}
  S.turn = "w"
  S.castle = "KQkq"
  S.last = nil
  S.over = false
  sel = nil
  legal_targets = {}
  cur_c, cur_r = 4, 6
  focus = "grid"
  update_status()
  save(ctx)
end

local function undo_move(ctx)
  local steps = (S.mode == 1 and S.turn == "w" and #hist >= 2) and 2 or 1
  for _ = 1, steps do
    local snap = table.remove(hist)
    if not snap then break end
    board = str_to_board(snap.b)
    S.turn = snap.turn
    S.castle = snap.castle
    S.last = snap.last
    S.over = false
  end
  sel = nil
  legal_targets = {}
  update_status()
  save(ctx)
end

local function select_square(ctx, idx)
  if S.over then new_game(ctx); return end
  if sel then
    for _, mv in ipairs(legal_targets) do
      if mv.to == idx then
        commit_move(ctx, mv)
        if not S.over and S.mode == 1 and S.turn == "b" then
          local ai_mv = ai_choose(board, "b", S.castle)
          if ai_mv then commit_move(ctx, ai_mv) end
        end
        return
      end
    end
  end
  local p = board[idx]
  if p and side_of(p) == S.turn then
    if sel == idx then
      sel = nil; legal_targets = {}
    else
      sel = idx
      legal_targets = {}
      for _, mv in ipairs(gen_moves(board, S.turn, S.castle)) do
        if mv.from == idx then legal_targets[#legal_targets + 1] = mv end
      end
    end
  else
    sel = nil; legal_targets = {}
  end
end

local function draw_piece(g, p, x, y)
  local white = is_white(p)
  local cx, cy = x + SQ // 2, y + SQ // 2
  if white then
    g:circle(cx, cy, 20, { fill = true, color = 0 })
    g:circle(cx, cy, 20, { thickness = 3, color = 1 })
    g:text(cx, cy, p:upper(), { font = "large", align = "center", valign = "middle", color = 1, bold = true })
  else
    g:circle(cx, cy, 20, { fill = true, color = 1 })
    g:text(cx, cy, p:upper(), { font = "large", align = "center", valign = "middle", color = 0, bold = true })
  end
end

local function draw_btn(g, x, y, w, h, label, focused)
  if focused then
    g:round_rect(x, y, w, h, 8, { fill = true, color = "light_gray" })
    g:round_rect(x, y, w, h, 8, { thickness = 2, color = 1 })
    g:text(x + w // 2, y + h // 2, label, { font = "small", align = "center", valign = "middle", color = 1, bold = true })
  else
    g:round_rect(x, y, w, h, 8, { thickness = 2 })
    g:text(x + w // 2, y + h // 2, label, { font = "small", align = "center", valign = "middle", bold = true })
  end
end

function on_load(ctx)
  pcall(function()
    local d = ctx.device:display()
    if d and d.w and d.h then W, H = d.w, d.h end
  end)
  pcall(function() math.randomseed(ctx.clock:millis() + (ctx.clock:now().epoch_sec or 0)) end)
  S = ctx.state
  if type(S) ~= "table" then ctx.state = {}; S = ctx.state end
  if type(S.mode) ~= "number" or (S.mode ~= 1 and S.mode ~= 2) then S.mode = 1 end
  if type(S.board) == "string" and #S.board == 64 then
    board = str_to_board(S.board)
    S.turn = (S.turn == "b") and "b" or "w"
    S.castle = S.castle or ""
    update_status()
  else
    new_game(ctx)
  end
end

function on_draw(ctx, g)
  g:clear(0)
  g:text(20, 14, "Chess", { font = "large", bold = true })
  g:text(W - 20, 20, (S.mode == 1) and "vs AI" or "2-Player", { font = "small", align = "right", bold = true })
  g:text(20, 56, status_msg, { font = "medium", bold = (S.over == true) })
  g:line(16, 92, W - 16, 92, { thickness = 2 })

  local target_map = {}
  for _, mv in ipairs(legal_targets) do target_map[mv.to] = true end

  for r = 0, 7 do
    for c = 0, 7 do
      local i = sq_idx(r, c)
      local x, y = BX + c * SQ, BY + r * SQ
      if (r + c) % 2 == 1 then
        -- subtle hatched dark square frame
        g:rect(x + 2, y + 2, SQ - 4, SQ - 4, { thickness = 1 })
        g:line(x + 3, y + SQ - 3, x + 11, y + SQ - 3, { thickness = 2 })
      end
      if S.last and (S.last[1] == i or S.last[2] == i) then
        g:rect(x + 3, y + 3, SQ - 6, SQ - 6, { thickness = 2 })
      end
      if board[i] then draw_piece(g, board[i], x, y) end
      if target_map[i] then
        if board[i] then
          g:rect(x + 3, y + 3, SQ - 6, SQ - 6, { thickness = 4 })
        else
          g:circle(x + SQ // 2, y + SQ // 2, 7, { fill = true, color = 1 })
        end
      end
      if sel == i then
        g:rect(x + 2, y + 2, SQ - 4, SQ - 4, { thickness = 4 })
      end
      if focus == "grid" and cur_r == r and cur_c == c then
        g:rect(x, y, SQ, SQ, { thickness = 4 })
      end
    end
  end
  g:rect(BX - 2, BY - 2, 8 * SQ + 4, 8 * SQ + 4, { thickness = 2 })

  -- File & rank labels
  for k = 0, 7 do
    g:text(BX + k * SQ + SQ // 2, BY + 8 * SQ + 6, FILES:sub(k + 1, k + 1), { font = "small", align = "center" })
    g:text(BX - 12, BY + k * SQ + SQ // 2, tostring(8 - k), { font = "small", align = "center", valign = "middle" })
  end

  g:text(W // 2, BY + 8 * SQ + 38, "White = Ring  ·  Black = Solid  ·  Arrows + OK", { font = "small", align = "center" })
  g:text(W // 2, BY + 8 * SQ + 64, "Down at bottom: menu  ·  Back: deselect / exit", { font = "small", align = "center" })

  local bw = (W - 56) // 3
  draw_btn(g, 16, BAR_Y, bw, BAR_H, "New Game", focus == "bar" and bar_sel == 1)
  draw_btn(g, 28 + bw, BAR_Y, bw, BAR_H, "Undo", focus == "bar" and bar_sel == 2)
  draw_btn(g, 40 + 2 * bw, BAR_Y, bw, BAR_H, (S.mode == 1) and "Mode: AI" or "Mode: 2P", focus == "bar" and bar_sel == 3)
end

local function run_bar(ctx, k)
  if k == 1 then new_game(ctx)
  elseif k == 2 then undo_move(ctx); focus = "grid"
  else S.mode = (S.mode == 1) and 2 or 1; save(ctx); focus = "grid" end
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase ~= "up" and ev.phase ~= nil then return true end
      if sel then sel = nil; legal_targets = {}; ctx:invalidate(); return true end
      if focus == "bar" then focus = "grid"; ctx:invalidate(); return true end
      return false
    end
    if ev.phase == "up" or ev.phase == "release" then return true end
    if focus == "grid" then
      if ev.key == "left" then cur_c = (cur_c - 1) % 8
      elseif ev.key == "right" then cur_c = (cur_c + 1) % 8
      elseif ev.key == "up" then
        if cur_r > 0 then cur_r = cur_r - 1 else focus = "bar" end
      elseif ev.key == "down" then
        if cur_r < 7 then cur_r = cur_r + 1 else focus = "bar" end
      elseif ev.key == "ok" then
        select_square(ctx, sq_idx(cur_r, cur_c))
      end
    else
      if ev.key == "left" then bar_sel = ((bar_sel - 2) % 3) + 1
      elseif ev.key == "right" then bar_sel = (bar_sel % 3) + 1
      elseif ev.key == "up" then focus = "grid"; cur_r = 7
      elseif ev.key == "down" then focus = "grid"; cur_r = 0
      elseif ev.key == "ok" then run_bar(ctx, bar_sel) end
    end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    if x >= BX and x < BX + 8 * SQ and y >= BY and y < BY + 8 * SQ then
      cur_c = (x - BX) // SQ
      cur_r = (y - BY) // SQ
      focus = "grid"
      select_square(ctx, sq_idx(cur_r, cur_c))
      ctx:invalidate()
      return true
    end
    if y >= BAR_Y and y < BAR_Y + BAR_H then
      local bw = (W - 56) // 3
      if x >= 16 and x < 16 + bw then run_bar(ctx, 1)
      elseif x >= 28 + bw and x < 28 + 2 * bw then run_bar(ctx, 2)
      elseif x >= 40 + 2 * bw and x < 40 + 3 * bw then run_bar(ctx, 3) end
      ctx:invalidate()
      return true
    end
  end
  return false
end

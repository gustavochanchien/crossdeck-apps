-- Tic-Tac-Toe for CrossDeck (Lua XTApp)
-- Ported from CrossDeck TicTacToeGame.h: Unbeatable Minimax AI, Casual AI, and 2-Player mode.

local W, H = 480, 800
local CELL = 132
local BX = (W - 3 * CELL) // 2
local BY = 156
local BAR_Y = H - 72
local BAR_H = 54

local LINES = {
  { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 },
  { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 },
  { 1, 5, 9 }, { 3, 5, 7 },
}
local MODES = { "Unbeatable", "Casual", "2-Player" }

local S = nil
local focus = "grid" -- "grid" | "bar"
local cur = 5        -- 1..9 center
local bar_sel = 1    -- 1=New, 2=Mode, 3=Reset Score
local win_line = nil

local function check_winner(b)
  for _, ln in ipairs(LINES) do
    local a = b[ln[1]]
    if a ~= 0 and a == b[ln[2]] and a == b[ln[3]] then return a, ln end
  end
  return 0, nil
end

local function is_full(b)
  for i = 1, 9 do if b[i] == 0 then return false end end
  return true
end

local function minimax(b, maximizing, ai, depth, alpha, beta)
  local opp = (ai == 1) and 2 or 1
  local w = check_winner(b)
  if w == ai then return 10 - depth end
  if w == opp then return depth - 10 end
  if is_full(b) then return 0 end
  if maximizing then
    local best = -100
    for i = 1, 9 do
      if b[i] == 0 then
        b[i] = ai
        local v = minimax(b, false, ai, depth + 1, alpha, beta)
        b[i] = 0
        if v > best then best = v end
        if best > alpha then alpha = best end
        if beta <= alpha then break end
      end
    end
    return best
  else
    local best = 100
    for i = 1, 9 do
      if b[i] == 0 then
        b[i] = opp
        local v = minimax(b, true, ai, depth + 1, alpha, beta)
        b[i] = 0
        if v < best then best = v end
        if best < beta then beta = best end
        if beta <= alpha then break end
      end
    end
    return best
  end
end

local function best_move(b, ai)
  local empty = {}
  for i = 1, 9 do if b[i] == 0 then empty[#empty + 1] = i end end
  if #empty == 0 then return nil end
  if #empty == 9 then return 5 end
  if S.mode == 2 and (math.random(100) <= 38) then
    return empty[math.random(#empty)]
  end
  local best_i, best_sc = empty[1], -1000
  for _, i in ipairs(empty) do
    b[i] = ai
    local sc = minimax(b, false, ai, 0, -1000, 1000)
    b[i] = 0
    if sc > best_sc then best_sc, best_i = sc, i end
  end
  return best_i
end

local function save(ctx)
  if ctx then pcall(function() ctx:save_state() end) end
end

local function new_round(ctx)
  S.board = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }
  S.turn = 1
  S.status = 0 -- 0=play, 1=X won, 2=O won, 3=draw
  win_line = nil
  cur = 5
  focus = "grid"
  save(ctx)
end

local function finish_check()
  local w, ln = check_winner(S.board)
  if w ~= 0 then
    S.status = w
    win_line = ln
    if w == 1 then S.x_wins = (S.x_wins or 0) + 1 else S.o_wins = (S.o_wins or 0) + 1 end
    return true
  elseif is_full(S.board) then
    S.status = 3
    S.draws = (S.draws or 0) + 1
    return true
  end
  return false
end

local function play_cell(ctx, idx)
  if S.status ~= 0 then new_round(ctx); return end
  if S.board[idx] ~= 0 then return end
  S.board[idx] = S.turn
  if finish_check() then save(ctx); return end
  S.turn = (S.turn == 1) and 2 or 1
  if S.mode ~= 3 and S.turn == 2 and S.status == 0 then
    local mv = best_move(S.board, 2)
    if mv then
      S.board[mv] = 2
      if not finish_check() then S.turn = 1 end
    end
  end
  save(ctx)
end

local function draw_x(g, x, y, sz)
  local pad = 26
  g:line(x + pad, y + pad, x + sz - pad, y + sz - pad, { thickness = 6 })
  g:line(x + sz - pad, y + pad, x + pad, y + sz - pad, { thickness = 6 })
end

local function draw_o(g, x, y, sz)
  g:circle(x + sz // 2, y + sz // 2, sz // 2 - 24, { thickness = 6 })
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
  if type(S.mode) ~= "number" or S.mode < 1 or S.mode > 3 then S.mode = 1 end
  if type(S.x_wins) ~= "number" then S.x_wins = 0 end
  if type(S.o_wins) ~= "number" then S.o_wins = 0 end
  if type(S.draws) ~= "number" then S.draws = 0 end
  if type(S.board) ~= "table" or #S.board ~= 9 then
    new_round(ctx)
  else
    local w, ln = check_winner(S.board)
    if w ~= 0 then win_line = ln end
  end
end

function on_draw(ctx, g)
  g:clear(0)
  g:text(20, 16, "Tic-Tac-Toe", { font = "large", bold = true })
  g:text(W - 20, 22, MODES[S.mode], { font = "small", align = "right", bold = true })
  local o_lbl = (S.mode == 3) and "O" or "AI"
  g:text(W // 2, 62, "X: " .. (S.x_wins or 0) .. "    Draws: " .. (S.draws or 0) .. "    " .. o_lbl .. ": " .. (S.o_wins or 0),
         { font = "medium", align = "center" })
  g:line(20, 102, W - 20, 102, { thickness = 2 })

  -- Turn / Status line
  local status_txt
  if S.status == 1 then status_txt = "X wins!  Press OK for next round."
  elseif S.status == 2 then status_txt = o_lbl .. " wins!  Press OK for next round."
  elseif S.status == 3 then status_txt = "Draw!  Press OK for next round."
  else status_txt = (S.turn == 1 and "X" or o_lbl) .. "'s turn" end
  g:text(W // 2, 118, status_txt, { font = "medium", align = "center", bold = (S.status ~= 0) })

  -- 3x3 Board
  for k = 1, 2 do
    g:rect(BX + k * CELL - 2, BY, 4, 3 * CELL, { fill = true, color = 1 })
    g:rect(BX, BY + k * CELL - 2, 3 * CELL, 4, { fill = true, color = 1 })
  end
  for i = 1, 9 do
    local r, c = (i - 1) // 3, (i - 1) % 3
    local x, y = BX + c * CELL, BY + r * CELL
    if S.board[i] == 1 then draw_x(g, x, y, CELL)
    elseif S.board[i] == 2 then draw_o(g, x, y, CELL) end
    if focus == "grid" and cur == i then
      g:rect(x + 6, y + 6, CELL - 12, CELL - 12, { thickness = 4 })
    end
  end
  if win_line then
    local a, b = win_line[1] - 1, win_line[3] - 1
    local x1 = BX + (a % 3) * CELL + CELL // 2
    local y1 = BY + (a // 3) * CELL + CELL // 2
    local x2 = BX + (b % 3) * CELL + CELL // 2
    local y2 = BY + (b // 3) * CELL + CELL // 2
    g:line(x1, y1, x2, y2, { thickness = 5 })
  end

  g:text(W // 2, BY + 3 * CELL + 34, "Arrows: move  ·  OK: place  ·  Down at bottom: menu", { font = "small", align = "center" })

  local bw = (W - 56) // 3
  draw_btn(g, 16, BAR_Y, bw, BAR_H, "New Round", focus == "bar" and bar_sel == 1)
  draw_btn(g, 28 + bw, BAR_Y, bw, BAR_H, "Mode: " .. MODES[S.mode], focus == "bar" and bar_sel == 2)
  draw_btn(g, 40 + 2 * bw, BAR_Y, bw, BAR_H, "Reset Score", focus == "bar" and bar_sel == 3)
end

local function run_bar(ctx, k)
  if k == 1 then new_round(ctx)
  elseif k == 2 then
    S.mode = (S.mode % #MODES) + 1
    new_round(ctx)
  else
    S.x_wins, S.o_wins, S.draws = 0, 0, 0
    new_round(ctx)
  end
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase ~= "up" and ev.phase ~= nil then return true end
      if focus == "bar" then focus = "grid"; ctx:invalidate(); return true end
      return false
    end
    if ev.phase == "up" or ev.phase == "release" then return true end
    if focus == "grid" then
      local r, c = (cur - 1) // 3, (cur - 1) % 3
      if ev.key == "left" then c = (c - 1) % 3; cur = r * 3 + c + 1
      elseif ev.key == "right" then c = (c + 1) % 3; cur = r * 3 + c + 1
      elseif ev.key == "up" then
        if r > 0 then cur = (r - 1) * 3 + c + 1 else focus = "bar" end
      elseif ev.key == "down" then
        if r < 2 then cur = (r + 1) * 3 + c + 1 else focus = "bar" end
      elseif ev.key == "ok" then
        play_cell(ctx, cur)
      end
    else
      if ev.key == "left" then bar_sel = ((bar_sel - 2) % 3) + 1
      elseif ev.key == "right" then bar_sel = (bar_sel % 3) + 1
      elseif ev.key == "up" then focus = "grid"; cur = 7 + ((cur - 1) % 3)
      elseif ev.key == "down" then focus = "grid"; cur = 1 + ((cur - 1) % 3)
      elseif ev.key == "ok" then run_bar(ctx, bar_sel) end
    end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    if x >= BX and x < BX + 3 * CELL and y >= BY and y < BY + 3 * CELL then
      cur = ((y - BY) // CELL) * 3 + ((x - BX) // CELL) + 1
      focus = "grid"
      play_cell(ctx, cur)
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

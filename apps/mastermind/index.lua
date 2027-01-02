-- Mastermind for CrossDeck (Lua XTApp)
-- Ported from CrossDeck MastermindGame.h: 4 slots, 6 symbols (A..F), 10 guesses.

local W, H = 480, 800
local CODE_LEN = 4
local NUM_SYMS = 6
local MAX_GUESSES = 10
local SYMS = { "A", "B", "C", "D", "E", "F" }

local S = nil
local slot_sel = 1      -- 1..4 code slots, 5=Submit, 6=New Game
local guess = { 1, 2, 3, 4 }

local function eval_guess(secret, g)
  local exact, partial = 0, 0
  local sc, gc = { 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0, 0 }
  for i = 1, CODE_LEN do
    if g[i] == secret[i] then
      exact = exact + 1
    else
      sc[secret[i]] = sc[secret[i]] + 1
      gc[g[i]] = gc[g[i]] + 1
    end
  end
  for s = 1, NUM_SYMS do
    partial = partial + math.min(sc[s], gc[s])
  end
  return exact, partial
end

local function save(ctx)
  if ctx then pcall(function() ctx:save_state() end) end
end

local function new_game(ctx)
  S.secret = {}
  for i = 1, CODE_LEN do S.secret[i] = math.random(NUM_SYMS) end
  S.history = {}
  S.status = "play" -- "play" | "won" | "lost"
  guess = { 1, 2, 3, 4 }
  slot_sel = 1
  save(ctx)
end

local function submit(ctx)
  if S.status ~= "play" then new_game(ctx); return end
  if #S.history >= MAX_GUESSES then return end
  local exact, partial = eval_guess(S.secret, guess)
  S.history[#S.history + 1] = {
    c = { guess[1], guess[2], guess[3], guess[4] },
    e = exact,
    p = partial,
  }
  if exact == CODE_LEN then
    S.status = "won"
    S.wins = (S.wins or 0) + 1
    S.streak = (S.streak or 0) + 1
    slot_sel = 6
  elseif #S.history >= MAX_GUESSES then
    S.status = "lost"
    S.streak = 0
    slot_sel = 6
  end
  save(ctx)
end

local function draw_pegs(g, x, y, exact, partial)
  local idx = 0
  for _ = 1, exact do
    local px = x + (idx % 2) * 18
    local py = y + (idx // 2) * 18
    g:circle(px, py, 6, { fill = true, color = 1 })
    idx = idx + 1
  end
  for _ = 1, partial do
    local px = x + (idx % 2) * 18
    local py = y + (idx // 2) * 18
    g:circle(px, py, 6, { thickness = 2 })
    idx = idx + 1
  end
  while idx < 4 do
    local px = x + (idx % 2) * 18
    local py = y + (idx // 2) * 18
    g:circle(px, py, 2, { fill = true, color = 1 })
    idx = idx + 1
  end
end

local function draw_btn(g, x, y, w, h, label, focused)
  if focused then
    g:round_rect(x, y, w, h, 8, { fill = true, color = "light_gray" })
    g:round_rect(x, y, w, h, 8, { thickness = 2, color = 1 })
    g:text(x + w // 2, y + h // 2, label, { font = "medium", align = "center", valign = "middle", color = 1, bold = true })
  else
    g:round_rect(x, y, w, h, 8, { thickness = 2 })
    g:text(x + w // 2, y + h // 2, label, { font = "medium", align = "center", valign = "middle", bold = true })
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
  if type(S.wins) ~= "number" then S.wins = 0 end
  if type(S.streak) ~= "number" then S.streak = 0 end
  if type(S.secret) ~= "table" or #S.secret ~= CODE_LEN then
    new_game(ctx)
  end
end

function on_draw(ctx, g)
  g:clear(0)
  g:text(20, 14, "Mastermind", { font = "large", bold = true })
  g:text(W - 20, 20, "Wins: " .. (S.wins or 0) .. "  Streak: " .. (S.streak or 0), { font = "small", align = "right" })
  g:text(20, 52, "Black dot = Exact   ·   Ring = Right letter, wrong spot", { font = "small" })
  g:line(16, 78, W - 16, 78, { thickness = 2 })

  -- 10 Guess History Rows
  local top_y = 88
  local row_h = 50
  for r = 1, MAX_GUESSES do
    local ry = top_y + (r - 1) * row_h
    g:text(18, ry + 14, string.format("%2d.", r), { font = "small" })
    local entry = S.history[r]
    for c = 1, CODE_LEN do
      local bx = 66 + (c - 1) * 76
      if entry then
        g:round_rect(bx, ry + 4, 62, 42, 6, { thickness = 2 })
        g:text(bx + 31, ry + 25, SYMS[entry.c[c]], { font = "medium", align = "center", valign = "middle", bold = true })
      else
        g:round_rect(bx, ry + 4, 62, 42, 6, { thickness = 1 })
      end
    end
    if entry then
      draw_pegs(g, 396, ry + 15, entry.e, entry.p)
    end
    g:line(16, ry + row_h - 1, W - 16, ry + row_h - 1, { thickness = 1 })
  end

  -- Secret Reveal or Active Guess Input Bar
  local edit_y = top_y + MAX_GUESSES * row_h + 14
  if S.status ~= "play" then
    local sec_str = SYMS[S.secret[1]] .. "  " .. SYMS[S.secret[2]] .. "  " .. SYMS[S.secret[3]] .. "  " .. SYMS[S.secret[4]]
    local title = (S.status == "won") and ("Cracked in " .. #S.history .. " guesses!") or ("Out of tries!  Code: " .. sec_str)
    g:text(W // 2, edit_y + 18, title, { font = "medium", align = "center", bold = true })
  else
    g:text(18, edit_y + 20, "Try:", { font = "medium", bold = true })
    for c = 1, CODE_LEN do
      local bx = 76 + (c - 1) * 86
      local focused = (slot_sel == c)
      if focused then
        g:round_rect(bx, edit_y, 70, 56, 8, { fill = true, color = "light_gray" })
        g:round_rect(bx, edit_y, 70, 56, 8, { thickness = 2, color = 1 })
        g:text(bx + 35, edit_y + 28, SYMS[guess[c]], { font = "large", align = "center", valign = "middle", color = 1, bold = true })
      else
        g:round_rect(bx, edit_y, 70, 56, 8, { thickness = 2 })
        g:text(bx + 35, edit_y + 28, SYMS[guess[c]], { font = "large", align = "center", valign = "middle", bold = true })
      end
    end
  end

  -- Bottom Action Buttons + Hint
  local bar_y = H - 102
  local bw = (W - 48) // 2
  draw_btn(g, 16, bar_y, bw, 50, S.status == "play" and "Submit Guess" or "Play Again", slot_sel == 5)
  draw_btn(g, 32 + bw, bar_y, bw, 50, "New Code", slot_sel == 6)
  g:text(W // 2, H - 30, "Left/Right: slot  ·  Up/Down: A-F  ·  OK: submit", { font = "small", align = "center" })
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      return ev.phase ~= "up" and ev.phase ~= nil
    end
    if ev.phase == "up" or ev.phase == "release" then return true end
    if S.status ~= "play" then
      if ev.key == "left" or ev.key == "right" then slot_sel = (slot_sel == 5) and 6 or 5
      elseif ev.key == "ok" then new_game(ctx) end
      ctx:invalidate()
      return true
    end
    if ev.key == "left" then
      slot_sel = ((slot_sel - 2) % 6) + 1
    elseif ev.key == "right" then
      slot_sel = (slot_sel % 6) + 1
    elseif ev.key == "up" then
      if slot_sel >= 1 and slot_sel <= 4 then
        guess[slot_sel] = (guess[slot_sel] % NUM_SYMS) + 1
      else
        slot_sel = 1
      end
    elseif ev.key == "down" then
      if slot_sel >= 1 and slot_sel <= 4 then
        guess[slot_sel] = ((guess[slot_sel] - 2) % NUM_SYMS) + 1
      else
        slot_sel = 4
      end
    elseif ev.key == "ok" then
      if slot_sel == 6 then new_game(ctx)
      else submit(ctx) end
    end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    local edit_y = 88 + MAX_GUESSES * 50 + 14
    if S.status == "play" and y >= edit_y and y < edit_y + 56 then
      for c = 1, CODE_LEN do
        local bx = 76 + (c - 1) * 86
        if x >= bx and x < bx + 70 then
          slot_sel = c
          guess[c] = (guess[c] % NUM_SYMS) + 1
          ctx:invalidate()
          return true
        end
      end
    end
    local bar_y = H - 102
    local bw = (W - 48) // 2
    if y >= bar_y and y < bar_y + 50 then
      if x >= 16 and x < 16 + bw then submit(ctx)
      elseif x >= 32 + bw and x < 32 + 2 * bw then new_game(ctx) end
      ctx:invalidate()
      return true
    end
  end
  return false
end

-- Battleship for CrossDeck (Lua XTApp)
-- Ported from CrossDeck BattleshipGame.h: 8x8 board, 5 ships {4,3,3,2,2}, Hunt & Target AI.

local W, H = 480, 800
local SIZE = 8
local SHIPS = { 4, 3, 3, 2, 2 }

-- Radar (top enemy board) and Fleet (bottom player board) geometry
local RAD_CS = 46
local RAD_X = (W - SIZE * RAD_CS) // 2
local RAD_Y = 92
local FLT_CS = 24
local FLT_X = 24
local FLT_Y = RAD_Y + SIZE * RAD_CS + 68
local BAR_Y = H - 68
local BAR_H = 52

local S = nil           -- persisted state
local focus = "grid"    -- "grid" | "bar"
local cx, cy = 3, 3     -- radar cursor 0..7
local bar_sel = 1       -- 1 = New Game, 2 = Auto Fire
local msg = "Arrows: aim  ·  OK: fire"
local rng = 0xB4771E5A

local function next_rand()
  rng = (rng * 1664525 + 1013904223) & 0xFFFFFFFF
  return rng
end

local function make_board()
  local ship_id, shots = {}, {}
  for i = 1, SIZE * SIZE do ship_id[i] = 0; shots[i] = 0 end
  return { ship_id = ship_id, shots = shots, hits = { 0, 0, 0, 0, 0 } }
end

local function place_ship(b, idx, x, y, horiz)
  local len = SHIPS[idx]
  if horiz then
    if x < 0 or y < 0 or y >= SIZE or x + len > SIZE then return false end
    for i = 0, len - 1 do if b.ship_id[y * SIZE + x + i + 1] ~= 0 then return false end end
    for i = 0, len - 1 do b.ship_id[y * SIZE + x + i + 1] = idx end
  else
    if x < 0 or y < 0 or x >= SIZE or y + len > SIZE then return false end
    for i = 0, len - 1 do if b.ship_id[(y + i) * SIZE + x + 1] ~= 0 then return false end end
    for i = 0, len - 1 do b.ship_id[(y + i) * SIZE + x + 1] = idx end
  end
  return true
end

local function randomize_fleet(b)
  for _ = 1, 32 do
    for i = 1, SIZE * SIZE do b.ship_id[i] = 0; b.shots[i] = 0 end
    for s = 1, #SHIPS do b.hits[s] = 0 end
    local ok_all = true
    for s = 1, #SHIPS do
      local placed = false
      for _t = 1, 120 do
        local r = next_rand()
        local horiz = ((r >> 24) & 1) == 1
        local x = (r >> 16) % SIZE
        local y = (r >> 8) % SIZE
        if place_ship(b, s, x, y, horiz) then placed = true; break end
      end
      if not placed then ok_all = false; break end
    end
    if ok_all then return end
  end
  for i = 1, SIZE * SIZE do b.ship_id[i] = 0; b.shots[i] = 0 end
  for s = 1, #SHIPS do b.hits[s] = 0; place_ship(b, s, 0, s - 1, true) end
end

local function ships_left(b)
  local alive = 0
  for s = 1, #SHIPS do if (b.hits[s] or 0) < SHIPS[s] then alive = alive + 1 end end
  return alive
end

local function receive_shot(b, x, y)
  if x < 0 or x >= SIZE or y < 0 or y >= SIZE then return nil end
  local i = y * SIZE + x + 1
  if b.shots[i] ~= 0 then return nil end
  local sid = b.ship_id[i]
  if sid == 0 then
    b.shots[i] = 1
    return { hit = false, sunk = 0, all_sunk = false }
  end
  b.shots[i] = 2
  b.hits[sid] = (b.hits[sid] or 0) + 1
  local sunk = (b.hits[sid] >= SHIPS[sid]) and SHIPS[sid] or 0
  return { hit = true, sunk = sunk, all_sunk = (ships_left(b) == 0) }
end

local function ai_pick_shot(target)
  while #S.ai_q > 0 do
    local c = table.remove(S.ai_q, 1)
    local x, y = c % SIZE, c // SIZE
    if target.shots[y * SIZE + x + 1] == 0 then return x, y end
  end
  local cands = {}
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      if target.shots[y * SIZE + x + 1] == 0 and ((x + y) & 1) == 0 then
        cands[#cands + 1] = y * SIZE + x
      end
    end
  end
  if #cands == 0 then
    for y = 0, SIZE - 1 do
      for x = 0, SIZE - 1 do
        if target.shots[y * SIZE + x + 1] == 0 then cands[#cands + 1] = y * SIZE + x end
      end
    end
  end
  if #cands == 0 then return 0, 0 end
  local pick = cands[(next_rand() % #cands) + 1]
  return pick % SIZE, pick // SIZE
end

local function ai_notify(x, y, res)
  if not res or not res.hit then return end
  local dirs = { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }
  for _, d in ipairs(dirs) do
    local nx, ny = x + d[1], y + d[2]
    if nx >= 0 and nx < SIZE and ny >= 0 and ny < SIZE and #S.ai_q < 32 then
      S.ai_q[#S.ai_q + 1] = ny * SIZE + nx
    end
  end
end

local function save(ctx)
  if ctx then pcall(function() ctx:save_state() end) end
end

local function new_game(ctx)
  S.enemy = make_board()
  S.player = make_board()
  randomize_fleet(S.enemy)
  randomize_fleet(S.player)
  S.ai_q = {}
  S.shots = 0
  S.status = "play" -- "play" | "won" | "lost"
  S.last_ai = nil
  cx, cy = 3, 3
  focus = "grid"
  msg = "New battle! Arrows: aim · OK: fire"
  save(ctx)
end

local function fire_at(ctx, x, y)
  if S.status ~= "play" then
    new_game(ctx)
    return
  end
  local res = receive_shot(S.enemy, x, y)
  if not res then
    msg = "Already fired there — pick an open square."
    return
  end
  S.shots = (S.shots or 0) + 1
  if res.all_sunk then
    S.status = "won"
    S.wins = (S.wins or 0) + 1
    msg = "Victory! All enemy ships sunk in " .. S.shots .. " shots!"
    save(ctx)
    return
  end
  local pmsg = res.sunk > 0 and ("Sunk enemy " .. res.sunk .. "-ship!") or (res.hit and "Direct hit!" or "Splash (miss).")
  -- AI counter-fire
  local ax, ay = ai_pick_shot(S.player)
  local ares = receive_shot(S.player, ax, ay)
  S.last_ai = { ax, ay }
  if ares then
    ai_notify(ax, ay, ares)
    if ares.all_sunk then
      S.status = "lost"
      S.losses = (S.losses or 0) + 1
      msg = "Defeat! Enemy sank your fleet. OK: New Game"
      save(ctx)
      return
    end
    local amsg = ares.sunk > 0 and ("AI sunk your " .. ares.sunk .. "-ship!") or (ares.hit and "AI hit you!" or "AI missed.")
    msg = pmsg .. "  " .. amsg
  else
    msg = pmsg
  end
  save(ctx)
end

local function auto_fire(ctx)
  if S.status ~= "play" then new_game(ctx); return end
  local open = {}
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      if S.enemy.shots[y * SIZE + x + 1] == 0 then open[#open + 1] = { x, y } end
    end
  end
  if #open == 0 then return end
  local pick = open[(next_rand() % #open) + 1]
  cx, cy = pick[1], pick[2]
  fire_at(ctx, cx, cy)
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
  local seed = 0xB4771E5A
  pcall(function() seed = (ctx.clock:millis() ~ (ctx.clock:now().epoch_sec or 0)) & 0xFFFFFFFF end)
  if seed ~= 0 then rng = seed end
  S = ctx.state
  if type(S) ~= "table" then ctx.state = {}; S = ctx.state end
  if type(S.wins) ~= "number" then S.wins = 0 end
  if type(S.losses) ~= "number" then S.losses = 0 end
  if type(S.enemy) ~= "table" or type(S.enemy.shots) ~= "table" or #S.enemy.shots ~= SIZE * SIZE then
    new_game(ctx)
  end
end

function on_draw(ctx, g)
  g:clear(0)
  g:text(20, 14, "Battleship", { font = "large", bold = true })
  g:text(W - 20, 20, "W:" .. (S.wins or 0) .. "  L:" .. (S.losses or 0), { font = "small", align = "right" })
  g:text(20, 52, "Enemy Radar  (" .. ships_left(S.enemy) .. " ships left)   Shots: " .. (S.shots or 0), { font = "small" })
  g:line(16, 78, W - 16, 78, { thickness = 2 })

  -- Enemy Radar (8x8)
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      local px, py = RAD_X + x * RAD_CS, RAD_Y + y * RAD_CS
      local idx = y * SIZE + x + 1
      local sh = S.enemy.shots[idx]
      g:rect(px, py, RAD_CS, RAD_CS, { thickness = 1 })
      if sh == 1 then
        g:circle(px + RAD_CS // 2, py + RAD_CS // 2, 5, { fill = true, color = 1 })
      elseif sh == 2 then
        g:rect(px + 4, py + 4, RAD_CS - 8, RAD_CS - 8, { fill = true, color = 1 })
        g:line(px + 9, py + 9, px + RAD_CS - 9, py + RAD_CS - 9, { thickness = 3, color = 0 })
        g:line(px + RAD_CS - 9, py + 9, px + 9, py + RAD_CS - 9, { thickness = 3, color = 0 })
      elseif S.status ~= "play" and S.enemy.ship_id[idx] ~= 0 then
        g:rect(px + 8, py + 8, RAD_CS - 16, RAD_CS - 16, { thickness = 2 })
      end
      if focus == "grid" and cx == x and cy == y then
        g:rect(px + 1, py + 1, RAD_CS - 2, RAD_CS - 2, { thickness = 4 })
      end
    end
  end
  g:rect(RAD_X - 2, RAD_Y - 2, SIZE * RAD_CS + 4, SIZE * RAD_CS + 4, { thickness = 2 })

  -- Status banner
  g:text(W // 2, RAD_Y + SIZE * RAD_CS + 22, msg, { font = "small", align = "center", bold = (S.status ~= "play") })

  -- Compact Player Fleet (bottom left) + Legend (bottom right)
  g:text(FLT_X, FLT_Y - 22, "Your Fleet (" .. ships_left(S.player) .. "/5)", { font = "small", bold = true })
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      local px, py = FLT_X + x * FLT_CS, FLT_Y + y * FLT_CS
      local idx = y * SIZE + x + 1
      local has_ship = S.player.ship_id[idx] ~= 0
      local sh = S.player.shots[idx]
      g:rect(px, py, FLT_CS, FLT_CS, { thickness = 1 })
      if has_ship then
        g:rect(px + 3, py + 3, FLT_CS - 6, FLT_CS - 6, { fill = true, color = 1 })
      end
      if sh == 2 then
        g:line(px + 4, py + 4, px + FLT_CS - 4, py + FLT_CS - 4, { thickness = 2, color = 0 })
        g:line(px + FLT_CS - 4, py + 4, px + 4, py + FLT_CS - 4, { thickness = 2, color = 0 })
      elseif sh == 1 then
        g:circle(px + FLT_CS // 2, py + FLT_CS // 2, 3, { fill = true, color = 1 })
      end
    end
  end
  g:rect(FLT_X - 1, FLT_Y - 1, SIZE * FLT_CS + 2, SIZE * FLT_CS + 2, { thickness = 2 })

  local lx = FLT_X + SIZE * FLT_CS + 22
  g:text(lx, FLT_Y + 4, "Fleet sizes:", { font = "small", bold = true })
  g:text(lx, FLT_Y + 28, "4, 3, 3, 2, 2", { font = "small" })
  g:text(lx, FLT_Y + 62, "Dot  = Miss", { font = "small" })
  g:text(lx, FLT_Y + 86, "Box X = Hit", { font = "small" })
  g:text(lx, FLT_Y + 122, "Arrows: Aim", { font = "small" })
  g:text(lx, FLT_Y + 146, "OK: Fire", { font = "small" })
  g:text(lx, FLT_Y + 170, "Down: Menu", { font = "small" })

  -- Bottom Action Bar
  local bw = (W - 48) // 2
  draw_btn(g, 16, BAR_Y, bw, BAR_H, "New Game", focus == "bar" and bar_sel == 1)
  draw_btn(g, 32 + bw, BAR_Y, bw, BAR_H, "Auto Fire", focus == "bar" and bar_sel == 2)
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
      if ev.key == "left" then cx = (cx - 1) % SIZE
      elseif ev.key == "right" then cx = (cx + 1) % SIZE
      elseif ev.key == "up" then
        if cy > 0 then cy = cy - 1 else focus = "bar" end
      elseif ev.key == "down" then
        if cy < SIZE - 1 then cy = cy + 1 else focus = "bar" end
      elseif ev.key == "ok" then
        fire_at(ctx, cx, cy)
      end
    else
      if ev.key == "left" or ev.key == "right" then bar_sel = (bar_sel == 1) and 2 or 1
      elseif ev.key == "up" then focus = "grid"; cy = SIZE - 1
      elseif ev.key == "down" then focus = "grid"; cy = 0
      elseif ev.key == "ok" then
        if bar_sel == 1 then new_game(ctx) else auto_fire(ctx); focus = "grid" end
      end
    end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    if x >= RAD_X and x < RAD_X + SIZE * RAD_CS and y >= RAD_Y and y < RAD_Y + SIZE * RAD_CS then
      cx = (x - RAD_X) // RAD_CS
      cy = (y - RAD_Y) // RAD_CS
      focus = "grid"
      fire_at(ctx, cx, cy)
      ctx:invalidate()
      return true
    end
    if y >= BAR_Y and y < BAR_Y + BAR_H then
      local bw = (W - 48) // 2
      if x >= 16 and x < 16 + bw then new_game(ctx)
      elseif x >= 32 + bw and x < 32 + 2 * bw then auto_fire(ctx) end
      ctx:invalidate()
      return true
    end
  end
  return false
end

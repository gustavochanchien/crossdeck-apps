-- 2048 Crisp: CrossDeck-native high-contrast e-ink 2048
-- Pure arrow sliding, tiered monochrome tiles, 1-level Undo via OK overlay, persistent state

local W, H = 480, 800
local rng = 0x2048C815

local b = { 0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0 }
local pb = { 0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0 }
local score, best, moves = 0, 0, 0
local pscore, pmoves = 0, 0
local can_undo, won, over = false, false, false
local spawn_i = 0
local menu = false
local msel = 1 -- 1=Undo Move, 2=New Game, 3=Resume

local function nrand()
  rng = (rng * 1664525 + 1013904223) & 0xFFFFFFFF
  return rng
end

local function save_state(ctx)
  if not ctx or not ctx.storage then return end
  local cur, prv = {}, {}
  for i = 1, 16 do
    cur[i] = tostring(b[i] or 0)
    prv[i] = tostring(pb[i] or 0)
  end
  local out = table.concat({
    string.format("%d,%d,%d,%d,%d,%d,%d,%d", score, best, moves, pscore, pmoves, can_undo and 1 or 0, won and 1 or 0, over and 1 or 0),
    table.concat(cur, ","),
    table.concat(prv, ","),
  }, "\n")
  ctx.storage:write("save.txt", out)
end

local function load_state(ctx)
  local raw = ctx.storage:read("save.txt")
  if not raw then return false end
  local lines = {}
  for ln in (raw .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = ln end
  if #lines < 3 then return false end
  local s, be, mv, ps, pm, cu, wn, ov = lines[1]:match("^(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)")
  if not s then return false end
  local i = 0
  for v in lines[2]:gmatch("%d+") do i = i + 1; if i <= 16 then b[i] = tonumber(v) or 0 end end
  if i ~= 16 then return false end
  i = 0
  for v in lines[3]:gmatch("%d+") do i = i + 1; if i <= 16 then pb[i] = tonumber(v) or 0 end end
  score, best, moves = tonumber(s) or 0, tonumber(be) or 0, tonumber(mv) or 0
  pscore, pmoves = tonumber(ps) or 0, tonumber(pm) or 0
  can_undo, won, over = (tonumber(cu) == 1), (tonumber(wn) == 1), (tonumber(ov) == 1)
  return true
end

local function spawn_tile()
  local emp = {}
  for i = 1, 16 do if b[i] == 0 then emp[#emp + 1] = i end end
  if #emp == 0 then return false end
  local idx = emp[(nrand() % #emp) + 1]
  b[idx] = ((nrand() % 10) == 0) and 4 or 2
  spawn_i = idx
  return true
end

local function check_over()
  for i = 1, 16 do if b[i] == 0 then return false end end
  for r = 0, 3 do
    for c = 0, 3 do
      local v = b[r * 4 + c + 1]
      if c < 3 and b[r * 4 + c + 2] == v then return false end
      if r < 3 and b[(r + 1) * 4 + c + 1] == v then return false end
    end
  end
  return true
end

local function new_game(ctx)
  for i = 1, 16 do b[i] = 0; pb[i] = 0 end
  score, moves, pscore, pmoves = 0, 0, 0, 0
  can_undo, won, over, menu = false, false, false, false
  spawn_tile()
  spawn_tile()
  save_state(ctx)
end

local function slide_line(a, c, d, e)
  local vals = {}
  for _, v in ipairs({ a, c, d, e }) do if v ~= 0 then vals[#vals + 1] = v end end
  local out = { 0, 0, 0, 0 }
  local gain, oi, vi = 0, 1, 1
  while vi <= #vals do
    if vi < #vals and vals[vi] == vals[vi + 1] then
      local nv = vals[vi] * 2
      out[oi] = nv
      gain = gain + nv
      vi = vi + 2
    else
      out[oi] = vals[vi]
      vi = vi + 1
    end
    oi = oi + 1
  end
  local moved = (out[1] ~= a or out[2] ~= c or out[3] ~= d or out[4] ~= e)
  return out[1], out[2], out[3], out[4], gain, moved
end

local function move_dir(ctx, dir)
  if over then return false end
  local snap = {}
  for i = 1, 16 do snap[i] = b[i] end
  local any_moved, gain_tot = false, 0

  if dir == "left" or dir == "right" then
    for r = 0, 3 do
      local i1, i2, i3, i4 = r * 4 + 1, r * 4 + 2, r * 4 + 3, r * 4 + 4
      if dir == "right" then i1, i2, i3, i4 = i4, i3, i2, i1 end
      local v1, v2, v3, v4, g, mv = slide_line(b[i1], b[i2], b[i3], b[i4])
      if mv then
        b[i1], b[i2], b[i3], b[i4] = v1, v2, v3, v4
        gain_tot = gain_tot + g
        any_moved = true
      end
    end
  else
    for c = 0, 3 do
      local i1, i2, i3, i4 = c + 1, c + 5, c + 9, c + 13
      if dir == "down" then i1, i2, i3, i4 = i4, i3, i2, i1 end
      local v1, v2, v3, v4, g, mv = slide_line(b[i1], b[i2], b[i3], b[i4])
      if mv then
        b[i1], b[i2], b[i3], b[i4] = v1, v2, v3, v4
        gain_tot = gain_tot + g
        any_moved = true
      end
    end
  end

  if not any_moved then return false end
  for i = 1, 16 do pb[i] = snap[i] end
  pscore, pmoves, can_undo = score, moves, true
  score = score + gain_tot
  if score > best then best = score end
  moves = moves + 1
  spawn_tile()
  for i = 1, 16 do if b[i] >= 2048 then won = true end end
  over = check_over()
  save_state(ctx)
  return true
end

local function do_undo(ctx)
  if not can_undo then return end
  for i = 1, 16 do b[i] = pb[i] end
  score, moves = pscore, pmoves
  can_undo, over, spawn_i = false, false, 0
  save_state(ctx)
end

local function draw_tile(g, x, y, s, v, is_new)
  if v == 0 then
    g:round_rect(x, y, s, s, 10, { thickness = 1, color = 1 })
    g:circle(x + s // 2, y + s // 2, 2, { fill = true, color = 1 })
    return
  end

  local inv = (v >= 128)
  if inv then
    g:round_rect(x, y, s, s, 10, { fill = true, color = 1 })
    if v >= 512 then
      g:round_rect(x + 4, y + 4, s - 8, s - 8, 7, { thickness = 1, color = 0 })
    end
    if v >= 2048 then
      g:round_rect(x + 8, y + 8, s - 16, s - 16, 5, { thickness = 2, color = 0 })
    end
  elseif v >= 32 then
    -- Bold thick border tier (32, 64)
    g:round_rect(x, y, s, s, 10, { thickness = 5, color = 1 })
    if v == 64 then
      g:rect(x + 8, y + 8, 7, 7, { fill = true, color = 1 })
      g:rect(x + s - 15, y + s - 15, 7, 7, { fill = true, color = 1 })
    end
  elseif v >= 8 then
    -- Double border tier (8, 16)
    g:round_rect(x, y, s, s, 10, { thickness = 2, color = 1 })
    g:round_rect(x + 5, y + 5, s - 10, s - 10, 7, { thickness = 1, color = 1 })
  else
    -- Thin crisp border tier (2, 4)
    g:round_rect(x, y, s, s, 10, { thickness = (v == 4) and 2 or 1, color = 1 })
  end

  local txt = tostring(v)
  local fnt = (#txt >= 4) and "medium" or "large"
  local lh = (fnt == "large") and 30 or 24
  g:text(x + s // 2, y + (s - lh) // 2, txt, {
    font = fnt, bold = (v >= 4), align = "center", color = inv and 0 or 1,
  })
  if is_new then
    g:circle(x + s - 11, y + 11, 3, { fill = true, color = inv and 0 or 1 })
  end
end

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W, H = d.w, d.h end
  local seed = 0x2048C815
  pcall(function() seed = (ctx.clock:millis() ~ (ctx.clock:now().epoch_sec or 0)) & 0xFFFFFFFF end)
  if seed ~= 0 then rng = seed end
  if not load_state(ctx) then new_game(ctx) end
end

function on_draw(ctx, g)
  g:clear(0)

  -- Header with Score & Best pills
  g:text(20, 16, "2048", { font = "large", bold = true })
  g:text(20, 50, "CRISP E-INK", { font = "small", bold = true })

  local pw = 112
  local bx2 = W - 20 - pw
  local bx1 = bx2 - 10 - pw
  g:round_rect(bx1, 14, pw, 58, 10, { thickness = 2 })
  g:text(bx1 + pw // 2, 19, "SCORE", { font = "small", align = "center" })
  g:text(bx1 + pw // 2, 40, tostring(score), { font = "medium", bold = true, align = "center" })

  g:round_rect(bx2, 14, pw, 58, 10, { fill = true, color = 1 })
  g:text(bx2 + pw // 2, 19, "BEST", { font = "small", align = "center", color = 0 })
  g:text(bx2 + pw // 2, 40, tostring(best), { font = "medium", bold = true, align = "center", color = 0 })

  g:line(20, 88, W - 20, 88, { thickness = 2 })

  -- 4x4 Board
  local gap = 8
  local board_s = math.min(W - 36, 444)
  local ts = (board_s - gap * 5) // 4
  board_s = ts * 4 + gap * 5
  local bx = (W - board_s) // 2
  local by = 114
  g:round_rect(bx, by, board_s, board_s, 14, { thickness = 3 })

  local max_v = 0
  for r = 0, 3 do
    for c = 0, 3 do
      local idx = r * 4 + c + 1
      local v = b[idx] or 0
      if v > max_v then max_v = v end
      draw_tile(g, bx + gap + c * (ts + gap), by + gap + r * (ts + gap), ts, v, idx == spawn_i)
    end
  end

  -- Status & Legend strip
  local sy = by + board_s + 26
  local st = over and "GAME OVER — Press OK for Undo or New Game"
          or (won and ("2048 REACHED! · Moves: " .. moves .. " · Keep going!")
          or ("Moves: " .. moves .. "   ·   Highest: " .. max_v .. (can_undo and "   ·   Undo Ready" or "")))
  g:text(W // 2, sy, st, { font = "small", bold = (over or won), align = "center" })

  -- Touch-friendly quick pills (OK menu handles keypresses so arrows stay 100% pure!)
  local qy = H - 106
  local qw = (W - 56) // 2
  g:round_rect(20, qy, qw, 48, 10, { thickness = can_undo and 2 or 1 })
  g:text(20 + qw // 2, qy + 14, can_undo and "Undo Move" or "Undo (None)", { font = "small", bold = can_undo, align = "center" })
  g:round_rect(36 + qw, qy, qw, 48, 10, { thickness = 2 })
  g:text(36 + qw + qw // 2, qy + 14, "Menu / New (OK)", { font = "small", bold = true, align = "center" })

  g:text(W // 2, H - 36, "Arrows / Swipe: Slide  ·  OK: Menu / Undo  ·  Back: Exit", { font = "small", align = "center" })

  -- Compact 3-Item OK Menu Overlay
  if menu then
    local mw, mh = 286, 232
    local mx, my = (W - mw) // 2, by + (board_s - mh) // 2
    g:round_rect(mx + 6, my + 6, mw, mh, 12, { fill = true, color = 1 })
    g:round_rect(mx, my, mw, mh, 12, { fill = true, color = 0 })
    g:round_rect(mx, my, mw, mh, 12, { thickness = 3, color = 1 })
    g:text(mx + mw // 2, my + 14, "2048 MENU", { font = "medium", bold = true, align = "center" })
    g:line(mx + 16, my + 46, mx + mw - 16, my + 46, { thickness = 1 })

    local items = {
      can_undo and "Undo Move" or "Undo (None)",
      "New Game",
      "Resume",
    }
    for i = 1, 3 do
      local iy = my + 58 + (i - 1) * 54
      local act = (i == msel)
      if act then
        g:round_rect(mx + 18, iy, mw - 36, 44, 8, { fill = true, color = "light_gray" })
      end
      g:round_rect(mx + 18, iy, mw - 36, 44, 8, { thickness = 2, color = 1 })
      g:text(mx + mw // 2, iy + 11, items[i], { font = "medium", bold = act, align = "center", color = 1 })
    end
  end
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then
        if menu then menu = false; ctx:invalidate(); return true end
        save_state(ctx)
        ctx:quit()
        return false
      end
      return true
    end
    if ev.phase == "up" then return true end

    if menu then
      if ev.key == "up" or ev.key == "left" then msel = (msel == 1) and 3 or (msel - 1)
      elseif ev.key == "down" or ev.key == "right" then msel = (msel % 3) + 1
      elseif ev.key == "ok" then
        if msel == 1 then do_undo(ctx); menu = false
        elseif msel == 2 then new_game(ctx)
        else menu = false end
      end
      ctx:invalidate()
      return true
    end

    if ev.key == "left" or ev.key == "right" or ev.key == "up" or ev.key == "down" then
      if move_dir(ctx, ev.key) then ctx:invalidate() end
    elseif ev.key == "ok" then
      msel = can_undo and 1 or 2
      menu = true
      ctx:invalidate()
    end
    return true
  elseif ev.type == "pointer" or ev.type == "touch" then
    if ev.gesture == "swipe_left" or ev.gesture == "swipe_right" or ev.gesture == "swipe_up" or ev.gesture == "swipe_down" then
      if not menu and move_dir(ctx, ev.gesture:sub(7)) then ctx:invalidate() end
      return true
    elseif ev.gesture == "tap" or (ev.phase == "up" and (not ev.gesture or ev.gesture == "")) then
      local x, y = ev.x or 0, ev.y or 0
      if menu then
        local mw, mh = 286, 232
        local board_s = math.min(W - 36, 444)
        local mx, my = (W - mw) // 2, 114 + (board_s - mh) // 2
        if x >= mx and x <= mx + mw and y >= my + 58 and y <= my + 220 then
          local idx = ((y - (my + 58)) // 54) + 1
          if idx == 1 then do_undo(ctx); menu = false
          elseif idx == 2 then new_game(ctx)
          elseif idx == 3 then menu = false end
        else
          menu = false
        end
        ctx:invalidate(); return true
      end
      local qy = H - 106
      local qw = (W - 56) // 2
      if y >= qy and y <= qy + 48 then
        if x >= 20 and x <= 20 + qw then do_undo(ctx)
        elseif x >= 36 + qw and x <= 36 + qw * 2 then msel = can_undo and 1 or 2; menu = true end
        ctx:invalidate(); return true
      end
    end
  end
  return false
end

function on_leave(ctx)
  save_state(ctx)
end

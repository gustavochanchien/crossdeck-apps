-- Minesweeper Pro: CrossDeck-native e-ink Minesweeper
local W, H = 480, 800
local PRESETS = {
  { n="8x10",  c=8,  r=10, m=12, cs=52 },
  { n="9x12",  c=9,  r=12, m=18, cs=45 },
  { n="10x14", c=10, r=14, m=28, cs=39 },
}
local rng, preset = 0xB00B1E57, 1
local cols, rows, mines, cs, gx, gy = 8, 10, 12, 52, 32, 96
local mine, adj, rev, flg = {}, {}, {}, {}
local placed, status, hit_i = false, "play", 0
local cx, cy, fmode, focus, bsel = 3, 4, false, "grid", 1
local moves, elapsed, wins, best = 0, 0, {0,0,0}, {0,0,0}
local msg = "First click safe · OK: Reveal · Down: Flag Mode"

local function nrand() rng = (rng * 1664525 + 1013904223) & 0xFFFFFFFF; return rng end
local function iof(x, y) return y * cols + x + 1 end
local function fmt_t(s) s = math.max(0, s or 0); return string.format("%02d:%02d", s // 60, s % 60) end
local function txt(g, x, y, s, f, b, al, c) g:text(x, y, s, { font=f or "small", bold=b, align=al, color=c }) end

local function save_st(ctx)
  if ctx and ctx.storage then
    ctx.storage:write("stats.txt", string.format("%d,%d,%d,%d,%d,%d,%d", preset, wins[1], wins[2], wins[3], best[1], best[2], best[3]))
  end
end

local function load_st(ctx)
  local raw = ctx.storage:read("stats.txt")
  if not raw then return end
  local p, w1, w2, w3, b1, b2, b3 = raw:match("^(%d+),(%d+),(%d+),(%d+),(%d+),(%d+),(%d+)")
  if p then
    preset = math.max(1, math.min(3, tonumber(p) or 1))
    wins = { tonumber(w1) or 0, tonumber(w2) or 0, tonumber(w3) or 0 }
    best = { tonumber(b1) or 0, tonumber(b2) or 0, tonumber(b3) or 0 }
  end
end

local function new_game()
  local p = PRESETS[preset]
  cols, rows, mines = p.c, p.r, p.m
  cs = math.min(p.cs, (W - 28) // cols, (H - 244) // rows)
  gx = (W - cols * cs) // 2
  gy = 92 + math.max(0, (H - 244 - rows * cs) // 2)
  mine, adj, rev, flg = {}, {}, {}, {}
  for i = 1, cols * rows do mine[i], adj[i], rev[i], flg[i] = false, 0, false, false end
  placed, status, hit_i, cx, cy, fmode, focus, moves, elapsed = false, "play", 0, cols // 2, rows // 2, false, "grid", 0, 0
  msg = "First click safe · OK: Reveal · Down: Flag Mode"
end

local function each_nb(x, y, fn)
  for dy = -1, 1 do for dx = -1, 1 do
    if dx ~= 0 or dy ~= 0 then
      local nx, ny = x + dx, y + dy
      if nx >= 0 and nx < cols and ny >= 0 and ny < rows then fn(nx, ny, iof(nx, ny)) end
    end
  end end
end

local function place_mines(sx, sy)
  local pool = {}
  for y = 0, rows - 1 do for x = 0, cols - 1 do
    if math.abs(x - sx) > 1 or math.abs(y - sy) > 1 then pool[#pool + 1] = iof(x, y) end
  end end
  for i = #pool, 2, -1 do local j = (nrand() % i) + 1; pool[i], pool[j] = pool[j], pool[i] end
  for i = 1, math.min(mines, #pool) do mine[pool[i]] = true end
  for y = 0, rows - 1 do for x = 0, cols - 1 do
    local cnt = 0
    each_nb(x, y, function(_, _, ni) if mine[ni] then cnt = cnt + 1 end end)
    adj[iof(x, y)] = cnt
  end end
  placed = true
end

local function check_win(ctx)
  for i = 1, cols * rows do if not mine[i] and not rev[i] then return false end end
  status = "won"
  for i = 1, cols * rows do if mine[i] then flg[i] = true end end
  wins[preset] = wins[preset] + 1
  if best[preset] == 0 or elapsed < best[preset] then
    best[preset] = elapsed; msg = "Cleared in " .. fmt_t(elapsed) .. "! New Best!"
  else msg = "Cleared in " .. fmt_t(elapsed) .. "! OK: New" end
  save_st(ctx); return true
end

local function reveal(ctx, sx, sy)
  if status ~= "play" then return end
  local si = iof(sx, sy)
  if flg[si] or rev[si] then return end
  if not placed then place_mines(sx, sy) end
  moves = moves + 1
  if mine[si] then
    rev[si], hit_i, status = true, si, "lost"
    for i = 1, cols * rows do if mine[i] then rev[i] = true end end
    msg = "Boom! Mine triggered · OK for New Game"; return
  end
  local qx, qy, hd = { sx }, { sy }, 1
  rev[si] = true
  while hd <= #qx do
    local x, y = qx[hd], qy[hd]; hd = hd + 1
    if adj[iof(x, y)] == 0 then
      each_nb(x, y, function(nx, ny, ni)
        if not rev[ni] and not flg[ni] and not mine[ni] then
          rev[ni] = true
          if adj[ni] == 0 then qx[#qx + 1] = nx; qy[#qy + 1] = ny end
        end
      end)
    end
  end
  check_win(ctx)
end

local function chord(ctx, x, y)
  local i = iof(x, y)
  if not rev[i] or adj[i] == 0 then return end
  local fc = 0
  each_nb(x, y, function(_, _, ni) if flg[ni] then fc = fc + 1 end end)
  if fc ~= adj[i] then msg = "Place " .. adj[i] .. " flags around cell to chord"; return end
  each_nb(x, y, function(nx, ny, ni)
    if status == "play" and not rev[ni] and not flg[ni] then reveal(ctx, nx, ny) end
  end)
end

local function toggle_flag(x, y)
  if status ~= "play" then return end
  local i = iof(x, y); if rev[i] then return end
  flg[i] = not flg[i]; msg = flg[i] and "Flag placed" or "Flag removed"
end

local function act(ctx, x, y)
  if status ~= "play" then new_game(); return end
  local i = iof(x, y)
  if rev[i] then chord(ctx, x, y)
  elseif fmode then toggle_flag(x, y)
  else reveal(ctx, x, y) end
end

local function draw_flag(g, x, y, s)
  local px, top, bot = x + s // 2 - 4, y + 8, y + s - 9
  local mid = top + (bot - top) // 2 + 1
  g:line(px, top, px, bot, { thickness = 2, color = 1 })
  g:polygon({ px + 1, top, px + s // 3 + 4, (top + mid) // 2, px + 1, mid }, { fill = true, color = 1 })
  g:line(px - 5, bot, px + 7, bot, { thickness = 3, color = 1 })
end

local function draw_mine(g, x, y, s, inv)
  local mx, my, col, bg = x + s // 2, y + s // 2, inv and 0 or 1, inv and 1 or 0
  local r, sp = math.max(5, s // 5), math.max(9, s // 3 + 1)
  local sd = (sp * 7) // 10
  g:line(mx - sp, my, mx + sp, my, { thickness = 2, color = col })
  g:line(mx, my - sp, mx, my + sp, { thickness = 2, color = col })
  g:line(mx - sd, my - sd, mx + sd, my + sd, { thickness = 2, color = col })
  g:line(mx - sd, my + sd, mx + sd, my - sd, { thickness = 2, color = col })
  g:circle(mx, my, r, { fill = true, color = col })
  g:rect(mx - 3, my - 3, 3, 3, { fill = true, color = bg })
end

local function pill(g, x, y, w, h, lbl, actv)
  if actv then
    g:round_rect(x, y, w, h, 8, { fill = true, color = "light_gray" })
  end
  g:round_rect(x, y, w, h, 8, { thickness = 2, color = 1 })
  txt(g, x + w // 2, y + (h - 20) // 2, lbl, "small", true, "center", 1)
end

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W, H = d.w, d.h end
  local seed = 0xB00B1E57
  pcall(function() seed = (ctx.clock:millis() ~ (ctx.clock:now().epoch_sec or 0)) & 0xFFFFFFFF end)
  if seed ~= 0 then rng = seed end
  load_st(ctx); new_game()
  if ctx.set_tick then ctx:set_tick(1000) end
end

function on_tick(ctx)
  if status == "play" and placed then elapsed = elapsed + 1; if elapsed % 10 == 0 then ctx:invalidate() end end
end

function on_draw(ctx, g)
  g:clear(0)
  local fc = 0
  for i = 1, cols * rows do if flg[i] then fc = fc + 1 end end
  local bt = (best[preset] > 0) and (" · Best " .. fmt_t(best[preset])) or ""
  txt(g, 18, 12, "Minesweeper Pro", "large", true)
  txt(g, 18, 46, PRESETS[preset].n .. " · Wins:" .. (wins[1]+wins[2]+wins[3]) .. bt .. " · Mv:" .. moves, "small")

  g:round_rect(W - 178, 14, 74, 48, 8, { fill = true, color = 1 })
  txt(g, W - 141, 18, "MINES", "small", false, "center", 0)
  txt(g, W - 141, 38, tostring(mines - fc), "small", true, "center", 0)
  g:round_rect(W - 96, 14, 78, 48, 8, { thickness = 2 })
  txt(g, W - 57, 18, "TIME", "small", false, "center")
  txt(g, W - 57, 38, fmt_t(elapsed), "small", true, "center")
  g:line(18, 76, W - 18, 76, { thickness = 2 })

  local nf = (cs >= 46) and "large" or "medium"
  local nlh = (nf == "large") and 30 or 24
  for y = 0, rows - 1 do
    for x = 0, cols - 1 do
      local i, px, py = iof(x, y), gx + x * cs, gy + y * cs
      g:rect(px, py, cs, cs, { thickness = 1 })
      if not rev[i] then
        g:pattern_rect(px + 3, py + 3, cs - 6, cs - 6, 1, { color = 1 })
        g:rect(px + 2, py + 2, cs - 4, cs - 4, { thickness = 1 })
        if flg[i] then
          g:rect(px + 4, py + 4, cs - 8, cs - 8, { fill = true, color = 0 })
          draw_flag(g, px, py, cs)
        end
      elseif mine[i] then
        local hit = (i == hit_i)
        if hit then g:rect(px + 1, py + 1, cs - 2, cs - 2, { fill = true, color = 1 }) end
        draw_mine(g, px, py, cs, hit)
      elseif adj[i] > 0 then
        local n = adj[i]
        txt(g, px + cs // 2, py + (cs - nlh) // 2, tostring(n), nf, n >= 2, "center")
        if n >= 3 then g:rect(px + cs - 7, py + 4, 3, 3, { fill = true, color = 1 }) end
      end
      if focus == "grid" and cx == x and cy == y then
        g:rect(px + 1, py + 1, cs - 2, cs - 2, { thickness = 4 })
        if fmode then g:rect(px + 5, py + 5, 7, 7, { fill = true, color = 1 }) end
      end
    end
  end
  g:rect(gx - 2, gy - 2, cols * cs + 4, rows * cs + 4, { thickness = 3 })

  local by, bw = H - 102, (W - 56) // 3
  txt(g, W // 2, by - 28, msg, "small", status ~= "play", "center")
  pill(g, 18, by, bw, 48, fmode and "Mode: FLAG" or "Mode: Reveal", (focus == "bar" and bsel == 1) or fmode)
  pill(g, 28 + bw, by, bw, 48, "Size: " .. PRESETS[preset].n, focus == "bar" and bsel == 2)
  pill(g, 38 + bw * 2, by, bw, 48, "New Game", focus == "bar" and bsel == 3)
  txt(g, W // 2, H - 36, "Arrows: Move  ·  OK: Act / Hold: Flip Mode  ·  Down: Bar", "small", false, "center")
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then
        if focus == "bar" then focus = "grid"; ctx:invalidate(); return true end
        save_st(ctx); ctx:quit(); return false
      end
      return true
    end
    if ev.phase == "up" then return true end
    if ev.phase == "hold" then
      if ev.key == "ok" then fmode = not fmode; msg = fmode and "Flag Mode ON" or "Reveal Mode ON"; ctx:invalidate() end
      return true
    end
    if focus == "grid" then
      if ev.key == "left" then cx = (cx - 1) % cols elseif ev.key == "right" then cx = (cx + 1) % cols
      elseif ev.key == "up" then if cy > 0 then cy = cy - 1 else focus = "bar" end
      elseif ev.key == "down" then if cy < rows - 1 then cy = cy + 1 else focus = "bar" end
      elseif ev.key == "ok" then act(ctx, cx, cy) end
    else
      if ev.key == "left" then bsel = (bsel == 1) and 3 or (bsel - 1)
      elseif ev.key == "right" then bsel = (bsel % 3) + 1
      elseif ev.key == "up" then focus = "grid"; cy = rows - 1
      elseif ev.key == "down" then focus = "grid"; cy = 0
      elseif ev.key == "ok" then
        if bsel == 1 then fmode = not fmode; msg = fmode and "Flag Mode ON" or "Reveal Mode ON"; focus = "grid"
        elseif bsel == 2 then preset = (preset % 3) + 1; save_st(ctx); new_game()
        else new_game() end
      end
    end
    ctx:invalidate(); return true
  elseif ev.type == "pointer" or ev.type == "touch" then
    local x, y = ev.x or 0, ev.y or 0
    if ev.gesture == "long" and x >= gx and x < gx + cols * cs and y >= gy and y < gy + rows * cs then
      cx, cy, focus = (x - gx) // cs, (y - gy) // cs, "grid"
      toggle_flag(cx, cy); ctx:invalidate(); return true
    elseif ev.gesture == "tap" or (ev.phase == "up" and (not ev.gesture or ev.gesture == "")) then
      if x >= gx and x < gx + cols * cs and y >= gy and y < gy + rows * cs then
        cx, cy, focus = (x - gx) // cs, (y - gy) // cs, "grid"
        act(ctx, cx, cy); ctx:invalidate(); return true
      end
      local by, bw = H - 102, (W - 56) // 3
      if y >= by and y <= by + 48 then
        local idx = ((x - 18) // (bw + 10)) + 1
        if idx == 1 then fmode = not fmode; msg = fmode and "Flag Mode ON" or "Reveal Mode ON"
        elseif idx == 2 then preset = (preset % 3) + 1; save_st(ctx); new_game()
        elseif idx == 3 then new_game() end
        focus = "grid"; ctx:invalidate(); return true
      end
    end
  end
  return false
end

function on_leave(ctx) save_st(ctx) end

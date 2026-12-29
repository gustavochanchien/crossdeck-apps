-- Magic 8-Ball for CrossDeck (Lua XTApp)
-- Supports physical shake via ctx.device:shake() on X3/X4 IMU, plus Select/Right/Tap.

local W, H = 480, 800

local ANSWERS = {
  { "It is", "certain." },
  { "It is", "decidedly so." },
  { "Without", "a doubt." },
  { "Yes,", "definitely." },
  { "You may", "rely on it." },
  { "As I see it,", "yes." },
  { "Most", "likely." },
  { "Outlook", "good." },
  { "Yes." },
  { "Signs point", "to yes." },
  { "Reply hazy,", "try again." },
  { "Ask again", "later." },
  { "Better not", "tell you now." },
  { "Cannot", "predict now." },
  { "Concentrate", "and ask again." },
  { "Don't count", "on it." },
  { "My reply", "is no." },
  { "My sources", "say no." },
  { "Outlook not", "so good." },
  { "Very", "doubtful." },
}

local answer_idx = 0   -- 0 = resting "8" face
local shake_count = 0
local rng_state = 1337
local has_imu = false

local function next_rand()
  rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
  return rng_state
end

local function trigger_shake(ctx)
  local now = 0
  pcall(function() now = ctx.clock:millis() end)
  rng_state = (rng_state ~ now ~ (shake_count * 7919)) & 0x7FFFFFFF
  local idx = (next_rand() % #ANSWERS) + 1
  if idx == answer_idx then
    idx = (idx % #ANSWERS) + 1
  end
  answer_idx = idx
  shake_count = shake_count + 1
  if ctx and ctx.state then
    ctx.state.shakes = shake_count
    ctx.state.last = answer_idx
    pcall(function() ctx:save_state() end)
  end
  if ctx then ctx:invalidate() end
end

function on_load(ctx)
  pcall(function()
    local disp = ctx.device:display()
    if disp and disp.w and disp.h then
      W, H = disp.w, disp.h
    end
  end)
  pcall(function()
    has_imu = ctx.device.has_imu == true
  end)
  if ctx.state then
    shake_count = tonumber(ctx.state.shakes) or 0
  end
  local seed = 42
  pcall(function() seed = ctx.clock:millis() end)
  rng_state = (seed + shake_count * 31337 + 17) & 0x7FFFFFFF
  if has_imu then
    pcall(function() ctx:set_tick(80) end)
  end
end

function on_tick(ctx)
  if not has_imu then return end
  local ok, shook = pcall(function() return ctx.device:shake() end)
  if ok and shook then
    trigger_shake(ctx)
  end
end

function on_input(ctx, ev)
  if not ev then return false end
  if ev.type == "key" and (ev.phase == "down" or ev.phase == "up" or not ev.phase) then
    if ev.key == "ok" or ev.key == "right" or ev.key == "down" then
      trigger_shake(ctx)
      return true
    elseif ev.key == "left" or ev.key == "up" then
      if answer_idx ~= 0 then
        answer_idx = 0
        ctx:invalidate()
      end
      return true
    end
  elseif ev.type == "pointer" or ev.type == "touch" then
    if ev.phase == "up" then
      if ev.gesture == "swipe_left" then
        if answer_idx ~= 0 then
          answer_idx = 0
          ctx:invalidate()
        end
      else
        trigger_shake(ctx)
      end
      return true
    end
  end
  return false
end

function on_draw(ctx, g)
  g:clear(0)

  local cx = W // 2
  local header_y = 26
  g:text(cx, header_y, "Magic 8-Ball", { font = ctx.fonts.large, align = "center", bold = true })
  if shake_count > 0 then
    g:text(cx, header_y + 38, "Shakes: " .. tostring(shake_count), { font = ctx.fonts.small, align = "center" })
  end

  local ball_r = math.min(W - 48, H - 240) // 2
  local cy = H // 2 + 8

  -- Outer billiard ball
  g:circle(cx, cy, ball_r, { fill = true, color = 1 })
  -- Specular rim ring
  g:circle(cx, cy, ball_r - 6, { fill = false, color = 0, line_width = 2 })

  if answer_idx == 0 then
    -- Classic resting "8" face
    local inner_r = math.floor(ball_r * 0.48)
    g:circle(cx, cy, inner_r, { fill = true, color = 0 })
    g:circle(cx, cy, inner_r - 4, { fill = false, color = 1, line_width = 2 })
    g:text(cx, cy - 4, "8", { font = ctx.fonts.large, align = "center", valign = "middle", color = 1, bold = true })
    g:text(cx, cy + 36, "ASK", { font = ctx.fonts.small, align = "center", valign = "middle", color = 1 })
  else
    -- Inner circular window + white answer triangle
    local win_r = math.floor(ball_r * 0.62)
    g:circle(cx, cy, win_r, { fill = false, color = 0, line_width = 3 })

    local tri_top = cy - math.floor(win_r * 0.80)
    local tri_bot = cy + math.floor(win_r * 0.72)
    local tri_half_w = math.floor(win_r * 0.84)
    g:polygon({
      { cx, tri_top },
      { cx - tri_half_w, tri_bot },
      { cx + tri_half_w, tri_bot },
    }, { fill = true, color = 0 })

    local lines = ANSWERS[answer_idx] or { "Ask again", "later." }
    local line_h = 26
    local total_h = #lines * line_h
    local start_y = cy + 20 - (total_h // 2)
    for i = 1, #lines do
      g:text(cx, start_y + (i - 1) * line_h, lines[i], {
        font = ctx.fonts.medium,
        align = "center",
        valign = "middle",
        color = 1,
        bold = true,
      })
    end
  end

  local hint = has_imu and "Shake or Select: Ask  ·  Left: Reset" or "Select / Tap: Ask  ·  Left: Reset"
  g:text(cx, H - 48, hint, { font = ctx.fonts.small, align = "center" })
end

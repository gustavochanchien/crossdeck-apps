-- QR Wallet for CrossDeck (Lua XTApp)
-- Ported from CrossDeck QrWalletActivity: save named QR codes, pin, view full-screen & lockscreen.

local W, H = 480, 800
local S = nil
local mode = "list"     -- "list" | "show"
local focus = "rows"    -- "rows" | "bar"
local sel = 1
local bar_sel = 1       -- 1=Add, 2=Pin, 3=Delete, 4=Lockscreen
local qr_img = nil
local qr_text_cached = nil

local function release_qr()
  if qr_img then pcall(function() qr_img:release() end); qr_img = nil; qr_text_cached = nil end
end

local function ensure_qr(ctx, payload, sz)
  if qr_text_cached == payload and qr_img then return qr_img end
  release_qr()
  local ok, im = pcall(function() return ctx.qr:encode(payload, { size = sz }) end)
  if ok and im then qr_img = im; qr_text_cached = payload; return im end
  return nil
end

local function save_items(ctx)
  pcall(function() ctx:save_state() end)
  -- Also save active/pinned QR for lockscreen.lua
  local pick = S.items[sel] or S.items[1]
  for _, it in ipairs(S.items) do if it.pin then pick = it; break end end
  if pick then
    pcall(function() ctx.storage:write("lock_qr.txt", (pick.title or "QR") .. "\n" .. (pick.payload or "")) end)
  end
end

local function is_lock(ctx)
  local ok, v = pcall(function() return ctx.lockscreen and ctx.lockscreen:is_default() end)
  return ok and v == true
end

local function add_qr(ctx)
  pcall(function()
    ctx.input:text({ title = "QR Label (e.g. Wi-Fi, Website)", text = "", max_bytes = 40 }, function(_, title)
      if type(title) ~= "string" or #title == 0 then return end
      ctx.input:text({ title = "QR Link / Text", text = "", max_bytes = 220 }, function(_, payload)
        if type(payload) ~= "string" or #payload == 0 then return end
        S.items[#S.items + 1] = { title = title, payload = payload, pin = (#S.items == 0) }
        sel = #S.items
        focus = "rows"
        save_items(ctx)
        ctx:invalidate()
      end)
    end)
  end)
end

local function run_bar(ctx, k)
  if k == 1 then
    add_qr(ctx)
  elseif k == 2 then
    local it = S.items[sel]
    if it then
      local was = it.pin
      for _, x in ipairs(S.items) do x.pin = false end
      it.pin = not was
      save_items(ctx)
    end
  elseif k == 3 then
    if S.items[sel] then
      table.remove(S.items, sel)
      if sel > #S.items then sel = math.max(1, #S.items) end
      if #S.items == 0 then focus = "bar"; bar_sel = 1 end
      save_items(ctx)
    end
  elseif k == 4 then
    save_items(ctx)
    if is_lock(ctx) then
      pcall(function() ctx.lockscreen:clear_default() end)
      pcall(function() ctx.dialog:toast("Lockscreen disabled") end)
    else
      pcall(function() ctx.lockscreen:set_default(3600) end)
      pcall(function() ctx.dialog:toast("QR Wallet lockscreen enabled!") end)
    end
  end
end

local function draw_btn(g, x, y, w, h, label, focused)
  if focused then
    g:round_rect(x, y, w, h, 8, { fill = true, color = "light_gray" })
    g:round_rect(x, y, w, h, 8, { thickness = 2, color = 1 })
    g:text(x + w // 2, y + h // 2, label, { font = "small", align = "center", valign = "middle", color = 1, bold = true })
  else
    g:round_rect(x, y, w, h, 8, { thickness = 1 })
    g:text(x + w // 2, y + h // 2, label, { font = "small", align = "center", valign = "middle", bold = true })
  end
end

function on_load(ctx)
  pcall(function()
    local d = ctx.device:display()
    if d and d.w and d.h then W, H = d.w, d.h end
  end)
  S = ctx.state
  if type(S) ~= "table" then ctx.state = {}; S = ctx.state end
  if type(S.items) ~= "table" then
    S.items = {
      { title = "CrossDeck Apps", payload = "https://github.com/gustavochanchien/crossdeck-apps", pin = true },
    }
  end
  if #S.items == 0 then focus = "bar" end
end

function on_leave() release_qr() end

function on_draw(ctx, g)
  g:clear(0)
  if mode == "show" and S.items[sel] then
    local it = S.items[sel]
    g:text(W // 2, 24, it.title, { font = "large", align = "center", bold = true })
    g:line(24, 64, W - 24, 64, { thickness = 2 })
    local qsz = 320
    local im = ensure_qr(ctx, it.payload, qsz)
    local qx, qy = (W - qsz) // 2, 110
    if im then
      g:image(im, qx, qy)
    else
      g:rect(qx, qy, qsz, qsz, { thickness = 2 })
      g:text(W // 2, qy + qsz // 2, "QR encode unavailable", { font = "medium", align = "center", valign = "middle" })
    end
    g:text(W // 2, qy + qsz + 32, (it.payload or ""):sub(1, 46), { font = "small", align = "center" })
    g:text(W // 2, H - 36, "Left/Right: next card  ·  Back / OK: list", { font = "small", align = "center" })
    return
  end

  g:text(20, 16, "QR Wallet", { font = "large", bold = true })
  g:text(W - 20, 22, #S.items .. " saved", { font = "small", align = "right" })
  g:line(16, 56, W - 16, 56, { thickness = 2 })

  if #S.items == 0 then
    g:round_rect(28, 180, W - 56, 160, 12, { thickness = 2 })
    g:text(W // 2, 226, "No QR codes saved yet", { font = "large", align = "center", bold = true })
    g:text(W // 2, 276, "Press OK on Add below to create one.", { font = "small", align = "center" })
  else
    local top_y, rh = 68, 72
    local vis = math.max(1, (H - 190) // rh)
    local st = (sel > vis) and (sel - vis + 1) or 1
    for i = st, math.min(#S.items, st + vis - 1) do
      local it = S.items[i]
      local ry = top_y + (i - st) * rh
      local on = (focus == "rows" and sel == i)
      g:round_rect(16, ry, W - 32, rh - 8, 8, on and { fill = true, color = "light_gray" } or { thickness = 1 })
      local ttl = (it.pin and "* " or "") .. (it.title or "QR")
      g:text(28, ry + 10, ttl, { font = "medium", bold = true, color = 1 })
      g:text(28, ry + 38, (it.payload or ""):sub(1, 44), { font = "small", color = 1 })
    end
  end

  local bs = { "Add", "Pin", "Delete", is_lock(ctx) and "Lock: On" or "Lock" }
  local bar_y, bar_h = H - 102, 50
  local bw = (W - 32 - 3 * 8) // 4
  for k, lbl in ipairs(bs) do
    draw_btn(g, 16 + (k - 1) * (bw + 8), bar_y, bw, bar_h, lbl, focus == "bar" and bar_sel == k)
  end
  g:text(W // 2, H - 30, "Up/Down: pick  ·  OK: show QR  ·  Down at bottom: menu", { font = "small", align = "center" })
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase ~= "up" and ev.phase ~= nil then return true end
      if mode == "show" then mode = "list"; ctx:invalidate(); return true end
      if focus == "bar" and #S.items > 0 then focus = "rows"; ctx:invalidate(); return true end
      return false
    end
    if ev.phase == "up" or ev.phase == "release" then return true end
    if mode == "show" then
      if #S.items > 0 and (ev.key == "right" or ev.key == "down") then sel = (sel % #S.items) + 1
      elseif #S.items > 0 and (ev.key == "left" or ev.key == "up") then sel = ((sel - 2) % #S.items) + 1
      elseif ev.key == "ok" then mode = "list" end
      ctx:invalidate()
      return true
    end
    if focus == "rows" and #S.items > 0 then
      if ev.key == "up" then
        if sel > 1 then sel = sel - 1 else focus = "bar" end
      elseif ev.key == "down" then
        if sel < #S.items then sel = sel + 1 else focus = "bar" end
      elseif ev.key == "left" or ev.key == "right" then
        focus = "bar"
      elseif ev.key == "ok" then
        mode = "show"
      end
    else
      if ev.key == "left" then bar_sel = ((bar_sel - 2) % 4) + 1
      elseif ev.key == "right" then bar_sel = (bar_sel % 4) + 1
      elseif ev.key == "up" or ev.key == "down" then
        if #S.items > 0 then focus = "rows" end
      elseif ev.key == "ok" then run_bar(ctx, bar_sel) end
    end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    if mode == "show" then mode = "list"; ctx:invalidate(); return true end
    local bar_y, bar_h = H - 102, 50
    if y >= bar_y and y < bar_y + bar_h then
      local bw = (W - 32 - 3 * 8) // 4
      local k = (x - 16) // (bw + 8) + 1
      if k >= 1 and k <= 4 then bar_sel = k; run_bar(ctx, k); ctx:invalidate(); return true end
    elseif y >= 68 and #S.items > 0 then
      local rh = 72
      local vis = math.max(1, (H - 190) // rh)
      local st = (sel > vis) and (sel - vis + 1) or 1
      local idx = st + (y - 68) // rh
      if idx >= 1 and idx <= #S.items then sel = idx; mode = "show"; ctx:invalidate(); return true end
    end
  end
  return false
end

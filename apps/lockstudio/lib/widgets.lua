-- Lockscreen Studio layout router: loads only 1 widget bank at a time & unloads between slots!
local M = {}

local WDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local ui = {}

function ui.clip(g, txt, font, maxW, bold)
  txt = tostring(txt or "")
  if g:measure(txt, { font = font, bold = bold }) <= maxW then return txt end
  local lo, hi = 0, #txt
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if g:measure(txt:sub(1, mid) .. "...", { font = font, bold = bold }) <= maxW then lo = mid else hi = mid - 1 end
  end
  return (lo <= 0) and "..." or (txt:sub(1, lo) .. "...")
end

function ui.card(g, x, y, w, h, title, badge)
  g:round_rect(x, y, w, h, 10, { fill = true, color = "white" })
  g:round_rect(x, y, w, h, 10, { thickness = 2 })
  if title and #title > 0 then
    g:text(x + 12, y + 8, title, { font = "small", bold = true })
    if badge and #badge > 0 then
      g:text(x + w - 12 - g:measure(badge, { font = "small" }), y + 8, badge, { font = "small" })
    end
    g:line(x + 10, y + 28, x + w - 10, y + 28, { thickness = 1 })
  end
end

local function unloadAll(ctx)
  if ctx.unload then
    ctx:unload("lib/weather")
    ctx:unload("lib/w_reading")
    ctx:unload("lib/w_sys")
  end
end

local function drawOne(ctx, g, id, x, y, w, h, cfg, now)
  unloadAll(ctx)
  if id == "weather" then
    local m = require("lib/weather")
    m.drawCard(ctx, g, x, y, w, h, cfg, now, ui)
  elseif id == "reading" then
    local m = require("lib/w_reading")
    m.draw(ctx, g, x, y, w, h, cfg, now, ui)
  else
    local m = require("lib/w_sys")
    if m[id] then m[id](ctx, g, x, y, w, h, cfg, now, ui) end
  end
  unloadAll(ctx)
end

function M.render(ctx, g, cfg, isPreview)
  local sw, sh = g:size()
  g:clear("white")
  local now = ctx.clock:now()
  local mx = 14
  local ds, ts = "CrossDeck", ""
  if now and now.valid then
    ds = string.format("%s, %s %d", WDAYS[(now.weekday or 0) + 1] or "", MONS[now.month or 1] or "", now.day or 1)
    local h12 = (now.hour or 0) % 12; if h12 == 0 then h12 = 12 end
    ts = string.format("%d:%02d %s", h12, now.minute or 0, ((now.hour or 0) >= 12) and "PM" or "AM")
  end
  local b = ctx.device:battery() or { percent = 0, charging = false }
  local rs = string.format("%s  %d%%%s", ts, math.floor(tonumber(b.percent) or 0), b.charging and "+" or "")
  g:text(mx, 12, ds, { font = "medium", bold = true })
  g:text(sw - mx - g:measure(rs, { font = "small", bold = true }), 15, rs, { font = "small", bold = true })
  g:line(mx, 40, sw - mx, 40, { thickness = 2 })

  local active = {}
  for i = 1, 3 do
    local r = cfg.rows[i]
    if r and ((r.left and r.left ~= "none") or (r.mode == "split" and r.right and r.right ~= "none")) then
      active[#active + 1] = r
    end
  end
  local topY, gap, cw = 50, 12, sw - mx * 2
  local uh = sh - topY - (isPreview and 34 or 14)
  if #active == 0 then
    g:text(mx, 120, "No widgets enabled. Open Layout & Slots.", { font = "medium" })
  else
    local rh = math.floor((uh - gap * (#active - 1)) / #active)
    for i = 1, #active do
      local r, ry = active[i], topY + (i - 1) * (rh + gap)
      if r.mode == "split" then
        local hw = math.floor((cw - gap) / 2)
        if r.left ~= "none" then drawOne(ctx, g, r.left, mx, ry, hw, rh, cfg, now) end
        if r.right ~= "none" then drawOne(ctx, g, r.right, mx + hw + gap, ry, cw - hw - gap, rh, cfg, now) end
      else
        drawOne(ctx, g, r.left, mx, ry, cw, rh, cfg, now)
      end
    end
  end
  if isPreview then
    local hint = "PREVIEW - Press Back or Tap to return"
    g:text(math.floor((sw - g:measure(hint, { font = "small", bold = true })) / 2), sh - 24, hint, { font = "small", bold = true })
  end
end

return M

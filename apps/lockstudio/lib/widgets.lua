-- Lockscreen Studio layout router: loads only 1 widget bank at a time & unloads between slots!
local M = {}

local WDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local ui = { dark = false, bg = "white", fg = "black" }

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
  g:round_rect(x, y, w, h, 10, { fill = true, color = ui.bg })
  g:round_rect(x, y, w, h, 10, { thickness = 2, color = ui.fg })
  if title and #title > 0 then
    g:text(x + 12, y + 8, title, { font = "small", bold = true, color = ui.fg })
    if badge and #badge > 0 then
      g:text(x + w - 12 - g:measure(badge, { font = "small" }), y + 8, badge, { font = "small", color = ui.fg })
    end
    g:line(x + 10, y + 28, x + w - 10, y + 28, { thickness = 1, color = ui.fg })
  end
end

local loadedBank = nil

local function unloadBank(ctx, bank)
  if bank and ctx.unload then ctx:unload(bank) end
end

local function unloadAll(ctx)
  if ctx.unload then
    ctx:unload("lib/weather")
    ctx:unload("lib/w_reading")
    ctx:unload("lib/w_sys")
  end
  loadedBank = nil
end

local function drawOne(ctx, g, id, x, y, w, h, cfg, now)
  local bank = (id == "weather") and "lib/weather" or ((id == "reading") and "lib/w_reading" or "lib/w_sys")
  if loadedBank and loadedBank ~= bank then
    unloadBank(ctx, loadedBank)
    loadedBank = nil
  end
  local m = require(bank)
  loadedBank = bank
  if id == "weather" then
    m.drawCard(ctx, g, x, y, w, h, cfg, now, ui)
  elseif id == "reading" then
    m.draw(ctx, g, x, y, w, h, cfg, now, ui)
  elseif m[id] then
    m[id](ctx, g, x, y, w, h, cfg, now, ui)
  end
end

function M.render(ctx, g, cfg, isPreview)
  ui.dark = (cfg and cfg.dark_mode == true)
  ui.bg = ui.dark and "black" or "white"
  ui.fg = ui.dark and "white" or "black"

  local sw, sh = g:size()
  g:clear(ui.bg)
  local now = ctx.clock:now()
  local mx = 14
  local ds = "CrossDeck"
  if now and now.valid then
    ds = string.format("%s, %s %d", WDAYS[(now.weekday or 0) + 1] or "", MONS[now.month or 1] or "", now.day or 1)
  end
  local b = ctx.device:battery() or { percent = 0, charging = false }
  local rs = string.format("%d%%%s", math.floor(tonumber(b.percent) or 0), b.charging and "+" or "")
  g:text(mx, 12, ds, { font = "medium", bold = true, color = ui.fg })
  g:text(sw - mx - g:measure(rs, { font = "small", bold = true }), 15, rs, { font = "small", bold = true, color = ui.fg })
  g:line(mx, 40, sw - mx, 40, { thickness = 2, color = ui.fg })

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
    g:text(mx, 120, "No widgets enabled. Open Layout & Slots.", { font = "medium", color = ui.fg })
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
    g:text(math.floor((sw - g:measure(hint, { font = "small", bold = true })) / 2), sh - 24, hint, { font = "small", bold = true, color = ui.fg })
  end
  unloadAll(ctx)
end

return M

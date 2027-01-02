-- Lockscreen Studio Home screen module (~5.5 KB, unloaded when entering sub-screens, Preview, or Wi-Fi).
local cfgMod = require("lib/cfg")
local M = {}

local O_SM = { font = "small", color = "black" }
local O_SMB = { font = "small", bold = true, color = "black" }
local O_MDB = { font = "medium", bold = true, color = "black" }
local O_LGB = { font = "large", bold = true, color = "black" }
local O_S1 = { thickness = 1, color = "black" }
local O_S2 = { thickness = 2, color = "black" }
local O_FG = { fill = true, color = "light_gray" }
local O_FB = { fill = true, color = "black" }
local O_FW = { fill = true, color = "white" }
local O_SW1 = { thickness = 1, color = "white" }
local O_SW2 = { thickness = 2, color = "white" }
local O_SMW = { font = "small", bold = true, color = "white" }

local SCHED_LBL = { [86400] = "Midnight Only", [21600] = "Every 6 Hours", [10800] = "Every 3 Hours", [3600] = "Hourly" }

local function schedLbl(sec)
  return SCHED_LBL[sec] or (math.floor((sec or 3600) / 60) .. "m")
end

local function clip(g, txt, opt, maxW)
  txt = tostring(txt or "")
  if maxW <= 8 or g:measure(txt, opt) <= maxW then return txt end
  local lo, hi = 0, #txt
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if g:measure(txt:sub(1, mid) .. "...", opt) <= maxW then lo = mid else hi = mid - 1 end
  end
  return (lo <= 0) and "..." or (txt:sub(1, lo) .. "...")
end

local function drawPill(g, x, y, txt, filled)
  local pw = g:measure(txt, O_SMB) + 14
  g:round_rect(x, y, pw, 22, 6, filled and O_FB or O_S1)
  g:text(x + 7, y + 3, txt, filled and O_SMW or O_SMB)
  return pw
end

local function drawMiniWireframe(g, cfg, x, y, w, h)
  local dk = cfg.dark_mode
  local s1, s2 = dk and O_SW1 or O_S1, dk and O_SW2 or O_S2
  g:round_rect(x, y, w, h, 8, dk and O_FB or O_FW)
  g:round_rect(x, y, w, h, 8, s2)
  g:line(x + 7, y + 7, x + 46, y + 7, s2)
  g:line(x + w - 22, y + 7, x + w - 7, y + 7, s2)
  g:line(x + 6, y + 14, x + w - 6, y + 14, s1)
  local topY, rh, cw, S = y + 18, math.floor((h - 29) / 3), w - 10, cfgMod.WIDGET_SHORT
  local txtOpt = dk and O_SMW or O_SM
  local function slot(sx, sy, sw, sh, lbl)
    g:round_rect(sx, sy, sw, sh, 5, s1)
    local tx = clip(g, lbl, txtOpt, sw - 6)
    g:text(sx + math.floor((sw - g:measure(tx, txtOpt)) / 2), sy + math.max(1, math.floor((sh - 16) / 2)), tx, txtOpt)
  end
  for i = 1, 3 do
    local r, ry = cfg.rows[i], topY + (i - 1) * (rh + 3)
    if r.mode == "split" then
      local hw = math.floor((cw - 3) / 2)
      slot(x + 5, ry, hw, rh, S[r.left] or r.left)
      slot(x + 8 + hw, ry, cw - hw - 3, rh, S[r.right] or r.right)
    else
      slot(x + 5, ry, cw, rh, S[r.left] or r.left)
    end
  end
end

local function homeItems(ctx, cfg)
  local def = ctx.lockscreen and ctx.lockscreen:is_default() or false
  local city, ph = cfg.weather_city or "", cfg.photo_path or ""
  return {
    { id = "preview", t = "Preview Lockscreen", s = "Live full-screen render", v = "VIEW" },
    { id = "set_def", t = def and "Active Lockscreen" or "Set as Lockscreen", s = def and "Shown on sleep" or "Use on sleep", v = def and "ON" or "OFF", hi = def },
    { id = "dark", t = "Dark Mode", s = "Invert lockscreen colors", v = cfg.dark_mode and "DARK" or "LIGHT", hi = cfg.dark_mode },
    { id = "layout", t = "Layout & Widget Slots", s = "3 rows · single or split", v = ">" },
    { id = "weather", t = "Weather Setup", s = (#city > 0) and city or "IP locate or city search", v = cfg.weather_days .. "d · °" .. cfg.weather_unit },
    { id = "reading", t = "Reading Stats", s = cfgMod.READING_STYLE_LABELS[cfg.reading_style] or cfg.reading_style, v = ">" },
    { id = "qr", t = "QR Code", s = (cfg.qr_label or "Scan Me") .. " · " .. (cfg.qr_text or ""):sub(1, 20), v = ">" },
    { id = "photo", t = "Photo Card", s = (#ph > 0) and (ph:match("([^/]+)$") or ph) or "Pick image from SD", v = (#ph > 0) and "SET" or "NONE", hi = (#ph > 0) },
    { id = "notes", t = "Notes Card", s = (cfg.notes_source == "auto") and "Auto (Notes App)" or "Custom Note", v = (cfg.notes_source == "auto") and "AUTO" or "CUSTOM" },
    { id = "schedule", t = "Wake & Refresh", s = "Wake interval", v = schedLbl(cfg.wake_interval_sec) },
  }
end

local function activate(ctx, st, it)
  if not it then return end
  local cfg = st.cfg
  if it.id == "preview" then
    st.screen = "preview"
  elseif it.id == "set_def" then
    cfgMod.save(ctx, cfg)
    ctx.dialog:toast((ctx.lockscreen and ctx.lockscreen:set_default(cfg.wake_interval_sec)) and "Lockscreen enabled!" or "Failed")
  elseif it.id == "dark" then
    cfg.dark_mode = not cfg.dark_mode
    cfgMod.save(ctx, cfg)
    ctx.dialog:toast(cfg.dark_mode and "Dark Mode ON" or "Light Mode ON")
  elseif it.id == "photo" then
    st.photoList = (ctx.system and ctx.system.list_photos) and ctx.system:list_photos() or {}
    st.screen = "photo"; st.sel = 1
  else
    st.screen = it.id; st.sel = 1
  end
  ctx:invalidate()
end

function M.draw(ctx, g, st)
  local cfg = st.cfg
  local sw, sh = g:size()
  g:clear("white")
  local items = homeItems(ctx, cfg)
  if st.sel < 1 then st.sel = 1 elseif st.sel > #items then st.sel = #items end

  local bw = g:measure("Exit", O_SMB) + 18
  local bx = sw - bw - 14
  g:round_rect(bx, 10, bw, 28, 7, O_S1)
  g:text(bx + 9, 16, "Exit", O_SMB)
  local cnt = st.sel .. "/" .. #items
  local cw = g:measure(cnt, O_SM)
  g:text(bx - 8 - cw, 16, cnt, O_SM)
  g:text(16, 12, clip(g, "Lockscreen Studio", O_LGB, bx - cw - 34), O_LGB)
  g:line(14, 48, sw - 14, 48, O_S2)

  g:round_rect(14, 56, sw - 28, 102, 10, O_S1)
  drawMiniWireframe(g, cfg, 22, 63, 140, 88)
  local rx, rw = 172, sw - 196
  local def = ctx.lockscreen and ctx.lockscreen:is_default() or false
  local p1 = drawPill(g, rx, 66, def and "ACTIVE" or "INACTIVE", def)
  drawPill(g, rx + p1 + 8, 66, cfg.dark_mode and "DARK" or "LIGHT", cfg.dark_mode)
  g:text(rx, 95, clip(g, (#(cfg.weather_city or "") > 0) and cfg.weather_city or "Weather: Not set", O_SMB, rw), O_SMB)
  g:text(rx, 115, clip(g, schedLbl(cfg.wake_interval_sec) .. " · " .. cfg.weather_days .. "d · °" .. cfg.weather_unit, O_SM, rw), O_SM)
  g:text(rx, 135, clip(g, "Tap preview for full screen", O_SM, rw), O_SM)

  local top, rh = 168, 58
  local vis = math.max(1, math.floor((sh - top - 38) / rh))
  local hasScroll = (#items > vis)
  local rowW, startI = sw - (hasScroll and 38 or 28), (st.sel > vis) and (st.sel - vis + 1) or 1
  for i = startI, math.min(#items, startI + vis - 1) do
    local it, ry, on = items[i], top + (i - startI) * rh, (i == st.sel)
    local bh = rh - 8
    g:round_rect(14, ry, rowW, bh, 8, on and O_FG or O_S1)
    local pw = g:measure(it.v, O_SMB) + 14
    drawPill(g, 14 + rowW - pw - 10, ry + math.floor((bh - 22) / 2), it.v, it.hi == true)
    local tw = rowW - pw - 36
    g:text(24, ry + 6, clip(g, it.t, O_MDB, tw), O_MDB)
    g:text(24, ry + 29, clip(g, it.s, O_SM, tw), O_SM)
  end
  if hasScroll then
    local sx, shT = sw - 16, vis * rh - 8
    g:round_rect(sx, top, 5, shT, 2, O_S1)
    local th = math.max(18, math.floor((shT * vis) / #items))
    g:round_rect(sx, top + math.floor(((shT - th) * (startI - 1)) / math.max(1, #items - vis)), 5, th, 2, O_FB)
  end
  g:line(14, sh - 34, sw - 14, sh - 34, O_S1)
  g:text(16, sh - 24, "Up/Down: Move · OK/Tap: Select · Back", O_SM)
end

function M.input(ctx, ev, st)
  local items = homeItems(ctx, st.cfg)
  if ev.type == "key" and ev.key == "back" then
    if ev.phase == "up" or not ev.phase then return false end
    return true
  end
  if ev.type == "key" and (ev.phase == "down" or ev.phase == "hold" or not ev.phase) then
    if ev.key == "up" or ev.key == "left" then st.sel = ((st.sel - 2) % #items) + 1; ctx:invalidate(); return true
    elseif ev.key == "down" or ev.key == "right" then st.sel = (st.sel % #items) + 1; ctx:invalidate(); return true
    elseif ev.key == "ok" then activate(ctx, st, items[st.sel]); return true end
  elseif ev.gesture == "tap" then
    local d = ctx.device:display()
    if ev.y <= 48 and ev.x >= d.width - 118 then ctx:quit(); return true end
    if ev.y >= 56 and ev.y <= 158 and ev.x >= 14 and ev.x <= 166 then st.screen = "preview"; ctx:invalidate(); return true end
    local top, rh = 168, 58
    local vis = math.max(1, math.floor((d.height - top - 38) / rh))
    local startI = (st.sel > vis) and (st.sel - vis + 1) or 1
    if ev.y >= top and ev.y < top + vis * rh then
      local idx = startI + math.floor((ev.y - top) / rh)
      if idx >= 1 and idx <= #items then st.sel = idx; activate(ctx, st, items[idx]); return true end
    end
  end
  return false
end

return M

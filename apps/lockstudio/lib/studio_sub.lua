-- Lockscreen Studio sub-screens module (unloaded when on Home, Preview, or Wi-Fi ops).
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
local O_SMWR = { font = "small", color = "white" }

local SCHED = {
  { 86400, "Midnight Only", "Best battery" }, { 21600, "Every 6 Hours", "Balanced" },
  { 10800, "Every 3 Hours", "Frequent" }, { 3600, "Hourly", "Best charge graph" },
}
local TITLES = {
  layout = "Layout & Slots", weather = "Weather Setup", city_pick = "Select City",
  reading = "Reading Stats", qr = "QR Code", photo = "Photo Card", notes = "Notes Card", schedule = "Wake Schedule",
}
local PRESETS = {
  p1 = { { "single", "weather", "none" }, { "single", "reading", "none" }, { "split", "moon", "charge" } },
  p2 = { { "single", "photo", "none" }, { "single", "reading", "none" }, { "split", "qr", "wifi" } },
  p3 = { { "single", "reading", "none" }, { "single", "notes", "none" }, { "split", "moon", "weather" } },
}

local function cyc(list, cur)
  for i = 1, #list do if list[i] == cur then return list[(i % #list) + 1] end end
  return list[1]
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

local function rowSum(r)
  local S = cfgMod.WIDGET_SHORT
  return (r.mode == "split") and ((S[r.left] or r.left) .. " | " .. (S[r.right] or r.right)) or (S[r.left] or r.left)
end

local function listGeom(screen, sh)
  local top = (screen == "layout") and 216 or ((screen == "row_edit") and 206 or 58)
  return top, 58, math.max(1, math.floor((sh - top - 38) / 58))
end

local function subItems(ctx, st)
  local cfg, screen = st.cfg, st.screen
  local S = cfgMod.WIDGET_SHORT
  if screen == "layout" then
    local lbls = { "Row 1 (Top)", "Row 2 (Middle)", "Row 3 (Bottom)" }
    local it = {}
    for i = 1, 3 do it[i] = { id = "r" .. i, t = lbls[i], s = rowSum(cfg.rows[i]), v = (cfg.rows[i].mode == "split") and "SPLIT" or "1-COL" } end
    it[4] = { id = "p1", t = "Preset: Daily Dashboard", s = "Weather + Reading + Moon/Charge", v = "APPLY" }
    it[5] = { id = "p2", t = "Preset: Gallery & Utility", s = "Photo + Reading + QR/Wi-Fi", v = "APPLY" }
    it[6] = { id = "p3", t = "Preset: Reader Focus", s = "Reading + Notes + Moon/Weather", v = "APPLY" }
    return it
  elseif screen == "row_edit" then
    local r = cfg.rows[st.editRow]
    local it = {
      { id = "mode", t = "Row Mode", s = (r.mode == "split") and "2 side-by-side cards" or "Single full-width", v = (r.mode == "split") and "SPLIT" or "SINGLE", hi = (r.mode == "split") },
      { id = "left", t = (r.mode == "split") and "Left Widget" or "Widget", s = "Select to cycle", v = S[r.left] or r.left },
    }
    if r.mode == "split" then it[3] = { id = "right", t = "Right Widget", s = "Select to cycle", v = S[r.right] or r.right } end
    return it
  elseif screen == "weather" then
    local rf = (cfg.weather_refresh == "midnight") and "MIDNIGHT" or ((cfg.weather_refresh == "every_6h") and "6H" or "MANUAL")
    return {
      { id = "ip", t = "One-Time IP Locate", s = (#(cfg.weather_city or "") > 0) and cfg.weather_city or "Auto-detect over Wi-Fi", v = "LOCATE" },
      { id = "city", t = "City Lookup & Save", s = "Search city name", v = "SEARCH" },
      { id = "days", t = "Forecast Days", s = "Cached offline", v = cfg.weather_days .. " DAYS" },
      { id = "ref", t = "Auto-Refresh Rule", s = "Lockscreen sync schedule", v = rf },
      { id = "batt", t = "Min Battery to Pull", s = "Skip sync below level", v = ">" .. cfg.weather_min_batt .. "%" },
      { id = "unit", t = "Temperature Unit", s = "Fahrenheit or Celsius", v = "°" .. cfg.weather_unit },
      { id = "now", t = "Refresh Forecast Now", s = "Connect Wi-Fi & sync", v = "SYNC" },
    }
  elseif screen == "city_pick" then
    local it = {}
    for i, c in ipairs(st.cityResults) do it[i] = { id = "c", t = c.city, s = string.format("%.2f, %.2f", c.lat, c.lon), v = "PICK", d = c } end
    return it
  elseif screen == "reading" then
    return {
      { id = "style", t = "Card Style", s = cfgMod.READING_STYLE_LABELS[cfg.reading_style] or cfg.reading_style, v = "CYCLE" },
      { id = "period", t = "Time Focus", s = cfgMod.READING_PERIOD_LABELS[cfg.reading_period] or cfg.reading_period, v = "CYCLE" },
    }
  elseif screen == "qr" then
    return {
      { id = "qt", t = "Edit QR Link / Text", s = (cfg.qr_text or ""):sub(1, 36), v = "EDIT" },
      { id = "ql", t = "Edit QR Title", s = cfg.qr_label or "Scan Me", v = "EDIT" },
    }
  elseif screen == "photo" then
    local it = {
      { id = "pc", t = "Edit Caption", s = (#(cfg.photo_caption or "") > 0) and cfg.photo_caption or "(None)", v = "EDIT" },
      { id = "px", t = "Clear Photo", s = "Leave card empty", v = "CLEAR" },
    }
    for _, p in ipairs(st.photoList) do
      local eq = (p == cfg.photo_path)
      it[#it + 1] = { id = "p", t = p:match("([^/]+)$") or p, s = p, v = eq and "SET" or "PICK", hi = eq, p = p }
    end
    return it
  elseif screen == "notes" then
    local ext = (ctx.system and ctx.system.read_notes) and ctx.system:read_notes() or { installed = false }
    return {
      { id = "ns", t = "Notes Source", s = (cfg.notes_source == "auto") and (ext.installed and "Synced w/ Notes App" or "Auto (Custom fallback)") or "Custom only",
        v = (cfg.notes_source == "auto") and "AUTO" or "CUSTOM", hi = (cfg.notes_source == "auto") },
      { id = "ne", t = "Edit Custom Note", s = (cfg.custom_note or ""):sub(1, 36), v = "EDIT" },
    }
  elseif screen == "schedule" then
    local it = {}
    for i, s in ipairs(SCHED) do
      local eq = (cfg.wake_interval_sec == s[1])
      it[i] = { id = "sc", t = s[2], s = s[3], v = eq and "ON" or "", hi = eq, sec = s[1] }
    end
    return it
  end
  return {}
end

local function drawPill(g, x, y, txt, filled)
  local pw = g:measure(txt, O_SMB) + 14
  g:round_rect(x, y, pw, 22, 6, filled and O_FB or O_S1)
  g:text(x + 7, y + 3, txt, filled and O_SMW or O_SMB)
  return pw
end

local function drawBigWireframe(g, cfg, x, y, w, h, activeRow)
  local dk = cfg.dark_mode
  local s1, s2 = dk and O_SW1 or O_S1, dk and O_SW2 or O_S2
  local tB, tR = dk and O_SMW or O_SMB, dk and O_SMWR or O_SM
  g:round_rect(x, y, w, h, 8, dk and O_FB or O_FW)
  g:round_rect(x, y, w, h, 8, s2)
  g:text(x + 10, y + 4, "Date", tB)
  local bt = dk and "DARK · 85%" or "LIGHT · 85%"
  g:text(x + w - 10 - g:measure(bt, tR), y + 4, bt, tR)
  g:line(x + 6, y + 20, x + w - 6, y + 20, s1)
  local topY, rh, cw, S = y + 26, math.floor((h - 44) / 3), w - 16, cfgMod.WIDGET_SHORT
  local function slot(sx, sy, sw, sh, lbl, hi)
    if hi then g:round_rect(sx, sy, sw, sh, 5, O_FG); g:round_rect(sx, sy, sw, sh, 5, s2)
    else g:round_rect(sx, sy, sw, sh, 5, s1) end
    local opt = hi and O_SMB or tR
    local tx = clip(g, lbl, opt, sw - 6)
    g:text(sx + math.floor((sw - g:measure(tx, opt)) / 2), sy + math.max(1, math.floor((sh - 16) / 2)), tx, opt)
  end
  for i = 1, 3 do
    local r, ry, hi = cfg.rows[i], topY + (i - 1) * (rh + 5), (i == activeRow)
    if r.mode == "split" then
      local hw = math.floor((cw - 5) / 2)
      slot(x + 8, ry, hw, rh, "R" .. i .. ": " .. (S[r.left] or r.left), hi)
      slot(x + 13 + hw, ry, cw - hw - 5, rh, S[r.right] or r.right, hi)
    else
      slot(x + 8, ry, cw, rh, "R" .. i .. ": " .. (S[r.left] or r.left), hi)
    end
  end
end

local function goBack(ctx, st)
  st.statusLine = ""
  if st.screen == "row_edit" then st.screen = "layout"; st.sel = st.editRow
  elseif st.screen == "city_pick" then st.screen = "weather"; st.sel = 2
  else st.screen = "home"; st.sel = 1 end
  ctx:invalidate()
end

local function activate(ctx, st, it, startNetOp)
  if not it then return end
  local cfg, screen = st.cfg, st.screen
  if screen == "layout" then
    if it.id == "r1" or it.id == "r2" or it.id == "r3" then
      st.editRow = tonumber(it.id:sub(2)); st.screen = "row_edit"; st.sel = 1
    elseif PRESETS[it.id] then
      cfg.rows = {}
      for i = 1, 3 do local r = PRESETS[it.id][i]; cfg.rows[i] = { mode = r[1], left = r[2], right = r[3] } end
      cfgMod.save(ctx, cfg); ctx.dialog:toast("Preset applied")
    end
  elseif screen == "row_edit" then
    local r = cfg.rows[st.editRow]
    if it.id == "mode" then
      r.mode = (r.mode == "split") and "single" or "split"
      if r.mode == "split" and r.right == "none" then r.right = "moon" end
    elseif it.id == "left" then r.left = cyc(cfgMod.WIDGET_IDS, r.left)
    elseif it.id == "right" then r.right = cyc(cfgMod.WIDGET_IDS, r.right) end
    cfgMod.save(ctx, cfg)
  elseif screen == "weather" then
    if it.id == "ip" then startNetOp(ctx, "Connecting Wi-Fi & locating...", "ip", nil); return
    elseif it.id == "city" then
      ctx.input:text({ title = "Enter City", text = cfg.weather_city or "", max_bytes = 64 }, function(_, text)
        if not text or #text < 2 then return end
        st.cityResults = {}
        startNetOp(ctx, "Connecting Wi-Fi & searching...", "city", text)
      end)
      return
    elseif it.id == "days" then cfg.weather_days = cyc({ 3, 5, 7, 14 }, cfg.weather_days); cfgMod.save(ctx, cfg)
    elseif it.id == "ref" then cfg.weather_refresh = cyc({ "midnight", "every_6h", "manual" }, cfg.weather_refresh); cfgMod.save(ctx, cfg)
    elseif it.id == "batt" then cfg.weather_min_batt = cyc({ 20, 30, 40, 50 }, cfg.weather_min_batt); cfgMod.save(ctx, cfg)
    elseif it.id == "unit" then cfg.weather_unit = (cfg.weather_unit == "C") and "F" or "C"; cfgMod.save(ctx, cfg)
    elseif it.id == "now" then startNetOp(ctx, "Connecting Wi-Fi & syncing...", "now", nil); return end
  elseif screen == "city_pick" and it.d then
    startNetOp(ctx, "Fetching forecast for " .. it.d.city .. "...", "pick", it.d); return
  elseif screen == "reading" then
    if it.id == "style" then cfg.reading_style = cyc(cfgMod.READING_STYLES, cfg.reading_style)
    else cfg.reading_period = cyc(cfgMod.READING_PERIODS, cfg.reading_period) end
    cfgMod.save(ctx, cfg)
  elseif screen == "qr" then
    local k, t, l = (it.id == "qt") and "qr_text" or "qr_label", (it.id == "qt") and "QR Link or Text" or "QR Title", (it.id == "qt") and 220 or 32
    ctx.input:text({ title = t, text = cfg[k] or "", max_bytes = l }, function(_, text)
      if text ~= nil then cfg[k] = text; cfgMod.save(ctx, cfg); ctx.dialog:toast("Saved"); ctx:invalidate() end
    end)
  elseif screen == "photo" then
    if it.id == "pc" then
      ctx.input:text({ title = "Photo Caption", text = cfg.photo_caption or "", max_bytes = 40 }, function(_, text)
        if text ~= nil then cfg.photo_caption = text; cfgMod.save(ctx, cfg); ctx:invalidate() end
      end)
    elseif it.id == "px" then cfg.photo_path = ""; cfgMod.save(ctx, cfg); ctx.dialog:toast("Cleared")
    elseif it.p then cfg.photo_path = it.p; cfgMod.save(ctx, cfg); ctx.dialog:toast("Photo selected") end
  elseif screen == "notes" then
    if it.id == "ns" then cfg.notes_source = (cfg.notes_source == "auto") and "custom" or "auto"; cfgMod.save(ctx, cfg)
    else
      ctx.input:text({ title = "Lockscreen Note", text = cfg.custom_note or "", max_bytes = 240 }, function(_, text)
        if text ~= nil then cfg.custom_note = text; cfgMod.save(ctx, cfg); ctx.dialog:toast("Note saved"); ctx:invalidate() end
      end)
    end
  elseif screen == "schedule" and it.sec then
    cfg.wake_interval_sec = it.sec; cfgMod.save(ctx, cfg)
    if ctx.lockscreen and ctx.lockscreen:is_default() then ctx.lockscreen:set_default(cfg.wake_interval_sec) end
    ctx.dialog:toast("Schedule saved"); st.screen = "home"; st.sel = 10
  end
  ctx:invalidate()
end

function M.draw(ctx, g, st)
  local cfg, screen = st.cfg, st.screen
  local sw, sh = g:size()
  g:clear("white")
  local items = subItems(ctx, st)
  if st.sel < 1 then st.sel = 1 elseif st.sel > #items and #items > 0 then st.sel = #items end

  local title = (screen == "row_edit") and ("Edit Row " .. st.editRow) or (TITLES[screen] or "Lockscreen Studio")
  local bw = g:measure("< Back", O_SMB) + 18
  local bx = sw - bw - 14
  g:round_rect(bx, 10, bw, 28, 7, O_S1)
  g:text(bx + 9, 16, "< Back", O_SMB)
  local rxEdge = bx - 8
  if #items > 0 then
    local cnt = st.sel .. "/" .. #items
    local cw = g:measure(cnt, O_SM)
    g:text(rxEdge - cw, 16, cnt, O_SM)
    rxEdge = rxEdge - cw - 10
  end
  g:text(16, 12, clip(g, title, O_LGB, rxEdge - 16), O_LGB)
  g:line(14, 48, sw - 14, 48, O_S2)

  if screen == "layout" then
    drawBigWireframe(g, cfg, 14, 56, sw - 28, 150, (st.sel <= 3) and st.sel or 0)
  elseif screen == "row_edit" then
    drawBigWireframe(g, cfg, 14, 56, sw - 28, 140, st.editRow)
  end

  local top, rh, vis = listGeom(screen, sh)
  local hasScroll = (#items > vis)
  local rowW, startI = sw - (hasScroll and 38 or 28), (st.sel > vis) and (st.sel - vis + 1) or 1
  for i = startI, math.min(#items, startI + vis - 1) do
    local it, ry, on = items[i], top + (i - startI) * rh, (i == st.sel)
    local bh, rPad = rh - 8, 12
    g:round_rect(14, ry, rowW, bh, 8, on and O_FG or O_S1)
    if it.v and #it.v > 0 then
      local pw = g:measure(it.v, O_SMB) + 14
      drawPill(g, 14 + rowW - pw - 10, ry + math.floor((bh - 22) / 2), it.v, it.hi == true)
      rPad = pw + 22
    end
    local tw = rowW - 14 - rPad
    g:text(24, ry + 6, clip(g, it.t, O_MDB, tw), O_MDB)
    if it.s and #it.s > 0 then g:text(24, ry + 29, clip(g, it.s, O_SM, tw), O_SM) end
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

function M.input(ctx, ev, st, startNetOp)
  local items = subItems(ctx, st)
  if ev.type == "key" and ev.key == "back" then
    if ev.phase == "up" or not ev.phase then goBack(ctx, st) end
    return true
  end
  if ev.type == "key" and (ev.phase == "down" or ev.phase == "hold" or not ev.phase) then
    if ev.key == "up" or ev.key == "left" then if #items > 0 then st.sel = ((st.sel - 2) % #items) + 1 end; ctx:invalidate(); return true
    elseif ev.key == "down" or ev.key == "right" then if #items > 0 then st.sel = (st.sel % #items) + 1 end; ctx:invalidate(); return true
    elseif ev.key == "ok" then activate(ctx, st, items[st.sel], startNetOp); return true end
  elseif ev.gesture == "tap" then
    local d = ctx.device:display()
    if ev.y <= 48 and ev.x >= d.width - 118 then goBack(ctx, st); return true end
    if st.screen == "layout" and ev.y >= 82 and ev.y <= 202 and ev.x >= 14 and ev.x <= d.width - 14 then
      st.editRow = math.max(1, math.min(3, math.floor((ev.y - 82) / 40) + 1)); st.screen = "row_edit"; st.sel = 1; ctx:invalidate(); return true
    end
    local top, rh, vis = listGeom(st.screen, d.height)
    local startI = (st.sel > vis) and (st.sel - vis + 1) or 1
    if ev.y >= top and ev.y < top + vis * rh then
      local idx = startI + math.floor((ev.y - top) / rh)
      if idx >= 1 and idx <= #items then st.sel = idx; activate(ctx, st, items[idx], startNetOp); return true end
    end
  end
  return false
end

return M

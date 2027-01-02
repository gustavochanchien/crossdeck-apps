-- Lockscreen Studio: On-device e-ink designer (lazy-loads heavy modules to stay <70KB RAM).
local cfgMod = require("lib/cfg")

local cfg, screen, sel, editRow = nil, "home", 1, 1
local cityResults, photoList, statusLine, busy = {}, {}, "", false
local SCHED = {
  { 86400, "Midnight Only", "Best battery" }, { 21600, "Every 6 Hours", "Balanced" },
  { 10800, "Every 3 Hours", "Frequent" }, { 3600, "Hourly", "Best charge graph" },
}
local TITLES = {
  home = "Lockscreen Studio", layout = "Layout & Slots", weather = "Weather Setup", city_pick = "Select City",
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

local function schedLbl(sec)
  for _, s in ipairs(SCHED) do if s[1] == sec then return s[2] end end
  return math.floor((sec or 3600) / 60) .. "m"
end

local function clip(g, txt, font, maxW, bold)
  txt = tostring(txt or "")
  if maxW <= 8 or g:measure(txt, { font = font, bold = bold }) <= maxW then return txt end
  local lo, hi = 0, #txt
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if g:measure(txt:sub(1, mid) .. "...", { font = font, bold = bold }) <= maxW then lo = mid else hi = mid - 1 end
  end
  return (lo <= 0) and "..." or (txt:sub(1, lo) .. "...")
end

local function rowSum(r)
  local S = cfgMod.WIDGET_SHORT
  return (r.mode == "split") and ((S[r.left] or r.left) .. " | " .. (S[r.right] or r.right)) or (S[r.left] or r.left)
end

local function netErr(pfx, err)
  if err == "no_saved_wifi" then return "No saved Wi-Fi (set in Settings)" end
  if err == "wifi_timeout" then return "Wi-Fi join timed out" end
  if err == "low_memory" then return "Low memory; retry" end
  if err == "permission_denied" then return "Network permission denied" end
  if err == "no_wifi" or err == "offline" or err == "no_network" then return "No Wi-Fi (connect in Settings)" end
  if err == "not_found" then return "City not found" end
  if err == "short" then return "Enter at least 2 letters" end
  return (err == "no_loc") and "Set location first" or (pfx .. ": " .. tostring(err))
end

local function runNet(ctx, msg, fn)
  if busy then return end
  busy, statusLine = true, msg
  ctx:invalidate()
  local function exec()
    photoList = {}
    if ctx.unload then
      ctx:unload("lib/widgets")
      ctx:unload("lib/w_reading")
      ctx:unload("lib/w_sys")
    end
    ctx:gc()
    local ok, err = pcall(fn)
    if ctx.unload then ctx:unload("lib/weather") end
    ctx:gc()
    busy, statusLine = false, ""
    if not ok then
      local es = tostring(err)
      ctx.dialog:toast(es:find("memory", 1, true) and "Low memory; retry" or ("Error: " .. es))
    end
    ctx:invalidate()
  end
  if ctx.after then ctx:after(40, exec) else exec() end
end

local function listGeom(sh)
  local top = (screen == "home") and 168 or ((screen == "layout") and 216 or ((screen == "row_edit") and 206 or 58))
  return top, 58, math.max(1, math.floor((sh - top - 38) / 58))
end

local function menuItems(ctx)
  local S = cfgMod.WIDGET_SHORT
  if screen == "home" then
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
  elseif screen == "layout" then
    local lbls = { "Row 1 (Top)", "Row 2 (Middle)", "Row 3 (Bottom)" }
    local it = {}
    for i = 1, 3 do it[i] = { id = "r" .. i, t = lbls[i], s = rowSum(cfg.rows[i]), v = (cfg.rows[i].mode == "split") and "SPLIT" or "1-COL" } end
    it[4] = { id = "p1", t = "Preset: Daily Dashboard", s = "Weather + Reading + Moon/Charge", v = "APPLY" }
    it[5] = { id = "p2", t = "Preset: Gallery & Utility", s = "Photo + Reading + QR/Wi-Fi", v = "APPLY" }
    it[6] = { id = "p3", t = "Preset: Reader Focus", s = "Reading + Notes + Moon/Weather", v = "APPLY" }
    return it
  elseif screen == "row_edit" then
    local r = cfg.rows[editRow]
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
    for i, c in ipairs(cityResults) do it[i] = { id = "c", t = c.city, s = string.format("%.2f, %.2f", c.lat, c.lon), v = "PICK", d = c } end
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
    for _, p in ipairs(photoList) do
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

local function drawPill(g, x, y, txt, filled, inv)
  local pw = g:measure(txt, { font = "small", bold = true }) + 14
  local fg, bg = inv and "white" or "black", inv and "black" or "white"
  g:round_rect(x, y, pw, 22, 6, filled and { fill = true, color = fg } or { thickness = 1, color = fg })
  g:text(x + 7, y + 3, txt, { font = "small", bold = true, color = filled and bg or fg })
  return pw
end

local function drawWireframe(g, x, y, w, h, activeRow, big)
  local dk = cfg.dark_mode
  local bg, fg = dk and "black" or "white", dk and "white" or "black"
  g:round_rect(x, y, w, h, 8, { fill = true, color = bg })
  g:round_rect(x, y, w, h, 8, { thickness = 2, color = fg })
  local hh = big and 20 or 14
  if big then
    g:text(x + 10, y + 4, "Date", { font = "small", bold = true, color = fg })
    local bt = dk and "DARK · 85%" or "LIGHT · 85%"
    g:text(x + w - 10 - g:measure(bt, { font = "small" }), y + 4, bt, { font = "small", color = fg })
  else
    g:line(x + 7, y + 7, x + 46, y + 7, { thickness = 2, color = fg })
    g:line(x + w - 22, y + 7, x + w - 7, y + 7, { thickness = 2, color = fg })
  end
  g:line(x + 6, y + hh, x + w - 6, y + hh, { thickness = 1, color = fg })

  local pad, gap = big and 8 or 5, big and 5 or 3
  local topY = y + hh + (big and 6 or 4)
  local rh = math.floor(((y + h - pad) - topY - gap * 2) / 3)
  local cw, S = w - pad * 2, cfgMod.WIDGET_SHORT

  local function slot(sx, sy, sw, sh, lbl, hi)
    if hi then
      g:round_rect(sx, sy, sw, sh, 5, { fill = true, color = "light_gray" })
      g:round_rect(sx, sy, sw, sh, 5, { thickness = 2, color = fg })
    else
      g:round_rect(sx, sy, sw, sh, 5, { thickness = 1, color = fg })
    end
    local tx = clip(g, lbl, "small", sw - 6, hi)
    local tw = g:measure(tx, { font = "small", bold = hi })
    g:text(sx + math.floor((sw - tw) / 2), sy + math.max(1, math.floor((sh - 16) / 2)), tx, { font = "small", bold = hi, color = hi and "black" or fg })
  end

  for i = 1, 3 do
    local r, ry, hi = cfg.rows[i], topY + (i - 1) * (rh + gap), (i == activeRow)
    local pre = big and ("R" .. i .. ": ") or ""
    if r.mode == "split" then
      local hw = math.floor((cw - gap) / 2)
      slot(x + pad, ry, hw, rh, pre .. (S[r.left] or r.left), hi)
      slot(x + pad + hw + gap, ry, cw - hw - gap, rh, S[r.right] or r.right, hi)
    else
      slot(x + pad, ry, cw, rh, pre .. (S[r.left] or r.left), hi)
    end
  end
end

local function goBack(ctx)
  statusLine = ""
  if screen == "row_edit" then screen = "layout"; sel = editRow
  elseif screen == "city_pick" then screen = "weather"; sel = 2
  elseif screen ~= "home" then screen = "home"; sel = 1
  else ctx:quit() end
  ctx:invalidate()
end

local function activate(ctx, it)
  if not it or busy then return end
  statusLine = ""
  if screen == "home" then
    if it.id == "preview" then screen = "preview"
    elseif it.id == "set_def" then
      cfgMod.save(ctx, cfg)
      ctx.dialog:toast((ctx.lockscreen and ctx.lockscreen:set_default(cfg.wake_interval_sec)) and "Lockscreen enabled!" or "Failed")
    elseif it.id == "dark" then
      cfg.dark_mode = not cfg.dark_mode; cfgMod.save(ctx, cfg)
      ctx.dialog:toast(cfg.dark_mode and "Dark Mode ON" or "Light Mode ON")
    elseif it.id == "photo" then
      photoList = (ctx.system and ctx.system.list_photos) and ctx.system:list_photos() or {}
      screen = "photo"; sel = 1
    else screen = it.id; sel = 1 end
  elseif screen == "layout" then
    if it.id == "r1" or it.id == "r2" or it.id == "r3" then
      editRow = tonumber(it.id:sub(2)); screen = "row_edit"; sel = 1
    elseif PRESETS[it.id] then
      cfg.rows = {}
      for i = 1, 3 do local r = PRESETS[it.id][i]; cfg.rows[i] = { mode = r[1], left = r[2], right = r[3] } end
      cfgMod.save(ctx, cfg); ctx.dialog:toast("Preset applied")
    end
  elseif screen == "row_edit" then
    local r = cfg.rows[editRow]
    if it.id == "mode" then
      r.mode = (r.mode == "split") and "single" or "split"
      if r.mode == "split" and r.right == "none" then r.right = "moon" end
    elseif it.id == "left" then r.left = cyc(cfgMod.WIDGET_IDS, r.left)
    elseif it.id == "right" then r.right = cyc(cfgMod.WIDGET_IDS, r.right) end
    cfgMod.save(ctx, cfg)
  elseif screen == "weather" then
    if it.id == "ip" then
      runNet(ctx, "Connecting Wi-Fi & locating...", function()
        local w = require("lib/weather")
        local loc, err = w.locateByIp(ctx)
        if loc then
          cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = loc.lat, loc.lon, loc.city, "ip"
          cfgMod.save(ctx, cfg)
          local c = w.fetchForecast(ctx, cfg)
          ctx.dialog:toast(c and ("Saved " .. loc.city) or ("Saved " .. loc.city .. " (sync pending)"))
        else ctx.dialog:toast(netErr("IP error", err)) end
      end)
      return
    elseif it.id == "city" then
      ctx.input:text({ title = "Enter City", text = cfg.weather_city or "", max_bytes = 64 }, function(_, text)
        if not text or #text < 2 then return end
        cityResults = {}
        runNet(ctx, "Connecting Wi-Fi & searching...", function()
          local list, err = require("lib/weather").searchCity(ctx, text)
          if list and #list > 0 then cityResults = list; screen = "city_pick"; sel = 1
          else ctx.dialog:toast(netErr("Lookup error", err)) end
        end)
      end)
      return
    elseif it.id == "days" then cfg.weather_days = cyc({ 3, 5, 7, 14 }, cfg.weather_days); cfgMod.save(ctx, cfg)
    elseif it.id == "ref" then cfg.weather_refresh = cyc({ "midnight", "every_6h", "manual" }, cfg.weather_refresh); cfgMod.save(ctx, cfg)
    elseif it.id == "batt" then cfg.weather_min_batt = cyc({ 20, 30, 40, 50 }, cfg.weather_min_batt); cfgMod.save(ctx, cfg)
    elseif it.id == "unit" then cfg.weather_unit = (cfg.weather_unit == "C") and "F" or "C"; cfgMod.save(ctx, cfg)
    elseif it.id == "now" then
      runNet(ctx, "Connecting Wi-Fi & syncing...", function()
        local c, err = require("lib/weather").fetchForecast(ctx, cfg)
        ctx.dialog:toast(c and ("Updated " .. #c.days .. "-day forecast") or netErr("Sync error", err))
      end)
      return
    end
  elseif screen == "city_pick" and it.d then
    local p = it.d
    runNet(ctx, "Fetching forecast for " .. p.city .. "...", function()
      cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = p.lat, p.lon, p.city, "city"
      cfgMod.save(ctx, cfg)
      local c = require("lib/weather").fetchForecast(ctx, cfg)
      ctx.dialog:toast(c and ("Saved " .. p.city) or ("Saved " .. p.city .. " (sync pending)"))
      screen = "weather"; sel = 1
    end)
    return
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
    ctx.dialog:toast("Schedule saved"); screen = "home"; sel = 10
  end
  ctx:invalidate()
end

function on_load(ctx) cfg = cfgMod.load(ctx); cfgMod.recordBattery(ctx) end

function on_draw(ctx, g)
  if not cfg then cfg = cfgMod.load(ctx) end
  if screen == "preview" then require("lib/widgets").render(ctx, g, cfg, true); return end
  local sw, sh = g:size()
  g:clear("white")

  local items = menuItems(ctx)
  if sel < 1 then sel = 1 elseif sel > #items and #items > 0 then sel = #items end

  local title = (screen == "row_edit") and ("Edit Row " .. editRow) or (TITLES[screen] or "Lockscreen Studio")
  local bt = (screen == "home") and "Exit" or "< Back"
  local bw = g:measure(bt, { font = "small", bold = true }) + 18
  local bx = sw - bw - 14
  g:round_rect(bx, 10, bw, 28, 7, { thickness = 1 })
  g:text(bx + 9, 16, bt, { font = "small", bold = true })
  local rxEdge = bx - 8
  if #items > 0 then
    local cnt = sel .. "/" .. #items
    local cw = g:measure(cnt, { font = "small" })
    g:text(rxEdge - cw, 16, cnt, { font = "small" })
    rxEdge = rxEdge - cw - 10
  end
  g:text(16, 12, clip(g, title, "large", rxEdge - 16, true), { font = "large", bold = true })
  g:line(14, 48, sw - 14, 48, { thickness = 2 })

  if screen == "home" then
    g:round_rect(14, 56, sw - 28, 102, 10, { thickness = 1 })
    drawWireframe(g, 22, 63, 140, 88, 0, false)
    local rx, rw = 172, sw - 196
    local def = ctx.lockscreen and ctx.lockscreen:is_default() or false
    local p1 = drawPill(g, rx, 66, def and "ACTIVE" or "INACTIVE", def, false)
    drawPill(g, rx + p1 + 8, 66, cfg.dark_mode and "DARK" or "LIGHT", cfg.dark_mode, false)
    g:text(rx, 95, clip(g, (#(cfg.weather_city or "") > 0) and cfg.weather_city or "Weather: Not set", "small", rw, true), { font = "small", bold = true })
    g:text(rx, 115, clip(g, schedLbl(cfg.wake_interval_sec) .. " · " .. cfg.weather_days .. "d · °" .. cfg.weather_unit, "small", rw, false), { font = "small" })
    g:text(rx, 135, clip(g, "Tap preview for full screen", "small", rw, false), { font = "small" })
  elseif screen == "layout" then
    drawWireframe(g, 14, 56, sw - 28, 150, (sel <= 3) and sel or 0, true)
  elseif screen == "row_edit" then
    drawWireframe(g, 14, 56, sw - 28, 140, editRow, true)
  end

  local top, rh, vis = listGeom(sh)
  local hasScroll = (#items > vis)
  local rowW, st = sw - (hasScroll and 38 or 28), (sel > vis) and (sel - vis + 1) or 1
  for i = st, math.min(#items, st + vis - 1) do
    local it, ry, on = items[i], top + (i - st) * rh, (i == sel)
    local bh, rPad = rh - 8, 12
    g:round_rect(14, ry, rowW, bh, 8, on and { fill = true, color = "light_gray" } or { thickness = 1 })
    if it.v and #it.v > 0 then
      local pw = g:measure(it.v, { font = "small", bold = true }) + 14
      drawPill(g, 14 + rowW - pw - 10, ry + math.floor((bh - 22) / 2), it.v, it.hi == true, false)
      rPad = pw + 22
    end
    local tw = rowW - 14 - rPad
    if it.s and #it.s > 0 then
      g:text(24, ry + 6, clip(g, it.t, "medium", tw, true), { font = "medium", bold = true, color = "black" })
      g:text(24, ry + 29, clip(g, it.s, "small", tw, false), { font = "small", color = "black" })
    else
      g:text(24, ry + math.floor((bh - 20) / 2), clip(g, it.t, "medium", tw, true), { font = "medium", bold = true, color = "black" })
    end
  end
  if hasScroll then
    local sx, shT = sw - 16, vis * rh - 8
    g:round_rect(sx, top, 5, shT, 2, { thickness = 1 })
    local th = math.max(18, math.floor((shT * vis) / #items))
    g:round_rect(sx, top + math.floor(((shT - th) * (st - 1)) / math.max(1, #items - vis)), 5, th, 2, { fill = true })
  end

  g:line(14, sh - 34, sw - 14, sh - 34, { thickness = 1 })
  if #statusLine > 0 then
    g:round_rect(14, sh - 29, sw - 28, 24, 5, { fill = true })
    g:text(22, sh - 25, clip(g, statusLine, "small", sw - 44, true), { font = "small", bold = true, color = "white" })
  else
    g:text(16, sh - 24, "Up/Down: Move · OK/Tap: Select · Back", { font = "small" })
  end
end

function on_input(ctx, ev)
  if not ev then return false end
  if screen == "preview" then
    if (ev.type == "key" and (ev.phase == "up" or ev.phase == "down" or not ev.phase)) or ev.gesture == "tap" then
      screen = "home"
      if ctx.unload then ctx:unload("lib/widgets"); ctx:unload("lib/w_reading"); ctx:unload("lib/w_sys"); ctx:unload("lib/weather") end
      ctx:gc(); ctx:invalidate()
    end
    return true
  end
  if busy then return true end
  local items = menuItems(ctx)
  if ev.type == "key" and ev.key == "back" then
    if ev.phase == "up" or not ev.phase then
      if screen == "home" then return false end
      goBack(ctx)
    end
    return true
  end
  if ev.type == "key" and (ev.phase == "down" or ev.phase == "hold" or not ev.phase) then
    if ev.key == "up" or ev.key == "left" then if #items > 0 then sel = ((sel - 2) % #items) + 1 end; ctx:invalidate(); return true
    elseif ev.key == "down" or ev.key == "right" then if #items > 0 then sel = (sel % #items) + 1 end; ctx:invalidate(); return true
    elseif ev.key == "ok" then activate(ctx, items[sel]); return true end
  elseif ev.gesture == "tap" then
    local d = ctx.device:display()
    if ev.y <= 48 and ev.x >= d.width - 118 then goBack(ctx); return true end
    if screen == "home" and ev.y >= 56 and ev.y <= 158 and ev.x >= 14 and ev.x <= 166 then
      screen = "preview"; ctx:invalidate(); return true
    end
    if screen == "layout" and ev.y >= 82 and ev.y <= 202 and ev.x >= 14 and ev.x <= d.width - 14 then
      editRow = math.max(1, math.min(3, math.floor((ev.y - 82) / 40) + 1)); screen = "row_edit"; sel = 1; ctx:invalidate(); return true
    end
    local top, rh, vis = listGeom(d.height)
    local st = (sel > vis) and (sel - vis + 1) or 1
    if ev.y >= top and ev.y < top + vis * rh then
      local idx = st + math.floor((ev.y - top) / rh)
      if idx >= 1 and idx <= #items then sel = idx; activate(ctx, items[idx]); return true end
    end
  end
  return false
end

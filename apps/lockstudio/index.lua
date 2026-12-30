-- Lockscreen Studio: On-device interactive builder (lazy-loads heavy modules to stay <70KB RAM).
local cfgMod = require("lib/cfg")

local cfg, screen, sel, editRow = nil, "home", 1, 1
local cityResults, photoList, statusLine = {}, {}, ""
local SCHED = {
  { 86400, "Midnight Only (Best Battery)" },
  { 21600, "Every 6 Hours" },
  { 10800, "Every 3 Hours" },
  { 3600, "Hourly (Best Charge Graph)" },
}

local function cyc(list, cur)
  for i = 1, #list do if list[i] == cur then return list[(i % #list) + 1] end end
  return list[1]
end

local function schedLbl(sec)
  for _, s in ipairs(SCHED) do if s[1] == sec then return s[2] end end
  return math.floor((sec or 3600) / 60) .. " min"
end

local function rowSum(r)
  local L = cfgMod.WIDGET_LABELS
  return (r.mode == "split") and ("[Split] " .. (L[r.left] or r.left) .. " + " .. (L[r.right] or r.right)) or (L[r.left] or r.left)
end

local function menuItems(ctx)
  if screen == "home" then
    local def = ctx.lockscreen and ctx.lockscreen:is_default() or false
    return {
      { id = "preview", t = "Preview Lockscreen", s = "Live full-screen render with real data" },
      { id = "set_def", t = def and "Active Lockscreen (Re-Apply)" or "Set as Active Lockscreen",
        s = def and "Enabled on sleep" or "Use Lockscreen Studio on sleep" },
      { id = "layout", t = "Layout & Widget Slots", s = "3 rows: single or 2-column split" },
      { id = "weather", t = "Weather Setup",
        s = (#(cfg.weather_city or "") > 0) and (cfg.weather_city .. " | " .. cfg.weather_days .. "d | >" .. cfg.weather_min_batt .. "%") or "IP locate or city lookup" },
      { id = "reading", t = "Reading Stats Setup", s = cfgMod.READING_STYLE_LABELS[cfg.reading_style] or cfg.reading_style },
      { id = "qr", t = "QR Code Setup", s = cfg.qr_label .. ": " .. (cfg.qr_text or ""):sub(1, 24) },
      { id = "photo", t = "Photo Card Setup", s = (#(cfg.photo_path or "") > 0) and cfg.photo_path or "Pick BMP/JPG/PNG from SD" },
      { id = "notes", t = "Notes Card Setup", s = (cfg.notes_source == "auto") and "Auto (Notes App / Custom)" or "Custom Note" },
      { id = "schedule", t = "Wake & Refresh Schedule", s = schedLbl(cfg.wake_interval_sec) },
    }
  elseif screen == "layout" then
    return {
      { id = "r1", t = "Row 1 (Top)", s = rowSum(cfg.rows[1]) },
      { id = "r2", t = "Row 2 (Middle)", s = rowSum(cfg.rows[2]) },
      { id = "r3", t = "Row 3 (Bottom)", s = rowSum(cfg.rows[3]) },
      { id = "p1", t = "Preset: Weather + Reading + Moon/Charge", s = "Balanced daily dashboard" },
      { id = "p2", t = "Preset: Photo + Reading + QR/Wi-Fi", s = "Gallery & utility board" },
      { id = "p3", t = "Preset: Reading + Notes + Moon/Weather", s = "Book-lover layout" },
    }
  elseif screen == "row_edit" then
    local r = cfg.rows[editRow]
    local it = {
      { id = "mode", t = "Row Mode", s = (r.mode == "split") and "Split (2 Columns)" or "Single (Full Width)" },
      { id = "left", t = (r.mode == "split") and "Left Widget" or "Widget", s = cfgMod.WIDGET_LABELS[r.left] or r.left },
    }
    if r.mode == "split" then it[3] = { id = "right", t = "Right Widget", s = cfgMod.WIDGET_LABELS[r.right] or r.right } end
    return it
  elseif screen == "weather" then
    local rf = (cfg.weather_refresh == "midnight") and "At Midnight" or ((cfg.weather_refresh == "every_6h") and "Every 6 Hours" or "Manual Only")
    return {
      { id = "ip", t = "One-Time IP Locate", s = (#(cfg.weather_city or "") > 0) and ("Current: " .. cfg.weather_city) or "Auto-detect once via IP" },
      { id = "city", t = "City Lookup & Save", s = "Type city name & pick match" },
      { id = "days", t = "Forecast Days", s = cfg.weather_days .. " days cached offline" },
      { id = "ref", t = "Auto-Refresh Rule", s = rf },
      { id = "batt", t = "Min Battery to Pull", s = "Only pull when battery > " .. cfg.weather_min_batt .. "%" },
      { id = "unit", t = "Unit", s = (cfg.weather_unit == "C") and "Celsius (°C)" or "Fahrenheit (°F)" },
      { id = "now", t = "Refresh Forecast Now", s = "Connect Wi-Fi & pull forecast" },
    }
  elseif screen == "city_pick" then
    local it = {}
    for i, c in ipairs(cityResults) do it[i] = { id = "c", t = c.city, s = string.format("%.2f, %.2f", c.lat, c.lon), d = c } end
    return it
  elseif screen == "reading" then
    return {
      { id = "style", t = "Card Style", s = cfgMod.READING_STYLE_LABELS[cfg.reading_style] or cfg.reading_style },
      { id = "period", t = "Time Focus", s = cfgMod.READING_PERIOD_LABELS[cfg.reading_period] or cfg.reading_period },
    }
  elseif screen == "qr" then
    return {
      { id = "qt", t = "Edit QR Link / Text", s = (cfg.qr_text or ""):sub(1, 44) },
      { id = "ql", t = "Edit QR Title", s = cfg.qr_label or "Scan Me" },
    }
  elseif screen == "photo" then
    local it = {
      { id = "pc", t = "Edit Caption", s = (#(cfg.photo_caption or "") > 0) and cfg.photo_caption or "(None)" },
      { id = "px", t = "Clear Photo", s = "Leave card empty" },
    }
    for i, p in ipairs(photoList) do
      it[#it + 1] = { id = "p", t = p:match("([^/]+)$") or p, s = (p == cfg.photo_path) and ("[Selected] " .. p) or p, p = p }
    end
    return it
  elseif screen == "notes" then
    local ext = (ctx.system and ctx.system.read_notes) and ctx.system:read_notes() or { installed = false }
    return {
      { id = "ns", t = "Notes Source", s = (cfg.notes_source == "auto") and (ext.installed and "Auto (Synced w/ Notes App)" or "Auto (Custom fallback)") or "Custom Only" },
      { id = "ne", t = "Edit Custom Note", s = (cfg.custom_note or ""):sub(1, 42) },
    }
  elseif screen == "schedule" then
    local it = {}
    for i, s in ipairs(SCHED) do it[i] = { id = "sc", t = s[2], s = (cfg.wake_interval_sec == s[1]) and "Selected" or "", sec = s[1] } end
    return it
  end
  return {}
end

local TITLES = {
  home = "Lockscreen Studio", layout = "Layout & Slots", weather = "Weather Setup",
  city_pick = "Select City", reading = "Reading Stats", qr = "QR Code",
  photo = "Photo Card", notes = "Notes Card", schedule = "Wake Schedule",
}

local function goBack(ctx)
  statusLine = ""
  if screen == "row_edit" then screen = "layout"; sel = editRow
  elseif screen == "city_pick" then screen = "weather"; sel = 2
  elseif screen ~= "home" then screen = "home"; sel = 1
  else ctx:quit() end
  ctx:invalidate()
end

local function activate(ctx, it)
  if not it then return end
  statusLine = ""
  if screen == "home" then
    if it.id == "preview" then screen = "preview"
    elseif it.id == "set_def" then
      cfgMod.save(ctx, cfg)
      ctx.dialog:toast((ctx.lockscreen and ctx.lockscreen:set_default(cfg.wake_interval_sec)) and "Lockscreen enabled!" or "Failed")
    elseif it.id == "photo" then
      photoList = (ctx.system and ctx.system.list_photos) and ctx.system:list_photos() or {}
      screen = "photo"; sel = 1
    else screen = it.id; sel = 1 end
  elseif screen == "layout" then
    if it.id == "r1" or it.id == "r2" or it.id == "r3" then
      editRow = tonumber(it.id:sub(2)); screen = "row_edit"; sel = 1
    else
      local presets = {
        p1 = { { mode = "single", left = "weather", right = "none" }, { mode = "single", left = "reading", right = "none" }, { mode = "split", left = "moon", right = "charge" } },
        p2 = { { mode = "single", left = "photo", right = "none" }, { mode = "single", left = "reading", right = "none" }, { mode = "split", left = "qr", right = "wifi" } },
        p3 = { { mode = "single", left = "reading", right = "none" }, { mode = "single", left = "notes", right = "none" }, { mode = "split", left = "moon", right = "weather" } },
      }
      cfg.rows = presets[it.id] or cfg.rows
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
      local w = require("lib/weather")
      local loc, err = w.locateByIp(ctx)
      if loc then
        cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = loc.lat, loc.lon, loc.city, "ip"
        cfgMod.save(ctx, cfg); w.fetchForecast(ctx, cfg); ctx.dialog:toast("Saved " .. loc.city)
      else ctx.dialog:toast("IP failed: " .. tostring(err)) end
    elseif it.id == "city" then
      ctx.input:text({ title = "Enter City", text = cfg.weather_city or "", max_bytes = 64 }, function(_, text)
        if not text or #text < 2 then return end
        local w = require("lib/weather")
        local list, err = w.searchCity(ctx, text)
        if list and #list > 0 then cityResults = list; screen = "city_pick"; sel = 1
        else ctx.dialog:toast("Lookup failed: " .. tostring(err)) end
        ctx:invalidate()
      end)
    elseif it.id == "days" then cfg.weather_days = cyc({ 3, 5, 7, 14 }, cfg.weather_days); cfgMod.save(ctx, cfg)
    elseif it.id == "ref" then cfg.weather_refresh = cyc({ "midnight", "every_6h", "manual" }, cfg.weather_refresh); cfgMod.save(ctx, cfg)
    elseif it.id == "batt" then cfg.weather_min_batt = cyc({ 20, 30, 40, 50 }, cfg.weather_min_batt); cfgMod.save(ctx, cfg)
    elseif it.id == "unit" then cfg.weather_unit = (cfg.weather_unit == "C") and "F" or "C"; cfgMod.save(ctx, cfg)
    elseif it.id == "now" then
      local w = require("lib/weather")
      local c, err = w.fetchForecast(ctx, cfg)
      ctx.dialog:toast(c and ("Updated " .. #c.days .. "-day forecast") or ("Failed: " .. tostring(err)))
    end
  elseif screen == "city_pick" and it.d then
    cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = it.d.lat, it.d.lon, it.d.city, "city"
    cfgMod.save(ctx, cfg)
    require("lib/weather").fetchForecast(ctx, cfg)
    ctx.dialog:toast("Saved " .. it.d.city); screen = "weather"; sel = 1
  elseif screen == "reading" then
    if it.id == "style" then cfg.reading_style = cyc(cfgMod.READING_STYLES, cfg.reading_style)
    else cfg.reading_period = cyc(cfgMod.READING_PERIODS, cfg.reading_period) end
    cfgMod.save(ctx, cfg)
  elseif screen == "qr" then
    local key, ttl, lim = (it.id == "qt") and "qr_text" or "qr_label", (it.id == "qt") and "QR Link or Text" or "QR Title", (it.id == "qt") and 220 or 32
    ctx.input:text({ title = ttl, text = cfg[key] or "", max_bytes = lim }, function(_, text)
      if text ~= nil then cfg[key] = text; cfgMod.save(ctx, cfg); ctx.dialog:toast("Saved"); ctx:invalidate() end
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
    ctx.dialog:toast("Schedule saved"); screen = "home"; sel = 9
  end
  ctx:invalidate()
end

function on_load(ctx)
  cfg = cfgMod.load(ctx)
  cfgMod.recordBattery(ctx)
end

function on_draw(ctx, g)
  if not cfg then cfg = cfgMod.load(ctx) end
  if screen == "preview" then
    require("lib/widgets").render(ctx, g, cfg, true)
    return
  end
  local sw, sh = g:size()
  g:clear("white")
  g:text(16, 14, (screen == "row_edit") and ("Edit Row " .. editRow) or (TITLES[screen] or "Lockscreen Studio"), { font = "large", bold = true })
  local bt = (screen == "home") and "Exit" or "< Back"
  local bw = g:measure(bt, { font = "small", bold = true })
  g:round_rect(sw - bw - 30, 12, bw + 16, 28, 6, { thickness = 1 })
  g:text(sw - bw - 22, 18, bt, { font = "small", bold = true })
  g:line(14, 48, sw - 14, 48, { thickness = 2 })

  local items = menuItems(ctx)
  if sel < 1 then sel = 1 elseif sel > #items and #items > 0 then sel = #items end
  local top, rh = 58, 66
  local vis = math.max(1, math.floor((sh - top - 44) / rh))
  local st = (sel > vis) and (sel - vis + 1) or 1
  for i = st, math.min(#items, st + vis - 1) do
    local it, ry, on = items[i], top + (i - st) * rh, (i == sel)
    g:round_rect(14, ry, sw - 28, rh - 8, 8, on and { fill = true } or { thickness = 1 })
    local col = on and "white" or "black"
    g:text(26, ry + 8, it.t, { font = "medium", bold = true, color = col })
    if it.s and #it.s > 0 then g:text(26, ry + 34, it.s, { font = "small", color = col }) end
  end
  g:line(14, sh - 34, sw - 14, sh - 34, { thickness = 1 })
  g:text(16, sh - 24, (#statusLine > 0) and statusLine or "Up/Down: Move | OK/Tap: Select | Back", { font = "small" })
end

function on_input(ctx, ev)
  if not ev then return false end
  if screen == "preview" then
    if (ev.type == "key" and ev.phase == "up") or ev.gesture == "tap" then
      screen = "home"
      if ctx.unload then ctx:unload("lib/widgets"); ctx:unload("lib/w_reading"); ctx:unload("lib/w_sys"); ctx:unload("lib/weather") end
      ctx:gc(); ctx:invalidate()
    end
    return true
  end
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
    if ev.y <= 50 and ev.x >= d.width - 120 then goBack(ctx); return true end
    local vis = math.max(1, math.floor((d.height - 102) / 66))
    local st = (sel > vis) and (sel - vis + 1) or 1
    if ev.y >= 58 and ev.y < 58 + vis * 66 then
      local idx = st + math.floor((ev.y - 58) / 66)
      if idx >= 1 and idx <= #items then sel = idx; activate(ctx, items[idx]); return true end
    end
  end
  return false
end

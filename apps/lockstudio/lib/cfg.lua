-- Shared config & charge history store for Lockscreen Studio.
local M = {}

local CFG_FILE = "studio_cfg.json"
local CHG_FILE = "charge_log.json"

M.WIDGET_IDS = { "weather", "reading", "charge", "wifi", "qr", "moon", "photo", "notes", "none" }
M.WIDGET_LABELS = {
  weather = "Weather", reading = "Reading Stats", charge = "Charge Graph",
  wifi = "Wi-Fi Networks", qr = "QR Code", moon = "HD Moon Cycle",
  photo = "Photo Card", notes = "Notes Card", none = "Empty",
}
M.WIDGET_SHORT = {
  weather = "Weather", reading = "Reading", charge = "Charge",
  wifi = "Wi-Fi", qr = "QR Code", moon = "Moon",
  photo = "Photo", notes = "Notes", none = "Empty",
}
M.READING_STYLES = { "creative", "book_bar", "multi_books", "time_grid" }
M.READING_STYLE_LABELS = {
  creative = "All-in-One (Bar+Time+WPM)", book_bar = "Book Status Bar",
  multi_books = "Multi-Book % List", time_grid = "Time Breakdown",
}
M.READING_PERIODS = { "all4", "today", "week", "month", "year" }
M.READING_PERIOD_LABELS = {
  all4 = "Today/Week/Month/Year", today = "Today Focus",
  week = "This Week", month = "This Month", year = "This Year",
}

function M.defaults()
  return {
    rows = {
      { mode = "single", left = "weather", right = "none" },
      { mode = "single", left = "reading", right = "none" },
      { mode = "split", left = "moon", right = "charge" },
    },
    dark_mode = false,
    weather_lat = nil, weather_lon = nil, weather_city = "", weather_loc_mode = "none",
    weather_unit = "F", weather_days = 7, weather_refresh = "midnight", weather_min_batt = 30,
    reading_style = "creative", reading_period = "all4",
    qr_text = "https://github.com/gustavochanchien/crossdeck-apps", qr_label = "Scan Me",
    photo_path = "", photo_caption = "",
    notes_source = "auto", custom_note = "Open Lockscreen Studio -> Notes Setup to edit.",
    wake_interval_sec = 3600,
  }
end

function M.load(ctx)
  local c = M.defaults()
  local raw = ctx.storage:read(CFG_FILE)
  if raw and #raw > 0 then
    local ok, s = pcall(ctx.json.decode, raw)
    if ok and type(s) == "table" then
      for k, v in pairs(s) do
        if k == "rows" and type(v) == "table" and #v >= 3 then
          c.rows = {}
          for i = 1, 3 do
            local r = v[i] or {}
            c.rows[i] = { mode = (r.mode == "split") and "split" or "single",
              left = tostring(r.left or "none"), right = tostring(r.right or "none") }
          end
        else
          c[k] = v
        end
      end
    end
  end
  c.dark_mode = (c.dark_mode == true)
  return c
end

function M.save(ctx, c)
  local ok, raw = pcall(ctx.json.encode, c)
  if ok and type(raw) == "string" then
    ctx.storage:write(CFG_FILE, raw)
    return true
  end
  return false
end

function M.hasWidget(c, id)
  for i = 1, 3 do
    local r = c.rows[i]
    if r and (r.left == id or (r.mode == "split" and r.right == id)) then return true end
  end
  return false
end

function M.loadChargeLog(ctx)
  local raw = ctx.storage:read(CHG_FILE)
  if not raw or #raw == 0 then return {} end
  local ok, l = pcall(ctx.json.decode, raw)
  return (ok and type(l) == "table") and l or {}
end

function M.recordBattery(ctx)
  local b = ctx.device:battery()
  if not b then return {} end
  local now = ctx.clock:now()
  local ts = (now and now.valid) and (now.epoch_sec or 0) or 0
  local pct = math.max(0, math.min(100, math.floor(tonumber(b.percent) or 0)))
  local chg = b.charging and 1 or 0
  local mv = math.floor(tonumber(b.voltage_mv) or 0)
  local log = M.loadChargeLog(ctx)
  local last = log[#log]
  local add = not last
    or (ts > 0 and (tonumber(last.t) or 0) > 0 and (ts - tonumber(last.t) >= 900 or math.abs(pct - (tonumber(last.p) or 0)) >= 2 or chg ~= (tonumber(last.c) or 0)))
    or (math.abs(pct - (tonumber(last.p) or 0)) >= 1 or chg ~= (tonumber(last.c) or 0))
  if add then
    log[#log + 1] = { t = ts, p = pct, c = chg, v = mv }
    while #log > 36 do table.remove(log, 1) end
    local ok, raw = pcall(ctx.json.encode, log)
    if ok and type(raw) == "string" then ctx.storage:write(CHG_FILE, raw) end
  end
  return log
end

return M

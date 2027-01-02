-- Lockscreen Studio: Reading Stats widget (Book Bar, Multi-Book %, Time Grid, All-in-One).
local M = {}

local function fmtDur(sec)
  sec = math.floor(tonumber(sec) or 0)
  if sec <= 0 then return "0m" end
  local m = math.floor(sec / 60)
  if m < 1 then return sec .. "s" end
  if m < 60 then return m .. "m" end
  local h, rm = math.floor(m / 60), m % 60
  return (rm == 0) and (h .. "h") or string.format("%dh %dm", h, rm)
end

local function pbar(g, x, y, w, h, pct, fg)
  pct = math.max(0, math.min(100, math.floor(tonumber(pct) or 0)))
  local r = math.floor(h / 2)
  g:round_rect(x, y, w, h, r, { thickness = 1, color = fg })
  local fw = math.floor(((w - 4) * pct) / 100)
  if fw >= 3 then g:round_rect(x + 2, y + 2, fw, math.max(2, h - 4), math.max(1, r - 1), { fill = true, color = fg }) end
end

function M.draw(ctx, g, x, y, w, h, cfg, _, ui)
  local fg = ui.fg or "black"
  local sm = (w < 260)
  local s = ctx.reader and ctx.reader:summary() or nil
  local books = ctx.reader and ctx.reader:books() or {}
  local cur = ctx.reader and ctx.reader:current() or nil
  local badge = (s and (s.streak_days or 0) > 0) and (s.streak_days .. "d streak") or ((s and (s.avg_wpm or 0) > 0) and (s.avg_wpm .. " WPM") or "")
  ui.card(g, x, y, w, h, "READING STATS", badge)
  local ix, iy, iw, ih = x + 12, y + 34, w - 24, h - 42
  if not s then g:text(ix, iy + 8, "No reading stats yet", { font = "medium", color = fg }); return end
  local st, per = cfg.reading_style or "creative", cfg.reading_period or "all4"

  if st == "book_bar" then
    if not cur or not cur.title or #cur.title == 0 then g:text(ix, iy + 10, "Open a book to track progress", { font = "small", color = fg }); return end
    g:text(ix, iy + 2, ui.clip(g, cur.title, "medium", iw, true), { font = "medium", bold = true, color = fg })
    if cur.author and #cur.author > 0 and ih >= 95 then g:text(ix, iy + 26, ui.clip(g, cur.author, "small", iw, false), { font = "small", color = fg }) end
    local by, pct = iy + ((ih >= 95) and 48 or 30), tonumber(cur.percent) or 0
    pbar(g, ix, by, iw - 46, 14, pct, fg)
    g:text(ix + iw - 40, by - 2, pct .. "%", { font = "small", bold = true, color = fg })
    local wpm = tonumber(cur.avg_wpm) or tonumber(s.avg_wpm) or 0
    local lf = ((tonumber(cur.seconds_left) or 0) > 0) and ("~" .. fmtDur(cur.seconds_left) .. " left") or ("Read " .. fmtDur(cur.read_sec))
    g:text(ix, by + 22, ui.clip(g, (wpm > 0) and (wpm .. " WPM | " .. lf) or lf, "small", iw, false), { font = "small", color = fg })
    if ih >= 122 then
      g:text(ix, by + 42, ui.clip(g, string.format("Today %s | Wk %s | Mo %s", fmtDur(s.today_sec), fmtDur(s.week_sec), fmtDur(s.month_sec)), "small", iw, false), { font = "small", color = fg })
    end
    return
  end

  if st == "multi_books" then
    if #books == 0 then g:text(ix, iy + 10, "No recent books", { font = "small", color = fg }); return end
    local rows = math.max(1, math.min(4, math.floor(ih / 34)))
    local rh = math.floor(ih / rows)
    for i = 1, math.min(rows, #books) do
      local b, ry = books[i], iy + (i - 1) * rh
      local ps = (tonumber(b.percent) or 0) .. "%"
      local pw = g:measure(ps, { font = "small", bold = true })
      g:text(ix, ry, ui.clip(g, b.title, "small", iw - pw - 8, true), { font = "small", bold = true, color = fg })
      g:text(ix + iw - pw, ry, ps, { font = "small", bold = true, color = fg })
      pbar(g, ix, ry + 18, iw, 9, b.percent, fg)
    end
    return
  end

  if st == "time_grid" then
    if per ~= "all4" then
      local map = { today = { "TODAY", s.today_sec }, week = { "THIS WEEK", s.week_sec }, month = { "THIS MONTH", s.month_sec }, year = { "THIS YEAR", s.year_sec } }
      local item = map[per] or map.today
      g:text(ix, iy + 2, item[1], { font = "small", bold = true, color = fg })
      g:text(ix, iy + 22, fmtDur(item[2]), { font = "large", bold = true, color = fg })
      g:text(ix, iy + 54, ui.clip(g, string.format("WPM: %s | Total: %s", (s.avg_wpm or 0) > 0 and s.avg_wpm or "-", fmtDur(s.total_sec)), "small", iw, false), { font = "small", color = fg })
      return
    end
    local cells = { { "Today", fmtDur(s.today_sec) }, { "Week", fmtDur(s.week_sec) }, { "Month", fmtDur(s.month_sec) }, { "Year", fmtDur(s.year_sec) } }
    local cols = sm and 2 or 4
    local cw = math.floor((iw - (cols - 1) * 6) / cols)
    local ch = sm and math.max(36, math.floor((ih - 24) / 2)) or 52
    for i = 1, 4 do
      local bx = ix + ((i - 1) % cols) * (cw + 6)
      local by = iy + math.floor((i - 1) / cols) * (ch + 6)
      g:round_rect(bx, by, cw, ch, 6, { thickness = 1, color = fg })
      g:text(bx + 6, by + 4, cells[i][1], { font = "small", color = fg })
      g:text(bx + 6, by + 22, cells[i][2], { font = "medium", bold = true, color = fg })
    end
    if not sm and ih >= 82 then
      g:text(ix, iy + 64, ui.clip(g, string.format("%s WPM | %d pg | %d days | Total %s", (s.avg_wpm or 0) > 0 and s.avg_wpm or "-", s.pages or 0, s.active_days or 0, fmtDur(s.total_sec)), "small", iw, false), { font = "small", color = fg })
    end
    return
  end

  local cy = iy
  if cur and cur.title and #cur.title > 0 then
    local ps = (tonumber(cur.percent) or 0) .. "%"
    local pw = g:measure(ps, { font = "small", bold = true })
    g:text(ix, cy, ui.clip(g, cur.title, "medium", iw - pw - 8, true), { font = "medium", bold = true, color = fg })
    g:text(ix + iw - pw, cy + 2, ps, { font = "small", bold = true, color = fg })
    pbar(g, ix, cy + 24, iw, 11, cur.percent, fg)
    cy = cy + 42
  end
  if sm then
    g:text(ix, cy, string.format("Day %s | Wk %s", fmtDur(s.today_sec), fmtDur(s.week_sec)), { font = "small", color = fg })
    g:text(ix, cy + 19, string.format("Mo %s | Yr %s", fmtDur(s.month_sec), fmtDur(s.year_sec)), { font = "small", color = fg })
  else
    local pills = (per == "all4")
      and { { "Today", fmtDur(s.today_sec) }, { "Week", fmtDur(s.week_sec) }, { "Month", fmtDur(s.month_sec) }, { "Year", fmtDur(s.year_sec) } }
      or { { per:upper(), fmtDur(s[per .. "_sec"] or s.today_sec) }, { "WPM", (s.avg_wpm or 0) > 0 and tostring(s.avg_wpm) or "-" }, { "Pages", tostring(s.pages or 0) } }
    local n = #pills
    local pw = math.floor((iw - (n - 1) * 6) / n)
    local ph = math.min(48, math.max(38, y + h - cy - 26))
    for i = 1, n do
      local bx = ix + (i - 1) * (pw + 6)
      g:round_rect(bx, cy, pw, ph, 6, { thickness = 1, color = fg })
      g:text(bx + 6, cy + 4, pills[i][1], { font = "small", color = fg })
      g:text(bx + 6, cy + 20, pills[i][2], { font = "medium", bold = true, color = fg })
    end
    if cy + ph + 20 <= y + h then
      g:text(ix, cy + ph + 6, ui.clip(g, string.format("%s WPM | %d pg/h | %d books", (s.avg_wpm or 0) > 0 and s.avg_wpm or "--", s.pages_per_hour or 0, s.books or 0), "small", iw, false), { font = "small", color = fg })
    end
  end
end

return M

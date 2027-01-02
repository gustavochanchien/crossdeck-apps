-- Checklists lockscreen: ultra-legible e-ink task card (zero stale clock).
local FILE = "tasks.json"
local WDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function loadList(ctx)
  local raw = ctx.storage:read(FILE)
  local data = nil
  if raw and #raw > 0 then
    local ok, d = pcall(ctx.json.decode, raw)
    if ok and type(d) == "table" and type(d.lists) == "table" and #d.lists > 0 then data = d end
  end
  if not data then return "Today", {} end
  local lst = data.lists[data.active or 1] or data.lists[1]
  local items = type(lst.items) == "table" and lst.items or {}
  local now = ctx.clock and ctx.clock:now()
  local dk = (now and now.valid) and string.format("%04d-%02d-%02d", now.year or 2026, now.month or 1, now.day or 1) or nil
  local wk = (now and now.valid) and ("w" .. tostring(math.floor((tonumber(now.epoch_sec) or 0) / 604800))) or nil
  local out = {}
  for _, it in ipairs(items) do
    local d = it.d == true
    if d and dk and it.r == "daily" and it.done_d ~= dk then d = false end
    if d and wk and it.r == "weekly" and it.done_d ~= wk then d = false end
    out[#out + 1] = { t = tostring(it.t or ""), d = d, p = it.p or 0, r = it.r or "none" }
  end
  return tostring(lst.name or "Today"), out
end

local function drawPill(g, x, y, txt, filled)
  local pw = g:measure(txt, { font = "small", bold = true }) + 14
  g:round_rect(x, y, pw, 24, 6, filled and { fill = true } or { thickness = 1 })
  g:text(x + 7, y + 2, txt, { font = "small", bold = true, color = filled and 0 or 1 })
  return pw
end

function on_load(ctx)
  if ctx.lock and ctx.lock.set_interval then ctx.lock:set_interval(3600) end
end

function on_draw(ctx, g)
  local W, H = g:size()
  g:clear(0)

  local now = ctx.clock and ctx.clock:now()
  local bat = ctx.device and ctx.device:battery() or { percent = 0 }
  local dateStr = (now and now.valid)
    and string.format("%s, %s %d", WDAYS[(now.weekday or 0) + 1] or "", MONS[now.month or 1] or "", now.day or 1)
    or "Checklists"

  local listName, items = loadList(ctx)
  local done, openHigh, openNorm = 0, {}, {}
  for _, it in ipairs(items) do
    if it.d then done = done + 1
    elseif it.p == 1 then openHigh[#openHigh + 1] = it
    else openNorm[#openNorm + 1] = it end
  end
  local total = #items
  local show = {}
  for _, it in ipairs(openHigh) do show[#show + 1] = it end
  for _, it in ipairs(openNorm) do show[#show + 1] = it end

  -- Header: Date + Progress pill + Battery (no stale clock)
  local batTxt = string.format("%d%%", bat.percent or 0)
  local bw = g:measure(batTxt, { font = "small", bold = true })
  g:text(W - 22, 22, batTxt, { font = "small", bold = true, align = "right" })
  local progTxt = done .. "/" .. total
  local pw = g:measure(progTxt, { font = "small", bold = true }) + 14
  drawPill(g, W - 22 - bw - 10 - pw, 20, progTxt, total > 0 and done == total)
  g:text(22, 18, dateStr, { font = "large", bold = true, max_w = W - 56 - bw - pw })
  g:text(22, 52, "CHECKLIST · " .. listName:upper(), { font = "small", bold = true, max_w = W - 44 })
  g:line(22, 78, W - 22, 78, { thickness = 2 })

  -- Progress bar
  g:round_rect(22, 90, W - 44, 10, 5, { thickness = 1 })
  if total > 0 and done > 0 then
    g:round_rect(22, 90, math.max(10, math.floor((W - 44) * done / total)), 10, 5, { fill = true })
  end

  -- Open tasks card list
  local top, rh = 116, 58
  local maxVis = math.max(1, math.floor((H - top - 52) / rh))
  if #show == 0 then
    g:round_rect(24, 180, W - 48, 150, 12, { thickness = 2 })
    local msg = (total > 0) and "All Clear!" or "No Tasks Yet"
    local sub = (total > 0) and string.format("Completed all %d tasks in %s", total, listName) or "Open Checklists to add your tasks"
    g:text(W // 2, 222, msg, { font = "large", bold = true, align = "center" })
    g:text(W // 2, 266, sub, { font = "small", align = "center", max_w = W - 80 })
  else
    for i = 1, math.min(#show, maxVis) do
      local it, ry = show[i], top + (i - 1) * rh
      g:round_rect(22, ry, W - 44, rh - 8, 8, { thickness = (it.p == 1) and 2 or 1 })
      g:round_rect(34, ry + 14, 22, 22, 4, { thickness = 2 })
      local rx = W - 32
      if it.r == "daily" or it.r == "weekly" then
        local rl = (it.r == "daily") and "Daily" or "Weekly"
        local rw = g:measure(rl, { font = "small", bold = true }) + 14
        rx = rx - rw
        drawPill(g, rx, ry + 13, rl, false)
        rx = rx - 6
      end
      if it.p == 1 then
        local rw = g:measure("!", { font = "small", bold = true }) + 14
        rx = rx - rw
        drawPill(g, rx, ry + 13, "!", true)
        rx = rx - 6
      end
      g:text(68, ry + 13, it.t, { font = "medium", bold = (it.p == 1), max_w = math.max(60, rx - 72) })
    end
    if #show > maxVis then
      g:text(W // 2, top + maxVis * rh + 2, string.format("+ %d more open", #show - maxVis), { font = "small", align = "center" })
    end
  end

  -- Footer
  g:line(22, H - 38, W - 22, H - 38, { thickness = 1 })
  g:text(22, H - 28, string.format("Open: %d  ·  Done: %d", #show, done), { font = "small" })
  g:text(W - 22, H - 28, listName, { font = "small", align = "right", bold = true })

  if ctx.lock and ctx.lock.done then ctx.lock:done() end
end

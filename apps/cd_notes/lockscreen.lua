-- Quick Notes lockscreen: crisp e-ink note card showing pinned or latest note.
local FILE = "notes.json"
local WDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function loadFeatured(ctx)
  local raw = ctx.storage:read(FILE)
  if not raw or #raw == 0 then return nil, 0 end
  local ok, d = pcall(ctx.json.decode, raw)
  if not ok or type(d) ~= "table" or type(d.notes) ~= "table" or #d.notes == 0 then return nil, 0 end
  for _, n in ipairs(d.notes) do
    if n.pin then return n, #d.notes end
  end
  return d.notes[1], #d.notes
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
    or "Quick Notes"

  local note, count = loadFeatured(ctx)

  -- Header: Date + Badge + Battery (zero stale clock)
  local batTxt = string.format("%d%%", bat.percent or 0)
  local bw = g:measure(batTxt, { font = "small", bold = true })
  g:text(W - 22, 22, batTxt, { font = "small", bold = true, align = "right" })
  local badge = (note and note.pin) and "PINNED" or "NOTE"
  local pw = g:measure(badge, { font = "small", bold = true }) + 14
  g:round_rect(W - 22 - bw - 10 - pw, 20, pw, 24, 6, (note and note.pin) and { fill = true } or { thickness = 1 })
  g:text(W - 22 - bw - 10 - pw + 7, 22, badge, { font = "small", bold = true, color = (note and note.pin) and 0 or 1 })
  g:text(22, 18, dateStr, { font = "large", bold = true, max_w = W - 56 - bw - pw })
  g:line(22, 58, W - 22, 58, { thickness = 2 })

  -- Main framed note card
  local cx, cy, cw, ch = 22, 74, W - 44, H - 122
  g:round_rect(cx, cy, cw, ch, 12, { thickness = 2 })

  if not note then
    g:text(W // 2, cy + ch // 2 - 28, "No Notes Yet", { font = "large", bold = true, align = "center" })
    g:text(W // 2, cy + ch // 2 + 12, "Open Quick Notes to jot something down.", { font = "small", align = "center", max_w = cw - 32 })
  else
    local title = tostring(note.t or "Note")
    local th = g:text_box(cx + 20, cy + 20, cw - 40, 72, title, { font = "large", bold = true, line_height = 34 })
    local divY = cy + 28 + math.max(34, th)
    g:line(cx + 20, divY, cx + cw - 20, divY, { thickness = 2 })
    local body = tostring(note.b or "")
    if #body == 0 then body = "(Empty note)" end
    g:text_box(cx + 20, divY + 16, cw - 40, cy + ch - divY - 32, body, { font = "medium", line_height = 28 })
  end

  -- Footer
  g:line(22, H - 36, W - 22, H - 36, { thickness = 1 })
  local wc = 0
  if note and note.b then _, wc = tostring(note.b):gsub("%S+", "") end
  g:text(22, H - 26, (count > 0) and string.format("%d words  ·  %d saved", wc, count) or "Quick Notes", { font = "small" })
  g:text(W - 22, H - 26, "CrossDeck", { font = "small", align = "right", bold = true })

  if ctx.lock and ctx.lock.done then ctx.lock:done() end
end

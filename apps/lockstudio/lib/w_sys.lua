-- Lockscreen Studio: System & media widgets (Charge Graph, Wi-Fi, QR, HD Moon, Photo, Notes).
local cfgMod = require("lib/cfg")
local M = {}

local function moonInfo(now)
  local SYN, REF = 29.530588853, 947182440
  local ep = (now and now.valid and tonumber(now.epoch_sec)) or 1798500000
  local cyc = (ep - REF) / 86400.0 / SYN
  local p = cyc - math.floor(cyc); if p < 0 then p = p + 1.0 end
  local nm = (p < 0.03 or p >= 0.97) and "New Moon"
    or (p < 0.22 and "Waxing Crescent") or (p < 0.28 and "First Quarter")
    or (p < 0.47 and "Waxing Gibbous") or (p < 0.53 and "Full Moon")
    or (p < 0.72 and "Waning Gibbous") or (p < 0.78 and "Last Quarter") or "Waning Crescent"
  local toF = 0.5 - p; if toF < 0 then toF = toF + 1.0 end
  return { phase = p, age = p * SYN, illum = math.floor((1.0 - math.cos(p * 2.0 * math.pi)) * 50.0 + 0.5),
    name = nm, toFull = math.floor(toF * SYN + 0.5), toNew = math.floor((1.0 - p) * SYN + 0.5) }
end

function M.charge(ctx, g, x, y, w, h, _, _, ui)
  local b = ctx.device:battery() or { percent = 0, charging = false }
  local pct = math.floor(tonumber(b.percent) or 0)
  ui.card(g, x, y, w, h, "CHARGE", pct .. "%" .. (b.charging and " +" or ""))
  local log = cfgMod.loadChargeLog(ctx)
  if #log == 0 then log = { { p = pct, c = b.charging and 1 or 0 } } end
  local gx, gy, gw, gh = x + 30, y + 38, w - 42, math.max(44, h - 68)
  g:text(x + 6, gy - 5, "100", { font = "small" })
  g:text(x + 12, gy + math.floor(gh / 2) - 5, "50", { font = "small" })
  g:text(x + 18, gy + gh - 9, "0", { font = "small" })
  g:rect(gx, gy, gw, gh, { thickness = 1 })
  local my = gy + math.floor(gh / 2)
  for dx = 4, gw - 6, 8 do g:line(gx + dx, my, gx + dx + 3, my, { thickness = 1 }) end
  local n, pts, poly = #log, {}, {}
  for i = 1, n do
    local px = (n == 1) and (gx + gw - 6) or (gx + 4 + math.floor(((gw - 8) * (i - 1)) / (n - 1)))
    local pv = math.max(0, math.min(100, tonumber(log[i].p) or 0))
    local py = gy + gh - 2 - math.floor(((gh - 4) * pv) / 100)
    pts[i], poly[i] = { x = px, y = py, c = tonumber(log[i].c) or 0 }, { px, py }
    for sy = py + 4, gy + gh - 3, 5 do g:line(px, sy, px, sy + 1, { thickness = 1 }) end
  end
  if #poly >= 2 then g:polyline(poly, { thickness = 2 }) end
  for i = 1, #pts do
    if pts[i].c == 1 or i == #pts then g:circle(pts[i].x, pts[i].y, (i == #pts) and 3 or 2, { fill = (pts[i].c == 1) }) end
  end
  local d = pct - (tonumber(log[1].p) or pct)
  local tr = (d > 0 and ("+" .. d .. "%")) or (d < 0 and (d .. "%")) or "steady"
  g:text(x + 12, gy + gh + 6, ui.clip(g, string.format("%d pts | %s", n, b.charging and "Charging" or tr), "small", w - 24, false), { font = "small" })
end

function M.wifi(ctx, g, x, y, w, h, _, _, ui)
  local ws = ctx.net and ctx.net:status() or { connected = false, ssid = "", rssi = 0, ip = "", saved = {} }
  ui.card(g, x, y, w, h, "WI-FI", ws.connected and "ON" or "SLEEP")
  local ix, cy, iw = x + 12, y + 34, w - 24
  if ws.connected and #(ws.ssid or "") > 0 then
    local bars = (ws.rssi >= -55) and 4 or ((ws.rssi >= -67) and 3 or ((ws.rssi >= -78) and 2 or 1))
    for i = 1, 4 do g:rect(ix + (i - 1) * 5, cy + 16 - (4 + i * 3), 3, 4 + i * 3, { fill = (i <= bars) }) end
    g:text(ix + 24, cy, ui.clip(g, ws.ssid, "medium", iw - 24, true), { font = "medium", bold = true })
    cy = cy + 24
  else g:text(ix, cy, "Wi-Fi sleeping", { font = "small", bold = true }); cy = cy + 20 end
  local sv = type(ws.saved) == "table" and ws.saved or {}
  g:line(ix, cy + 2, ix + iw, cy + 2, { thickness = 1 }); cy = cy + 8
  g:text(ix, cy, "Saved (" .. #sv .. "):", { font = "small", bold = true }); cy = cy + 18
  for i = 1, math.min(math.max(1, math.floor((y + h - 8 - cy) / 18)), #sv) do
    local pfx = (ws.connected and sv[i] == ws.ssid) and "* " or "- "
    g:text(ix, cy, ui.clip(g, pfx .. tostring(sv[i]), "small", iw, false), { font = "small" }); cy = cy + 18
  end
end

function M.qr(ctx, g, x, y, w, h, cfg, _, ui)
  local sm, lbl = (w < 260), tostring(cfg.qr_label or "QR CODE")
  ui.card(g, x, y, w, h, ui.clip(g, (#lbl > 0 and lbl or "QR CODE"), "small", w - 24, true), "")
  local payload = tostring(cfg.qr_text or "")
  local img = (#payload > 0 and ctx.qr) and ctx.qr:encode(payload) or nil
  if not img then g:text(x + 12, y + 42, "Set QR text in Studio", { font = "small" }); return end
  local aw, ah = w - 24, h - 42
  if sm then
    local sub = (ah >= 120)
    local msq = math.min(aw - 8, ah - (sub and 22 or 6))
    local sz = math.min(msq, img.width * math.max(1, math.floor(msq / math.max(1, img.width))))
    g:image(img, x + math.floor((w - sz) / 2), y + 34 + math.floor(((ah - (sub and 18 or 0)) - sz) / 2), { w = sz, h = sz })
    if sub then
      local s = ui.clip(g, payload, "small", aw, false)
      g:text(x + math.floor((w - g:measure(s, { font = "small" })) / 2), y + h - 20, s, { font = "small" })
    end
  else
    local msq = math.min(ah - 6, math.floor(aw * 0.45))
    local sz = math.min(msq, img.width * math.max(1, math.floor(msq / math.max(1, img.width))))
    local qx, qy = x + 14, y + 34 + math.floor((ah - sz) / 2)
    g:image(img, qx, qy, { w = sz, h = sz })
    local tx = qx + sz + 16
    g:text(tx, qy + 4, ui.clip(g, lbl, "medium", (x + w - 12) - tx, true), { font = "medium", bold = true })
    g:text_box(tx, qy + 30, (x + w - 12) - tx, sz - 28, payload, { font = "small" })
  end
  if img.release then img:release() end
end

function M.moon(_, g, x, y, w, h, _, now, ui)
  local sm, m = (w < 260), moonInfo(now)
  ui.card(g, x, y, w, h, "MOON", m.illum .. "%")
  local ah = h - 40
  if sm then
    local r = math.max(22, math.min(44, math.floor(math.min(w - 36, ah - 46) / 2)))
    local cx, cy = x + math.floor(w / 2), y + 34 + r + 4
    g:moon(cx, cy, r, m.phase)
    local nm = ui.clip(g, m.name, "small", w - 16, true)
    g:text(x + math.floor((w - g:measure(nm, { font = "small", bold = true })) / 2), cy + r + 8, nm, { font = "small", bold = true })
    if cy + r + 26 <= y + h - 10 then
      local sb = string.format("Full %dd | New %dd", m.toFull, m.toNew)
      g:text(x + math.floor((w - g:measure(sb, { font = "small" })) / 2), cy + r + 25, sb, { font = "small" })
    end
  else
    local r = math.max(30, math.min(58, math.floor((ah - 12) / 2)))
    local cx, cy = x + 22 + r, y + 34 + math.floor(ah / 2)
    g:moon(cx, cy, r, m.phase)
    local tx, tw = cx + r + 20, (x + w - 14) - (cx + r + 20)
    g:text(tx, cy - 36, ui.clip(g, m.name, "large", tw, true), { font = "large", bold = true })
    g:text(tx, cy - 6, string.format("%d%% lit | Day %.1f / 29.5", m.illum, m.age), { font = "small" })
    g:text(tx, cy + 16, string.format("Full in %dd | New in %dd", m.toFull, m.toNew), { font = "small" })
  end
end

function M.photo(_, g, x, y, w, h, cfg, _, ui)
  local cap = tostring(cfg.photo_caption or "")
  ui.card(g, x, y, w, h, (#cap > 0 and ui.clip(g, cap, "small", w - 24, true) or "PHOTO"), "")
  local ix, iy, iw, ih, p = x + 10, y + 34, w - 20, h - 44, tostring(cfg.photo_path or "")
  if #p == 0 then g:text_box(ix + 4, iy + 8, iw - 8, ih - 8, "Put BMP/JPG/PNG in /photos or /sleep, then pick in Photo Setup.", { font = "small" })
  elseif not g:image_file(p, ix, iy, iw, ih) then g:text_box(ix + 4, iy + 8, iw - 8, ih - 8, "Unavailable: " .. p, { font = "small" })
  else g:rect(ix, iy, iw, ih, { thickness = 1 }) end
end

function M.notes(ctx, g, x, y, w, h, cfg, _, ui)
  local ext = (ctx.system and ctx.system.read_notes) and ctx.system:read_notes() or { installed = false, items = {} }
  local useExt = (cfg.notes_source ~= "custom") and ext.installed and type(ext.items) == "table" and #ext.items > 0
  ui.card(g, x, y, w, h, "NOTES", useExt and "Notes App" or "Custom")
  local ix, iy, iw, ih = x + 12, y + 34, w - 24, h - 42
  if useExt then
    local cy = iy
    for i = 1, math.min(3, #ext.items) do
      local n = ext.items[i]
      local ln = (#(n.title or "") > 0 and #(n.text or "") > 0) and (n.title .. ": " .. n.text) or (n.text or n.title or "")
      if #ln > 0 and cy + 16 < y + h - 6 then
        g:text_box(ix, cy, iw, math.min(40, y + h - 8 - cy), "- " .. ln, { font = "small" }); cy = cy + 36
      end
    end
  else g:text_box(ix, iy + 2, iw, ih, tostring(cfg.custom_note or ""), { font = "small" }) end
end

return M

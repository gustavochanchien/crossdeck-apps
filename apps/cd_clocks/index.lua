-- TypoClock: CrossDeck-native e-ink clock & lockscreen (Word, Swiss Minimal, Analog Bauhaus)
local W, H = 480, 800
local style, dark, h24, iv, sel = 1, 0, 0, 60, 1
local toast = ""

local WG = "ITLISASAMPMACQUARTERDCTWENTYFIVEXHALFSTENFTOPASTERUNINEONESIXTHREEFOURFIVETWOEIGHTELEVENSEVENTWELVETENSEOCLOCK"
local WH = "61379B67B71475864691581558BA1386B96B"
local MW = { [0]="A6B","37A514","468514","211239514","316514","31637A514","414514","31637A4AB","3164AB","2112394AB","4684AB","37A4AB" }
local SG = { [0]=63, 6, 91, 79, 102, 109, 125, 7, 127, 111 }
local DY = { "SUN","MON","TUE","WED","THU","FRI","SAT" }
local MO = { "JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC" }
local MD = { 31,28,31,30,31,30,31,31,30,31,30,31 }
local ST, IVS = { "WORD","SWISS","DIAL" }, { 60,300,900 }

local function load_cfg(ctx)
  local raw = ctx.storage:read("cfg.txt")
  if not raw then return end
  local a, b, c, d = raw:match("^(%d+),(%d+),(%d+),(%d+)")
  if a then
    style = math.max(1, math.min(3, tonumber(a) or 1))
    dark = (tonumber(b) == 1) and 1 or 0
    h24 = (tonumber(c) == 1) and 1 or 0
    local v = tonumber(d) or 60
    iv = (v == 300 or v == 900) and v or 60
  end
end

local function save_cfg(ctx)
  ctx.storage:write("cfg.txt", string.format("%d,%d,%d,%d", style, dark, h24, iv))
end

local function txt(g, x, y, s, f, b, al, c)
  g:text(x, y, s, { font = f or "small", bold = b, align = al, color = c })
end

local function fmt_t(hr, mn)
  if h24 == 1 then return string.format("%02d:%02d 24H", hr, mn) end
  local h = hr % 12; if h == 0 then h = 12 end
  return string.format("%d:%02d %s", h, mn, hr >= 12 and "PM" or "AM")
end

local function seg(g, d, x, y, w, h, t, fg)
  local m, r, hh, o = SG[d] or 0, t // 3, (h - t) // 2, { fill = true, color = fg }
  if (m & 1) ~= 0 then g:round_rect(x + 2, y, w - 4, t, r, o) end
  if (m & 2) ~= 0 then g:round_rect(x + w - t, y + 2, t, hh, r, o) end
  if (m & 4) ~= 0 then g:round_rect(x + w - t, y + hh + t - 2, t, hh, r, o) end
  if (m & 8) ~= 0 then g:round_rect(x + 2, y + h - t, w - 4, t, r, o) end
  if (m & 16) ~= 0 then g:round_rect(x, y + hh + t - 2, t, hh, r, o) end
  if (m & 32) ~= 0 then g:round_rect(x, y + 2, t, hh, r, o) end
  if (m & 64) ~= 0 then g:round_rect(x + 2, y + hh, w - 4, t, r, o) end
end

local function mks(m, s)
  for i = 1, #s, 3 do
    local r = tonumber(s:sub(i, i), 16)
    local c1, c2 = tonumber(s:sub(i + 1, i + 1), 16), tonumber(s:sub(i + 2, i + 2), 16)
    m[r] = m[r] | (((1 << (c2 - c1 + 1)) - 1) << (c1 - 1))
  end
end

local function draw_word(g, now, fg, bg)
  local hr, mn = now.hour or 10, now.minute or 10
  local m5, rem = mn // 5, mn % 5
  local dh = (m5 >= 7) and ((hr + 1) % 24) or hr
  local h12 = dh % 12; if h12 == 0 then h12 = 12 end
  local mask = { 0,0,0,0,0,0,0,0,0,0 }
  mks(mask, "112145" .. (h24 == 0 and (dh < 12 and "189" or "1AB") or "") .. MW[m5] .. WH:sub(h12 * 3 - 2, h12 * 3))

  local cw, ch = (W - 40) // 11, 52
  local gx, gy = (W - cw * 11) // 2, 72
  for r = 1, 10 do
    local rm, py = mask[r], gy + (r - 1) * ch
    for c = 1, 11 do
      local i, px = (r - 1) * 11 + c, gx + (c - 1) * cw
      if (rm & (1 << (c - 1))) ~= 0 then
        g:round_rect(px + 2, py + 4, cw - 4, ch - 8, 6, { fill = true, color = fg })
        txt(g, px + cw // 2, py + (ch - 30) // 2, WG:sub(i, i), "large", true, "center", bg)
      else
        txt(g, px + cw // 2, py + (ch - 20) // 2, WG:sub(i, i), "small", false, "center", fg)
      end
    end
  end
  local py = gy + 10 * ch + 22
  txt(g, 24, py - 4, fmt_t(hr, mn), "medium", true, nil, fg)
  for i = 1, 4 do
    g:circle(W - 28 - (4 - i) * 22, py + 8, 6, (i <= rem) and { fill = true, color = fg } or { thickness = 2, color = fg })
  end
end

local function draw_swiss(g, now, bat, fg, bg)
  local hr, mn = now.hour or 10, now.minute or 10
  local dh, tag = hr, "24H"
  if h24 == 0 then tag = hr >= 12 and "PM" or "AM"; dh = hr % 12; if dh == 0 then dh = 12 end end
  local dx, dw, dhi = 28, 118, 182
  seg(g, dh // 10, dx, 84, dw, dhi, 22, fg); seg(g, dh % 10, dx + dw + 24, 84, dw, dhi, 22, fg)
  g:line(dx, 290, dx + dw * 2 + 24, 290, { thickness = 3, color = fg })
  seg(g, mn // 10, dx, 314, dw, dhi, 22, fg); seg(g, mn % 10, dx + dw + 24, 314, dw, dhi, 22, fg)

  local rx = dx + dw * 2 + 46
  local rw = W - rx - 22
  g:line(rx - 14, 84, rx - 14, 496, { thickness = 2, color = fg })
  g:round_rect(rx, 84, rw, 42, 8, { fill = true, color = fg })
  txt(g, rx + rw // 2, 90, tag, "large", true, "center", bg)
  txt(g, rx, 152, DY[(now.weekday or 0) + 1] or "SUN", "large", true, nil, fg)
  txt(g, rx, 188, MO[now.month or 1] or "JAN", "medium", true, nil, fg)
  txt(g, rx, 218, string.format("%02d", now.day or 1), "large", true, nil, fg)
  txt(g, rx, 256, tostring(now.year or 2026), "small", false, nil, fg)

  local mcx, ep = rx + rw // 2, now.epoch_sec or 0
  local ph = (ep > 0) and (((ep - 947182440) % 2551443) / 2551443) or 0.25
  if ph < 0 then ph = ph + 1 end
  g:circle(mcx, 360, 34, { thickness = 2, color = fg })
  g:moon(mcx, 360, 30, ph)
  txt(g, mcx, 402, "LUNAR", "small", true, "center", fg)

  local bp = math.max(0, math.min(100, bat.percent or 0))
  txt(g, mcx, 454, string.format("BAT %d%%", bp), "small", true, "center", fg)
  g:round_rect(rx + 2, 478, rw - 4, 14, 4, { thickness = 2, color = fg })
  local fw = (rw - 8) * bp // 100
  if fw > 0 then g:rect(rx + 4, 480, fw, 10, { fill = true, color = fg }) end

  local y, m = now.year or 2026, now.month or 1
  local leap = (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0))
  local doy = now.day or 1
  for i = 1, m - 1 do doy = doy + MD[i] + ((i == 2 and leap) and 1 or 0) end
  local tot = leap and 366 or 365
  g:line(24, 536, W - 24, 536, { thickness = 2, color = fg })
  txt(g, 24, 554, string.format("YEAR PROGRESS · DAY %d / %d", doy, tot), "small", true, nil, fg)
  txt(g, W - 24, 554, ((doy * 100) // tot) .. "%", "small", true, "right", fg)
  local pw = W - 48
  g:round_rect(24, 584, pw, 18, 6, { thickness = 2, color = fg })
  local pfw = (pw - 6) * doy // tot
  if pfw > 2 then g:round_rect(27, 587, pfw, 12, 4, { fill = true, color = fg }) end
end

local function draw_bauhaus(g, now, fg, bg)
  local hr, mn = now.hour or 10, now.minute or 10
  local cx, cy, R = W // 2, 336, math.min(W // 2 - 44, 184)
  g:circle(cx, cy, R, { thickness = 4, color = fg })
  g:circle(cx, cy, R - 10, { thickness = 1, color = fg })
  for i = 0, 11 do
    local a, maj = math.rad(i * 30 - 90), (i % 3 == 0)
    local r0, r1, ca, sa = maj and (R - 32) or (R - 22), R - 12, math.cos(a), math.sin(a)
    g:line(cx + math.floor(ca * r0 + 0.5), cy + math.floor(sa * r0 + 0.5),
           cx + math.floor(ca * r1 + 0.5), cy + math.floor(sa * r1 + 0.5), { thickness = maj and 4 or 2, color = fg })
  end
  txt(g, cx, cy - R + 38, "12", "large", true, "center", fg)
  txt(g, cx, cy + R - 68, "6", "large", true, "center", fg)
  txt(g, cx + R - 46, cy - 15, "3", "large", true, "right", fg)
  txt(g, cx - R + 46, cy - 15, "9", "large", true, nil, fg)

  local ha, ma = math.rad(((hr % 12) + mn / 60.0) * 30 - 90), math.rad(mn * 6 - 90)
  g:line(cx - math.floor(math.cos(ha) * R * 0.14), cy - math.floor(math.sin(ha) * R * 0.14),
         cx + math.floor(math.cos(ha) * R * 0.52), cy + math.floor(math.sin(ha) * R * 0.52), { thickness = 7, color = fg })
  g:line(cx - math.floor(math.cos(ma) * R * 0.18), cy - math.floor(math.sin(ma) * R * 0.18),
         cx + math.floor(math.cos(ma) * R * 0.76), cy + math.floor(math.sin(ma) * R * 0.76), { thickness = 4, color = fg })
  g:circle(cx, cy, 10, { fill = true, color = fg })
  g:circle(cx, cy, 4, { fill = true, color = bg })

  local fy = cy + R + 34
  g:line(36, fy, W - 36, fy, { thickness = 2, color = fg })
  txt(g, cx, fy + 16, fmt_t(hr, mn), "large", true, "center", fg)
  txt(g, cx, fy + 52, string.format("%s · %s %02d, %d", DY[(now.weekday or 0) + 1] or "SUN", MO[now.month or 1] or "JAN", now.day or 1, now.year or 2026), "small", false, "center", fg)
end

local function is_lock(ctx)
  return ctx.lockscreen and ctx.lockscreen.is_default and ctx.lockscreen:is_default() or false
end

local function activate(ctx, idx)
  toast = ""
  if idx == 1 then style = (style % 3) + 1
  elseif idx == 2 then dark = 1 - dark
  elseif idx == 3 then h24 = 1 - h24
  elseif idx == 4 then
    if is_lock(ctx) then
      for i = 1, #IVS do if IVS[i] == iv then iv = IVS[(i % #IVS) + 1]; break end end
    end
    save_cfg(ctx)
    if ctx.lockscreen and ctx.lockscreen.set_default then
      local ok = ctx.lockscreen:set_default(iv)
      toast = ok and ("Lockscreen ON (" .. (iv // 60) .. "m wake)") or "Lockscreen error"
    end
    ctx:invalidate(); return
  end
  save_cfg(ctx); ctx:invalidate()
end

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W, H = d.w, d.h end
  load_cfg(ctx)
  if ctx.set_tick then ctx:set_tick(15000) end
end

function on_tick(ctx) ctx:invalidate() end

function on_draw(ctx, g)
  local bg = (dark == 1) and 1 or 0
  local fg = 1 - bg
  g:clear(bg)
  local now = ctx.clock:now()
  if not now or not now.valid then now = { year=2026, month=1, day=1, weekday=4, hour=10, minute=10, epoch_sec=0 } end
  local bat = ctx.device:battery() or { percent=100, charging=false }

  txt(g, 22, 18, string.format("%s · %s %02d", DY[(now.weekday or 0) + 1] or "SUN", MO[now.month or 1] or "JAN", now.day or 1), "small", true, nil, fg)
  txt(g, W - 22, 18, string.format("%d%%%s", bat.percent or 0, bat.charging and "+" or ""), "small", true, "right", fg)
  g:line(22, 46, W - 22, 46, { thickness = 2, color = fg })

  if style == 1 then draw_word(g, now, fg, bg)
  elseif style == 2 then draw_swiss(g, now, bat, fg, bg)
  else draw_bauhaus(g, now, fg, bg) end

  local by = H - 96
  g:line(18, by - 12, W - 18, by - 12, { thickness = 1, color = fg })
  if #toast > 0 then txt(g, W // 2, by - 36, toast, "small", true, "center", fg) end
  local lon, ivs = is_lock(ctx), (iv // 60) .. "m"
  local pills = {
    { "STYLE", ST[style] }, { "THEME", dark == 1 and "DARK" or "LIGHT" },
    { "CLOCK", h24 == 1 and "24H" or "12H" }, { lon and ("LOCK " .. ivs) or "LOCK", lon and "ON" or ("SET " .. ivs) },
  }
  local pw = (W - 60) // 4
  for i = 1, 4 do
    local px, act = 18 + (i - 1) * (pw + 8), (i == sel)
    if act then
      g:round_rect(px, by, pw, 54, 8, { fill = true, color = "light_gray" })
      g:round_rect(px, by, pw, 54, 8, { thickness = 2, color = fg })
    else
      g:round_rect(px, by, pw, 54, 8, { thickness = 1, color = fg })
    end
    local tc = act and 1 or fg
    txt(g, px + pw // 2, by + 7, pills[i][1], "small", act, "center", tc)
    txt(g, px + pw // 2, by + 28, pills[i][2], "small", true, "center", tc)
  end
  txt(g, W // 2, H - 30, "Up/Down: Style  ·  Left/Right: Option  ·  OK: Apply  ·  Back", "small", false, "center", fg)
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then save_cfg(ctx); ctx:quit(); return false end
      return true
    end
    if ev.phase == "up" then return true end
    if ev.key == "up" then style = (style == 1) and 3 or (style - 1); toast = ""; save_cfg(ctx); ctx:invalidate()
    elseif ev.key == "down" then style = (style % 3) + 1; toast = ""; save_cfg(ctx); ctx:invalidate()
    elseif ev.key == "left" then sel = (sel == 1) and 4 or (sel - 1); ctx:invalidate()
    elseif ev.key == "right" then sel = (sel % 4) + 1; ctx:invalidate()
    elseif ev.key == "ok" then activate(ctx, sel) end
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and (ev.gesture == "tap" or (ev.phase == "up" and (not ev.gesture or ev.gesture == ""))) then
    local x, y, by = ev.x or 0, ev.y or 0, H - 96
    if y >= by and y <= by + 56 then
      local idx = ((x - 18) // (((W - 60) // 4) + 8)) + 1
      if idx >= 1 and idx <= 4 then sel = idx; activate(ctx, idx) end
    else
      style = (style % 3) + 1; toast = ""; save_cfg(ctx); ctx:invalidate()
    end
    return true
  end
  return false
end

function on_leave(ctx) save_cfg(ctx) end

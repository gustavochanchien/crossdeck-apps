local W, H, TOP, NP, MP, MSTEP, ER, QRS = 480, 800, 56, 8, 60, 3, 14, 180
local FN = { 'small', 'medium', 'large' }
local ST = { 'S', 'M', 'L' }
local BTNS = { 'Tool', 'Undo', 'Page', 'Lock', 'Clear' }
local TOOLS = { { 'Draw S', 'draw', 1 }, { 'Draw M', 'draw', 2 }, { 'Draw L', 'draw', 3 }, { 'Erase', 'erase' }, { 'Text S', 'text', 1 }, { 'Text M', 'text', 2 }, { 'Text L', 'text', 3 }, { 'QR code', 'qr' } }
local POFF = { { 0, 0 }, { 0, 0, 1, 0, -1, 0, 0, 1, 0, -1 }, { 0, 0, 1, 0, -1, 0, 0, 1, 0, -1, 1, 1, -1, 1, 1, -1, -1, -1, 2, 0, -2, 0, 0, 2, 0, -2 } }

local page, items, cur, tool, fsz, pen, status = 1, {}, nil, 'draw', 2, 1, ''
local esnap, eundo, eat, qrc, qrn = nil, {}, nil, {}, 0
local tmenu, fz, bsel, tsel, msel, cx, cy, modal = false, 'bar', 1, 5, 1, 24, 90, nil

local function sh(s, n) s = tostring(s); return #s <= n and s or (s:sub(1, n - 1) .. '~') end
local function tlbl() return tool == 'erase' and 'Erase' or tool == 'qr' and 'QR code' or tool == 'text' and ('Text ' .. ST[fsz]) or ('Draw ' .. ST[pen]) end
local function tis(t) return t[2] == tool and (tool == 'text' and t[3] == fsz or tool == 'draw' and t[3] == pen or tool == 'erase' or tool == 'qr') end
local function qr_rel() for _, im in pairs(qrc) do if im ~= false then pcall(im.release, im) end end; qrc, qrn = {}, 0 end

local function save_p()
  local o = {}
  for _, it in ipairs(items) do
    if it.k == 's' then
      local p = {}; for i = 1, #it.pts - 1, 2 do p[#p + 1] = it.pts[i] .. ',' .. it.pts[i + 1] end
      o[#o + 1] = 'S' .. ((it.w or 1) > 1 and tostring(it.w) or '') .. ' ' .. table.concat(p, ' ')
    elseif it.k == 't' then o[#o + 1] = 'T ' .. it.x .. ' ' .. it.y .. ' ' .. it.f .. ' ' .. (it.text:gsub('[\r\n]', ' '))
    elseif it.k == 'q' then o[#o + 1] = 'Q ' .. it.x .. ' ' .. it.y .. ' ' .. (it.text:gsub('[\r\n]', ' ')) end
  end
  if ctx.storage then pcall(ctx.storage.write, ctx.storage, 'page' .. page .. '.txt', table.concat(o, '\n')) end
end

local function load_p(p)
  qr_rel(); page, items, eundo, esnap = p, {}, {}, nil
  local st = ctx.storage; local ok, d = st and pcall(st.read, st, 'page' .. p .. '.txt') or false, nil
  if ok and type(d) == 'string' then
    for l in (d .. '\n'):gmatch('([^\n]*)\n') do
      local k = l:sub(1, 1)
      if k == 'S' then
        local pts = {}; for x, y in l:gmatch('(%-?%d+),(%-?%d+)') do pts[#pts + 1] = tonumber(x); pts[#pts + 1] = tonumber(y) end
        local w = tonumber(l:match('^S(%d) ')) or 1
        if #pts >= 2 then items[#items + 1] = { k = 's', pts = pts, w = math.max(1, math.min(3, w)) } end
      elseif k == 'T' then local x, y, f, tx = l:match('^T (%-?%d+) (%-?%d+) (%d) (.*)$'); if x then items[#items + 1] = { k = 't', x = tonumber(x), y = tonumber(y), f = tonumber(f), text = tx } end
      elseif k == 'Q' then local x, y, tx = l:match('^Q (%-?%d+) (%-?%d+) (.+)$'); if x then items[#items + 1] = { k = 'q', x = tonumber(x), y = tonumber(y), text = tx } end end
    end
  end
  ctx.state = ctx.state or {}; ctx.state.page = p
end

local function dstroke(g, pts, w)
  local n = #pts; w = w or 1
  if n == 2 then g:circle(pts[1], pts[2], w); return end
  local off = POFF[w] or POFF[1]; local i = 1
  while i < n - 1 do
    local j = math.min(n, i + MP * 2 - 1)
    for oi = 1, #off, 2 do
      local ch = {}; for k = i, j, 2 do ch[#ch + 1] = pts[k] + off[oi]; ch[#ch + 1] = pts[k + 1] + off[oi + 1] end
      g:polyline(ch)
    end
    i = j - 1
  end
end

local function mbtns()
  local y, o = 250 + #modal.lines * 26, {}
  for i, b in ipairs(modal.buttons) do o[i] = { x = 50, y = y + (i - 1) * 62, w = 380, h = 52, l = b[1], a = b[2] } end
  return o, y + #modal.buttons * 62 - 170
end

function on_draw(_, g)
  if not g then return end
  g:clear(0)
  local F = ctx.fonts; local sm, md, lg = F and F.small, F and F.medium, F and F.large
  local OS, OM, OF = { font = sm }, { font = md }, { fill = true, color = 1 }
  local OIS, OIM = { font = sm, color = 0, bold = true }, { font = md, color = 0, bold = true }
  for i, nm in ipairs(BTNS) do
    local x, foc = 4 + (i - 1) * 94, (not modal and not tmenu and fz == 'bar' and bsel == i)
    g:rect(x, 6, 93, 36, foc and OF or nil)
    g:text(x + 6, 13, i == 1 and tlbl() or nm, foc and OIS or OS)
  end
  local ht = fz == 'canvas' and ('Place ' .. tlbl() .. ': Arrows move · OK place · Back menu') or ('page ' .. page .. '/' .. NP .. '  ' .. #items .. ' items  ' .. (status ~= '' and status or 'Down: canvas'))
  g:text(6, 46, sh(ht, 54), OS); g:line(0, 64, W, 64)
  if modal then
    local bs, h = mbtns(); if #bs > 0 and (msel < 1 or msel > #bs) then msel = 1 end
    g:rect(30, 180, 420, h, { fill = true, color = 0 }); g:rect(30, 180, 420, h); g:rect(33, 183, 414, h - 6)
    g:text(50, 198, modal.title, { font = lg })
    for i, l in ipairs(modal.lines) do g:text(50, 240 + (i - 1) * 26, l, OS) end
    for i, b in ipairs(bs) do g:rect(b.x, b.y, b.w, b.h, i == msel and OF or nil); g:text(b.x + 16, b.y + 14, b.l, i == msel and OIM or OM) end
    return
  end
  if tmenu then
    g:rect(4, 72, 220, #TOOLS * 60 + 8, { fill = true, color = 0 }); g:rect(4, 72, 220, #TOOLS * 60 + 8)
    if tsel < 1 or tsel > #TOOLS then tsel = 1 end
    for i, t in ipairs(TOOLS) do
      local y = 76 + (i - 1) * 60
      if i == tsel then g:rect(8, y, 212, 54, OF); g:text(24, y + 14, (tis(t) and '* ' or '') .. t[1], OIM)
      else g:rect(8, y, 212, 54); if tis(t) then g:rect(11, y + 3, 206, 48) end; g:text(24, y + 14, t[1], OM) end
    end
    return
  end
  for _, it in ipairs(items) do
    if it.k == 's' then dstroke(g, it.pts, it.w)
    elseif it.k == 't' then local f = F and F[FN[it.f] or 'medium']; g:text(it.x, it.y, it.text, f and { font = f } or nil)
    elseif it.k == 'q' then
      local im = qrc[it.text]
      if im == nil then if qrn >= 6 then qr_rel() end; local ok, r = ctx.qr and pcall(ctx.qr.encode, ctx.qr, it.text, { size = QRS }) or false, nil; im = (ok and r) or false; qrc[it.text] = im; if im then qrn = qrn + 1 end end
      if im then g:image(im, it.x, it.y) else g:rect(it.x, it.y, QRS, QRS); g:text(it.x + 10, it.y + 80, 'QR: ' .. it.text:sub(1, 12), OS) end
    end
  end
  if cur then dstroke(g, cur.pts, cur.w) end
  if eat then g:circle(eat[1], eat[2], ER) end
  if fz == 'canvas' then
    g:line(cx - 10, cy, cx + 10, cy, { line_width = 2 }); g:line(cx, cy - 10, cx, cy + 10, { line_width = 2 })
    if tool == 'qr' then g:rect(math.max(0, math.min(W - QRS, cx - 90)), math.max(66, math.min(H - QRS, cy - 90)), QRS, QRS, { line_width = 1 })
    elseif tool == 'erase' then g:circle(cx, cy, ER) end
  end
end

local in_x, in_y, in_qr = 0, 0, false
local function on_text_in(_, s)
  if type(s) == 'string' and #s > 0 then
    if in_qr then items[#items + 1] = { k = 'q', x = math.max(0, math.min(W - QRS, in_x - 90)), y = math.max(66, math.min(H - QRS, in_y - 90)), text = s }
    else items[#items + 1] = { k = 't', x = in_x, y = in_y, f = fsz, text = s } end
    save_p()
  end
  ctx:invalidate()
end
local function add_at(x, y, q)
  in_x, in_y, in_qr = x, y, q
  ctx.input:text({ title = q and 'QR code: link, phone, text' or ('Text for page ' .. page), text = '', max_bytes = 256 }, on_text_in)
end

local function erase_at(x, y)
  local o, ch = {}, false
  for _, it in ipairs(items) do
    if it.k == 'q' then
      if x >= it.x and x <= it.x + QRS and y >= it.y and y <= it.y + QRS then ch = true else o[#o + 1] = it end
    elseif it.k == 't' then
      local f = ctx.fonts and ctx.fonts[FN[it.f] or 'medium']
      local w, h = f and f:measure(it.text) or (#it.text * 12), (f and tonumber(f.line_height)) or 24
      if x >= it.x - 4 and x <= it.x + w + 4 and y >= it.y - 4 and y <= it.y + h + 4 then ch = true else o[#o + 1] = it end
    elseif it.k == 's' then
      local pts, r2, pc, pcs, hit = it.pts, (ER + (it.w or 1) - 1) ^ 2, {}, {}, false
      for i = 1, #pts - 1, 2 do
        local dx, dy = pts[i] - x, pts[i + 1] - y
        if dx * dx + dy * dy <= r2 then hit = true; if #pc >= 4 then pcs[#pcs + 1] = pc end; pc = {}
        else
          local n = #pc
          if n >= 2 then
            local ax, ay = pts[i] - pc[n - 1], pts[i + 1] - pc[n]; local l2 = ax * ax + ay * ay
            local t = l2 > 0 and math.max(0, math.min(1, ((x - pc[n - 1]) * ax + (y - pc[n]) * ay) / l2)) or 0
            local qx, qy = pc[n - 1] + t * ax - x, pc[n] + t * ay - y
            if qx * qx + qy * qy <= r2 then hit = true; if n >= 4 then pcs[#pcs + 1] = pc end; pc = {} end
          end
          pc[#pc + 1] = pts[i]; pc[#pc + 1] = pts[i + 1]
        end
      end
      if not hit then o[#o + 1] = it else ch = true; if #pc >= 4 then pcs[#pcs + 1] = pc end; for _, c in ipairs(pcs) do o[#o + 1] = { k = 's', pts = c, w = it.w } end end
    else o[#o + 1] = it end
  end
  if ch then if not esnap then esnap = items end; items = o end
end
local function edone()
  eat = nil; if not esnap then return end
  eundo[#eundo + 1] = { before = esnap, after = items, n = #items }; if #eundo > 10 then table.remove(eundo, 1) end; esnap = nil; save_p()
end

local function act_modal(a)
  modal = nil
  if a == 'lc' or a == 'ln' then
    local wc, L = a == 'lc', ctx.lockscreen
    if ctx.storage then pcall(ctx.storage.write, ctx.storage, 'lock.txt', page .. '\n' .. (wc and 'clock' or 'noclock')) end
    ctx.state = ctx.state or {}; ctx.state.lock_page, ctx.state.lock_clock = page, wc
    if L then local ok, def = pcall(L.is_default, L); if not (ok and def == true) then pcall(L.set_default, L) end end
    status = 'lock page ' .. page .. (wc and ' +clock' or ' no clock')
  elseif a == 'clr' then items, eundo = {}, {}; save_p() end
end

local function act_btn(i)
  if i == 1 then tmenu = not tmenu
  elseif i == 2 then
    local tp = eundo[#eundo]
    if tp and tp.after == items and #items == tp.n then items = tp.before; table.remove(eundo); save_p()
    elseif #items > 0 then table.remove(items); save_p() end
  elseif i == 3 then load_p(page % NP + 1)
  elseif i == 4 then
    if not ctx.lockscreen then status = 'no ctx.lockscreen'; return end
    modal = { title = 'Lock screen', lines = { 'Show page ' .. page .. ' when locked.', 'With clock redraws every minute.' }, buttons = { { 'With clock', 'lc' }, { 'No clock', 'ln' }, { 'Cancel', 'x' } } }
  elseif i == 5 then modal = { title = 'Clear page ' .. page, lines = { 'Erase everything on this page?' }, buttons = { { 'Erase', 'clr' }, { 'Cancel', 'x' } } } end
end

function on_input(_, e)
  if type(e) ~= 'table' then return true end
  local h = true
  if e.type == 'key' then
    if e.key == 'back' then
      if e.phase ~= 'up' and e.phase ~= nil then return true end
      if modal then modal = nil elseif tmenu then tmenu = false elseif fz == 'canvas' then fz = 'bar' else h = false end
      if h then ctx:invalidate() end; return h
    end
    if e.phase == 'up' or e.phase == 'release' then return true end
    if modal then
      local bs = mbtns()
      if e.key == 'up' or e.key == 'left' then msel = ((msel - 2) % #bs) + 1
      elseif e.key == 'down' or e.key == 'right' then msel = (msel % #bs) + 1
      elseif e.key == 'ok' and bs[msel] then act_modal(bs[msel].a) end
    elseif tmenu then
      if e.key == 'up' or e.key == 'left' then tsel = ((tsel - 2) % #TOOLS) + 1
      elseif e.key == 'down' or e.key == 'right' then tsel = (tsel % #TOOLS) + 1
      elseif e.key == 'ok' then local t = TOOLS[tsel]; if t then tool = t[2]; if t[2] == 'text' then fsz = t[3] elseif t[2] == 'draw' then pen = t[3] end end; tmenu = false; if tool ~= 'draw' then fz = 'canvas' end end
    elseif fz == 'bar' then
      if e.key == 'left' then bsel = ((bsel - 2) % 5) + 1 elseif e.key == 'right' then bsel = (bsel % 5) + 1
      elseif e.key == 'down' then if tool == 'draw' then tool, fsz = 'text', 2 end; fz = 'canvas'
      elseif e.key == 'ok' then msel = 1; for i, t in ipairs(TOOLS) do if tis(t) then tsel = i; break end end; act_btn(bsel) end
    else
      if e.key == 'left' then cx = math.max(12, cx - 28) elseif e.key == 'right' then cx = math.min(456, cx + 28)
      elseif e.key == 'up' then if cy - 28 < 72 then fz = 'bar' else cy = cy - 28 end
      elseif e.key == 'down' then cy = math.min(764, cy + 28)
      elseif e.key == 'ok' then
        if tool == 'qr' then add_at(cx, cy, true); cy = math.min(740, cy + 196)
        elseif tool == 'erase' then erase_at(cx, cy); edone()
        else if tool ~= 'text' then tool, fsz = 'text', 2 end; add_at(cx, cy, false); cy = math.min(760, cy + 36) end
      end
    end
  elseif e.type == 'pointer' or e.type == 'touch' then
    local x, y, ph = e.x or 0, e.y or 0, e.phase
    if modal then
      if ph == 'up' then
        local bs, hh = mbtns()
        for _, b in ipairs(bs) do if x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then act_modal(b.a); ctx:invalidate(); return true end end
        if y < 180 or y > 180 + hh then modal = nil end
      end
    elseif tmenu then
      if ph == 'up' then
        local i = (y - 76) // 60 + 1
        if y < 46 then local b = (x - 4) // 94 + 1; if b ~= 1 then tmenu = false end; if b >= 1 and b <= 5 then act_btn(b) end
        elseif x >= 4 and x < 224 and i >= 1 and i <= #TOOLS and y >= 72 then local t = TOOLS[i]; tool = t[2]; if t[2] == 'text' then fsz = t[3] elseif t[2] == 'draw' then pen = t[3] end; tmenu = false
        else tmenu = false end
      end
    elseif tool == 'erase' and (eat or (ph == 'down' and y > 64)) then
      if ph == 'up' then edone()
      elseif y > 64 then
        local px, py = eat and eat[1] or x, eat and eat[2] or y
        local stp = math.max(1, math.ceil(math.sqrt((x - px) ^ 2 + (y - py) ^ 2) / 7))
        for k = 1, stp do erase_at(math.floor(px + (x - px) * k / stp), math.floor(py + (y - py) * k / stp)) end; eat = { x, y }
      end
    elseif ph == 'down' then if y > 64 and tool == 'draw' then cur = { k = 's', pts = { x, y }, w = pen } end
    elseif ph == 'move' and cur then
      local n = #cur.pts; local dx, dy = x - cur.pts[n - 1], y - cur.pts[n]
      if dx * dx + dy * dy >= 9 then cur.pts[n + 1], cur.pts[n + 2] = x, y end
    elseif ph == 'up' then
      if cur then local n = #cur.pts; if x ~= cur.pts[n - 1] or y ~= cur.pts[n] then cur.pts[n + 1], cur.pts[n + 2] = x, y end; items[#items + 1] = cur; cur = nil; save_p()
      elseif y < 46 then local i = (x - 4) // 94 + 1; if i >= 1 and i <= 5 then act_btn(i) end
      elseif y > 64 and (tool == 'text' or tool == 'qr') then add_at(x, y, tool == 'qr') end
    end
  end
  ctx:invalidate(); return h
end

function on_load()
  local p = tonumber(ctx.state and ctx.state.page) or 1
  if p < 1 or p > NP then p = 1 end
  if ctx.device and ctx.device.has_pointer == false then tool, fsz = 'text', 2 end
  load_p(p)
end
function on_leave() save_p() end

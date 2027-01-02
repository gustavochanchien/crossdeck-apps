-- lib/downloads.lua: Offline /Manga/ Downloads Manager for CrossDeck Neko-Lite.
local DL = {}

local st = nil

local function endsWithXtc(name)
  return type(name) == "string" and name:lower():sub(-4) == ".xtc" and name:sub(1, 1) ~= "."
end

local function fmtMb(bytes)
  local mb = (tonumber(bytes) or 0) / 1048576
  if mb >= 100 then return string.format("%.0f MB", mb) end
  return string.format("%.1f MB", mb)
end

local function prettyChapter(name)
  local n = tostring(name or ""):match("^Ch_(%d[%d%.]*)%.xtc$")
  if n then
    local num = n:gsub("^0+(%d)", "%1")
    return "Ch. " .. num
  end
  local one = tostring(name or ""):match("^Ch_Oneshot")
  if one then return "Oneshot" end
  return tostring(name or ""):gsub("%.xtc$", "")
end

local function scanSeries(ctx)
  local out = {}
  st.freeMb = (ctx.library and ctx.library.free_mb) and math.floor(tonumber(ctx.library:free_mb()) or 0) or 0
  local dirs = (ctx.library and ctx.library.list) and ctx.library:list("/Manga") or {}
  for _, d in ipairs(type(dirs) == "table" and dirs or {}) do
    if d.is_dir and type(d.name) == "string" and d.name:sub(1, 1) ~= "." then
      local sp = d.path or ("/Manga/" .. d.name)
      local files = ctx.library:list(sp) or {}
      local tot, rd, bytes = 0, 0, 0
      for _, f in ipairs(type(files) == "table" and files or {}) do
        if not f.is_dir and endsWithXtc(f.name) then
          tot = tot + 1
          if f.is_read then rd = rd + 1 end
          bytes = bytes + (tonumber(f.size) or 0)
        end
      end
      if tot > 0 then
        out[#out + 1] = { name = d.name, path = sp, total = tot, read = rd, bytes = bytes }
      end
    end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  st.series = out
  st.sel = math.max(1, math.min(math.max(1, #out), st.sel))
end

local function scanChapters(ctx, ser)
  local out = {}
  local files = (ctx.library and ctx.library.list) and ctx.library:list(ser.path) or {}
  for _, f in ipairs(type(files) == "table" and files or {}) do
    if not f.is_dir and endsWithXtc(f.name) then
      out[#out + 1] = {
        name = f.name,
        label = prettyChapter(f.name),
        path = f.path or (ser.path .. "/" .. f.name),
        size = tonumber(f.size) or 0,
        is_read = f.is_read == true,
      }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  st.chapters = out
  st.chSel = math.max(1, math.min(math.max(1, #out), st.chSel))
end

function DL.open(ctx, opts)
  st = {
    view = "series",
    series = {},
    chapters = {},
    curSeries = nil,
    sel = 1,
    chSel = 1,
    freeMb = 0,
    sheet = nil,
    sheetSel = 1,
    onExit = opts and opts.onExit,
  }
  scanSeries(ctx)
  ctx:invalidate()
end

function DL.refresh(ctx)
  if not st then return end
  if st.view == "chapters" and st.curSeries then
    scanChapters(ctx, st.curSeries)
  end
  scanSeries(ctx)
  ctx:invalidate()
end

function DL.stop()
  st = nil
end

local function seriesActions(ser)
  return {
    { id = "browse", t = "Browse Chapters (" .. ser.total .. ")", v = "OPEN" },
    { id = "read_all", t = "Mark All Read", v = "READ" },
    { id = "unread_all", t = "Mark All Unread", v = "NEW" },
    { id = "del_read", t = "Delete Read Chapters (" .. ser.read .. ")", v = "DEL" },
    { id = "del_ser", t = "Delete Series", v = "DEL" },
  }
end

local function chapterActions(ch)
  return {
    { id = "open", t = "Read Now (.xtc)", v = "READ" },
    { id = "toggle", t = ch.is_read and "Mark Unread" or "Mark Read", v = ch.is_read and "NEW" or "READ", hi = not ch.is_read },
    { id = "del", t = "Delete Chapter", v = "DEL" },
  }
end

local function runSeriesAct(ctx, ser, act)
  st.sheet = nil
  if not ser or not act then ctx:invalidate(); return end
  if act.id == "browse" then
    st.curSeries = ser
    st.view = "chapters"
    st.chSel = 1
    scanChapters(ctx, ser)
    ctx:invalidate()
  elseif act.id == "read_all" or act.id == "unread_all" then
    local val = (act.id == "read_all")
    local files = ctx.library:list(ser.path) or {}
    for _, f in ipairs(files) do
      if not f.is_dir and endsWithXtc(f.name) then
        ctx.library:mark_read(f.path or (ser.path .. "/" .. f.name), val)
      end
    end
    scanSeries(ctx)
    ctx.dialog:toast(val and "Marked all read" or "Marked all unread")
    ctx:invalidate()
  elseif act.id == "del_read" then
    if ser.read == 0 then ctx.dialog:toast("No read chapters"); ctx:invalidate(); return end
    ctx.dialog:confirm({ title = "Delete Read Chapters?", text = "Delete " .. ser.read .. " read chapter(s) from " .. ser.name .. "?" }, function(c, ok)
      if not ok then return end
      local files = c.library:list(ser.path) or {}
      local removed, left = 0, 0
      for _, f in ipairs(files) do
        if not f.is_dir and endsWithXtc(f.name) then
          if f.is_read then
            if c.library:remove(f.path or (ser.path .. "/" .. f.name)) then removed = removed + 1 end
          else
            left = left + 1
          end
        end
      end
      if left == 0 then
        pcall(c.library.remove, c.library, ser.path .. "/.cover.jpg")
        pcall(c.library.remove, c.library, ser.path)
      end
      scanSeries(c)
      c.dialog:toast("Deleted " .. removed .. " chapter(s)")
      c:invalidate()
    end)
  elseif act.id == "del_ser" then
    ctx.dialog:confirm({ title = "Delete Series?", text = 'Delete "' .. ser.name .. '" (' .. ser.total .. " chapters) from SD?" }, function(c, ok)
      if not ok then return end
      local files = c.library:list(ser.path) or {}
      for _, f in ipairs(files) do
        pcall(c.library.remove, c.library, f.path or (ser.path .. "/" .. f.name))
      end
      pcall(c.library.remove, c.library, ser.path .. "/.cover.jpg")
      pcall(c.library.remove, c.library, ser.path)
      scanSeries(c)
      c.dialog:toast("Series deleted")
      c:invalidate()
    end)
  end
end

local function runChapterAct(ctx, ch, act)
  st.sheet = nil
  if not ch or not act then ctx:invalidate(); return end
  if act.id == "open" then
    ctx.library:open(ch.path)
  elseif act.id == "toggle" then
    ctx.library:mark_read(ch.path, not ch.is_read)
    if st.curSeries then scanChapters(ctx, st.curSeries) end
    scanSeries(ctx)
    ctx.dialog:toast(ch.is_read and "Marked unread" or "Marked read")
    ctx:invalidate()
  elseif act.id == "del" then
    ctx.dialog:confirm({ title = "Delete Chapter?", text = "Delete " .. ch.label .. " from SD?" }, function(c, ok)
      if not ok then return end
      c.library:remove(ch.path)
      if st.curSeries then
        scanChapters(c, st.curSeries)
        if #st.chapters == 0 then
          pcall(c.library.remove, c.library, st.curSeries.path .. "/.cover.jpg")
          pcall(c.library.remove, c.library, st.curSeries.path)
          st.view, st.curSeries = "series", nil
        end
      end
      scanSeries(c)
      c.dialog:toast("Chapter deleted")
      c:invalidate()
    end)
  end
end

function DL.draw(ctx, g, ui)
  if not st then return end
  local W, H = g:size()
  g:clear(0)

  if st.view == "series" then
    ui.hdr(g, W, "Downloads", st.freeMb .. " MB free", "Back")
    if #st.series == 0 then
      ui.empty(g, W, H, "No downloaded manga yet", "Download chapters from Search or Popular.\nSaved in /Manga/ on your SD card.")
      ui.ftr(g, W, H, "Back: Home")
    else
      local top, rh, vis = 58, 62, math.max(1, math.floor((H - 96) / 62))
      local rows = #st.series
      st.sel = math.max(1, math.min(rows, st.sel))
      local hasS = rows > vis
      local rw = W - (hasS and 36 or 28)
      local start = (st.sel > vis) and (st.sel - vis + 1) or 1
      for i = start, math.min(rows, start + vis - 1) do
        local s = st.series[i]
        local ry, on = top + (i - start) * rh, (i == st.sel)
        local col = on and 0 or 1
        ui.rr(g, 14, ry, rw, rh - 8, 8, on and 1 or 0, on and 2 or 1)
        local pTxt = s.read .. "/" .. s.total .. " read"
        local pw = ui.mw(g, pTxt, "small", 1) + 14
        ui.pill(g, 14 + rw - pw - 10, ry + 15, pTxt, s.read == s.total, on)
        local tw = math.max(60, rw - pw - 32)
        ui.tx(g, 24, ry + 7, s.name, "medium", 1, nil, col, tw)
        ui.tx(g, 24, ry + 32, s.total .. (s.total == 1 and " ch · " or " chs · ") .. fmtMb(s.bytes), "small", 0, nil, col, tw)
      end
      if hasS then ui.scroll(g, W, top, vis, rh, rows, start) end
      ui.ftr(g, W, H, "OK: Chapters · Right: Series Actions · Back: Home")
    end
  else
    local ser = st.curSeries
    ui.hdr(g, W, ser and ser.name or "Chapters", #st.chapters .. " ch", "Back")
    if #st.chapters == 0 then
      ui.empty(g, W, H, "No chapters remaining", "Press Back to return to Downloads.")
      ui.ftr(g, W, H, "Back: Series")
    else
      local top, rh, vis = 58, 56, math.max(1, math.floor((H - 96) / 56))
      local rows = #st.chapters
      st.chSel = math.max(1, math.min(rows, st.chSel))
      local hasS = rows > vis
      local rw = W - (hasS and 36 or 28)
      local start = (st.chSel > vis) and (st.chSel - vis + 1) or 1
      for i = start, math.min(rows, start + vis - 1) do
        local ch = st.chapters[i]
        local ry, on = top + (i - start) * rh, (i == st.chSel)
        local col = on and 0 or 1
        ui.rr(g, 14, ry, rw, rh - 8, 8, on and 1 or 0, on and 2 or 1)
        local pTxt = ch.is_read and "READ" or "NEW"
        local pw = ui.mw(g, pTxt, "small", 1) + 14
        ui.pill(g, 14 + rw - pw - 10, ry + 13, pTxt, ch.is_read, on)
        local tw = math.max(60, rw - pw - 32)
        ui.tx(g, 24, ry + 11, ch.label, "medium", ch.is_read and 0 or 1, nil, col, tw - 66)
        ui.tx(g, 14 + rw - pw - 18, ry + 14, fmtMb(ch.size), "small", 0, "right", col)
      end
      if hasS then ui.scroll(g, W, top, vis, rh, rows, start) end
      ui.ftr(g, W, H, "OK: Read Now · Right: Actions · Back: Series")
    end
  end

  if st.sheet then
    ui.sheetDraw(g, W, H, st.sheet.title, st.sheet.acts, st.sheetSel)
  end
end

function DL.input(ctx, ev, ui)
  if not st or type(ev) ~= "table" then return false end
  local d = ctx.device and ctx.device:display()
  local W, H = (d and d.w) or 480, (d and d.h) or 800

  if st.sheet then
    local act, newSel, close = ui.sheetInput(ev, W, H, st.sheet.acts, st.sheetSel)
    if close then st.sheet = nil; ctx:invalidate(); return true end
    if newSel then st.sheetSel = newSel; ctx:invalidate() end
    if act then
      if st.sheet.kind == "series" then runSeriesAct(ctx, st.sheet.target, act)
      else runChapterAct(ctx, st.sheet.target, act) end
    end
    return true
  end

  local function goBack()
    if st.view == "chapters" then
      st.view, st.curSeries = "series", nil
      scanSeries(ctx)
      ctx:invalidate()
    else
      local cb = st.onExit
      DL.stop()
      if cb then cb(ctx) end
    end
  end

  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then goBack() end
      return true
    end
    if ev.phase == "down" or ev.phase == "hold" or not ev.phase then
      if st.view == "series" then
        local n = #st.series
        if n == 0 then return true end
        if ev.key == "up" then st.sel = ((st.sel - 2) % n) + 1; ctx:invalidate()
        elseif ev.key == "down" then st.sel = (st.sel % n) + 1; ctx:invalidate()
        elseif ev.key == "ok" then
          local ser = st.series[st.sel]
          if ser then st.curSeries, st.view, st.chSel = ser, "chapters", 1; scanChapters(ctx, ser); ctx:invalidate() end
        elseif ev.key == "right" then
          local ser = st.series[st.sel]
          if ser then st.sheet, st.sheetSel = { kind = "series", title = ser.name, target = ser, acts = seriesActions(ser) }, 1; ctx:invalidate() end
        end
      else
        local n = #st.chapters
        if n == 0 then return true end
        if ev.key == "up" then st.chSel = ((st.chSel - 2) % n) + 1; ctx:invalidate()
        elseif ev.key == "down" then st.chSel = (st.chSel % n) + 1; ctx:invalidate()
        elseif ev.key == "left" then goBack()
        elseif ev.key == "ok" then
          local ch = st.chapters[st.chSel]
          if ch then ctx.library:open(ch.path) end
        elseif ev.key == "right" then
          local ch = st.chapters[st.chSel]
          if ch then st.sheet, st.sheetSel = { kind = "chapter", title = ch.label, target = ch, acts = chapterActions(ch) }, 1; ctx:invalidate() end
        end
      end
    end
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and (ev.phase == "up" or not ev.phase) and ev.gesture == "tap" then
    if ev.y <= 48 and ev.x >= W - 104 then goBack(); return true end
    if st.view == "series" and #st.series > 0 then
      local top, rh, vis = 58, 62, math.max(1, math.floor((H - 96) / 62))
      local start = (st.sel > vis) and (st.sel - vis + 1) or 1
      if ev.y >= top and ev.y < top + vis * rh then
        local idx = start + math.floor((ev.y - top) / rh)
        local ser = st.series[idx]
        if ser then
          st.sel = idx
          if ev.x >= W - 130 then
            st.sheet, st.sheetSel = { kind = "series", title = ser.name, target = ser, acts = seriesActions(ser) }, 1
          else
            st.curSeries, st.view, st.chSel = ser, "chapters", 1
            scanChapters(ctx, ser)
          end
          ctx:invalidate()
        end
      end
    elseif st.view == "chapters" and #st.chapters > 0 then
      local top, rh, vis = 58, 56, math.max(1, math.floor((H - 96) / 56))
      local start = (st.chSel > vis) and (st.chSel - vis + 1) or 1
      if ev.y >= top and ev.y < top + vis * rh then
        local idx = start + math.floor((ev.y - top) / rh)
        local ch = st.chapters[idx]
        if ch then
          st.chSel = idx
          if ev.x >= W - 120 then
            st.sheet, st.sheetSel = { kind = "chapter", title = ch.label, target = ch, acts = chapterActions(ch) }, 1
            ctx:invalidate()
          else
            ctx.library:open(ch.path)
          end
        end
      end
    end
  end
  return true
end

return DL

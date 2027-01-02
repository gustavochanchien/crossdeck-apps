-- lib/browse.lua: MangaDex search/popular/latest/starred & chapter browser for Neko-Lite.
local B = {}
local fl, mn, mx, sf, ts = math.floor, math.min, math.max, string.format, tostring

local sht, shSel = nil, 1
local busy, bMsg = false, ""

function B.isBusy() return busy end
function B.clearSheet() sht = nil end

function B.syncLocal(ctx, st)
  st.cLoc = {}
  if not st.curM or #st.cList == 0 then return end
  local md = require("lib/mangadex")
  local dir, byP = md.seriesDir(st.curM.title), {}
  if ctx.library and ctx.library.list then
    for _, f in ipairs(ctx.library:list(dir) or {}) do
      if not f.is_dir then byP[f.path or (dir .. "/" .. ts(f.name))] = f.is_read == true end
    end
  end
  for _, c in ipairs(st.cList) do
    local p = md.chapterPath(st.curM.title, c.chapter, c.id)
    st.cLoc[c.id] = {
      saved = byP[p] ~= nil,
      read = (byP[p] == true) or (ctx.state.read_ids[c.id] == true),
      path = p,
    }
  end
end

local function runNet(ctx, app, msg, fn)
  if busy then return end
  busy, bMsg = true, msg
  ctx:invalidate()
  local function go()
    app.unload(ctx, "lib/browse", "lib/mangadex")
    local ok, err = pcall(fn)
    busy, bMsg = false, ""
    if ctx.gc then ctx:gc() end
    if not ok then ctx.dialog:toast("Error: " .. ts(err)) end
    ctx:invalidate()
  end
  if ctx.after then ctx:after(30, go) else go() end
end

function B.loadManga(ctx, app, st, kind, q, off)
  st.prevKind = kind
  if kind == "starred" then
    st.mList = ctx.state.starred
    st.mTot = #st.mList
    st.mOff = 0
    st.lSel = 1
    app.setScreen("manga_list")
    app.unload(ctx, "lib/browse")
    ctx:invalidate()
    return
  end
  local lb = (kind == "search") and ('Searching "' .. q .. '"...')
    or (kind == "latest" and "Loading latest..." or "Loading popular...")
  runNet(ctx, app, lb, function()
    local md = require("lib/mangadex")
    local res, err = (kind == "search") and md.search(ctx, q, off) or md.popular(ctx, off, kind)
    if not res then ctx.dialog:toast(err or "MangaDex error"); return end
    st.mList, st.mTot, st.mOff, st.mQ = res.items, res.total, res.offset, q or ""
    st.lSel = 1
    app.setScreen("manga_list")
  end)
end

function B.loadChapters(ctx, app, st, m, off)
  st.curM = m
  runNet(ctx, app, "Loading chapters...", function()
    local md = require("lib/mangadex")
    local res, err = md.chapters(ctx, m.id, off, ctx.state.settings.ch_order)
    if not res then ctx.dialog:toast(err or "Failed loading chapters"); return end
    st.cList, st.cTot, st.cOff, st.cRsn = res.items, res.total, res.offset, res.reason
    B.syncLocal(ctx, st)
    st.cSel = (#st.cList > 0) and 2 or 1
    app.setScreen("chapters")
  end)
end

local function mRows(st)
  local r = {}
  for i, m in ipairs(st.mList) do r[#r + 1] = { k = "m", m = m, i = i } end
  if st.prevKind ~= "starred" then
    if st.mOff > 0 then r[#r + 1] = { k = "prev" } end
    if st.mOff + #st.mList < st.mTot then r[#r + 1] = { k = "next" } end
  end
  return r
end

local function cRows(st)
  local r = { { k = "batch" } }
  for i, c in ipairs(st.cList) do r[#r + 1] = { k = "c", c = c, i = i } end
  if st.cOff > 0 then r[#r + 1] = { k = "prev" } end
  if st.cOff + #st.cList < st.cTot then r[#r + 1] = { k = "next" } end
  return r
end

local function pickBatch(st, maxN)
  local start = (st.cSel >= 2 and st.cSel <= #st.cList + 1) and (st.cSel - 1) or 1
  local out = {}
  for i = start, #st.cList do
    local c = st.cList[i]
    if not (st.cLoc[c.id] and st.cLoc[c.id].read) then
      out[#out + 1] = c
      if maxN and #out >= maxN then break end
    end
  end
  return out
end

local function openBatch(ctx, app, st)
  local ord = ctx.state.settings.ch_order
  local starred = app.starIdx(ctx, st.curM.id) ~= nil
  sht, shSel = {
    kind = "batch",
    title = "Batch Download & Sort",
    acts = {
      { id = "b5", t = "Download Next 5 Unread", v = "5 CH" },
      { id = "b10", t = "Download Next 10 Unread", v = "10 CH" },
      { id = "ball", t = "Download All Unread (" .. #st.cList .. ")", v = "ALL" },
      { id = "ord", t = "Chapter Order", v = (ord == "asc") and "OLDEST" or "NEWEST" },
      { id = "star", t = starred and "Remove Star" or "Star Series", v = starred and "STARRED" or "STAR", hi = starred },
    },
  }, 1
  ctx:invalidate()
end

local function openCh(ctx, st, idx)
  local c = st.cList[idx]
  if not c then return end
  local inf = st.cLoc[c.id] or {}
  local acts = {}
  if inf.saved then acts[#acts + 1] = { id = "open", t = "Read Offline (.xtc)", v = "READ", hi = true } end
  acts[#acts + 1] = { id = "stream", t = "Stream Live", v = "LIVE" }
  acts[#acts + 1] = { id = "dl", t = inf.saved and "Re-download (.xtc)" or "Download (.xtc)", v = "SAVE" }
  acts[#acts + 1] = { id = "read", t = inf.read and "Mark Unread" or "Mark Read", v = inf.read and "NEW" or "READ" }
  local lb = (c.chapter and #c.chapter > 0) and ("Ch. " .. c.chapter) or "Oneshot"
  sht, shSel = { kind = "ch", title = lb, idx = idx, acts = acts }, 1
  ctx:invalidate()
end

local function runSheet(ctx, app, st, a)
  local sh = sht
  sht = nil
  if not sh or not a then ctx:invalidate(); return end
  if sh.kind == "batch" then
    if a.id == "b5" then app.startDl(ctx, pickBatch(st, 5))
    elseif a.id == "b10" then app.startDl(ctx, pickBatch(st, 10))
    elseif a.id == "ball" then app.startDl(ctx, pickBatch(st, nil))
    elseif a.id == "ord" then
      ctx.state.settings.ch_order = (ctx.state.settings.ch_order == "asc") and "desc" or "asc"
      app.saveSt(ctx)
      B.loadChapters(ctx, app, st, st.curM, 0)
    elseif a.id == "star" then app.togStar(ctx, st.curM) end
  else
    local c = st.cList[sh.idx]
    local inf = c and st.cLoc[c.id] or {}
    if not c then ctx:invalidate(); return end
    if a.id == "open" and inf.path then
      ctx.library:open(inf.path)
    elseif a.id == "stream" then
      app.startStrm(ctx, sh.idx)
    elseif a.id == "dl" then
      app.startDl(ctx, { c })
    elseif a.id == "read" then
      local nv = not inf.read
      app.markId(ctx, c.id, nv)
      if ctx.library and ctx.library.mark_read and inf.path then
        pcall(ctx.library.mark_read, ctx.library, inf.path, nv)
      end
      B.syncLocal(ctx, st)
      ctx.dialog:toast(nv and "Marked read" or "Marked unread")
      ctx:invalidate()
    end
  end
end

function B.draw(ctx, g, ui, app, st, scr)
  local W, H = g:size()
  g:clear(0)
  if scr == "manga_list" then
    local tt = { search = "Search: " .. st.mQ, popular = "Popular Manga", latest = "Latest Readable", starred = "Starred Series" }
    local bg = (st.prevKind == "starred") and (#st.mList .. " saved")
      or (st.mTot > 0 and sf("%d-%d/%d", st.mOff + 1, st.mOff + #st.mList, st.mTot) or "0")
    ui.hdr(g, W, tt[st.prevKind] or "Manga", bg, "Back")
    local rows = mRows(st)
    if #rows == 0 then
      ui.empty(g, W, H, st.prevKind == "starred" and "No starred series" or "No manga found",
        st.prevKind == "starred" and "Press Right on any manga to star it." or "Try another search query.")
    else
      st.lSel = ui.drawList(g, W, H, rows, st.lSel, 58, 62, function(r, y, rw, bh, on)
        ui.rr(g, 14, y, rw, bh, 8, on and 1 or 0, 1, on and "light_gray" or 1)
        if r.k == "m" then
          local m = r.m
          local starred = app.starIdx(ctx, m.id) ~= nil
          local pt = starred and "STAR" or ">"
          local pw = ui.mw(g, pt, "small", 1) + 14
          ui.pill(g, 14 + rw - pw - 10, y + 15, pt, starred, false)
          local tw = mx(60, rw - pw - 32)
          ui.tx(g, 24, y + 7, m.title, "medium", 1, nil, 1, tw)
          local sub = (m.year and m.year > 0 and (ts(m.year) .. " · ") or "") .. ((m.status and #m.status > 0) and m.status or "manga")
          ui.tx(g, 24, y + 32, sub, "small", 0, nil, 1, tw)
        else
          ui.tx(g, 14 + rw / 2, y + 14, r.k == "prev" and "< Previous 10" or "Next 10 >", "medium", 1, "center", 1)
        end
      end)
    end
    ui.ftr(g, W, H, "OK: Chapters · Right: Star/Unstar · Back: Home")
  else
    local bg = (st.cTot > 0) and sf("%d-%d/%d", st.cOff + 1, st.cOff + #st.cList, st.cTot) or "0 ch"
    ui.hdr(g, W, st.curM and st.curM.title or "Chapters", bg, "Back")
    if #st.cList == 0 then
      ui.empty(g, W, H, "No Direct Chapters",
        (st.cRsn == "external_only") and "English chapters are hosted externally\n(not directly readable on MangaDex)."
          or "No readable English chapters found.")
    else
      st.cSel = ui.drawList(g, W, H, cRows(st), st.cSel, 58, 56, function(r, y, rw, bh, on)
        if on then
          ui.rr(g, 14, y, rw, bh, 8, 1, 1, "light_gray")
        else
          ui.rr(g, 14, y, rw, bh, 8, 0, (r.k == "batch") and 2 or 1, 1)
        end
        if r.k == "batch" then
          ui.tx(g, 24, y + 12, "Batch Download / Sort / Star", "medium", 1, nil, 1, rw - 96)
          ui.pill(g, 14 + rw - ui.mw(g, "MENU", "small", 1) - 24, y + 13, "MENU", false, false)
        elseif r.k == "c" then
          local c, inf = r.c, st.cLoc[r.c.id] or {}
          local pt = inf.read and "READ" or (inf.saved and "SAVED" or (c.pages .. "p"))
          local pw = ui.mw(g, pt, "small", 1) + 14
          ui.pill(g, 14 + rw - pw - 10, y + 13, pt, inf.read or inf.saved, false)
          local lb = (c.chapter and #c.chapter > 0) and ("Ch. " .. c.chapter) or "Oneshot"
          if c.title and #c.title > 0 then lb = lb .. " · " .. c.title end
          ui.tx(g, 24, y + 12, lb, "medium", (on or not inf.read) and 1 or 0, nil, 1, mx(60, rw - pw - 32))
        else
          ui.tx(g, 14 + rw / 2, y + 12, r.k == "prev" and "< Previous 15" or "Next 15 >", "medium", 1, "center", 1)
        end
      end)
    end
    ui.ftr(g, W, H, "OK: Read/Stream/Save · Right: Star · Back")
  end

  if sht then ui.sheetDraw(g, W, H, sht.title, sht.acts, shSel) end
  if busy then ui.busy(g, W, H, bMsg) end
end

local function actM(ctx, app, st, r)
  if r.k == "m" then B.loadChapters(ctx, app, st, r.m, 0)
  elseif r.k == "prev" then B.loadManga(ctx, app, st, st.prevKind, st.mQ, mx(0, st.mOff - 10))
  elseif r.k == "next" then B.loadManga(ctx, app, st, st.prevKind, st.mQ, st.mOff + 10) end
end

local function actC(ctx, app, st, r)
  if r.k == "batch" then openBatch(ctx, app, st)
  elseif r.k == "c" then openCh(ctx, st, r.i)
  elseif r.k == "prev" then B.loadChapters(ctx, app, st, st.curM, mx(0, st.cOff - 15))
  elseif r.k == "next" then B.loadChapters(ctx, app, st, st.curM, st.cOff + 15) end
end

function B.input(ctx, ev, ui, app, st, scr, W, H)
  if busy then return true end
  if sht then
    local a, ns, cl = ui.sheetInput(ev, W, H, sht.acts, shSel)
    if cl then sht = nil; ctx:invalidate(); return true end
    if ns then shSel = ns; ctx:invalidate() end
    if a then runSheet(ctx, app, st, a) end
    return true
  end

  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then app.goBack(ctx) end
      return true
    end
    if ev.phase == "down" or ev.phase == "hold" or not ev.phase then
      if scr == "manga_list" then
        local rows = mRows(st); if #rows == 0 then return true end
        if ev.key == "up" then st.lSel = ((st.lSel - 2) % #rows) + 1; ctx:invalidate()
        elseif ev.key == "down" then st.lSel = (st.lSel % #rows) + 1; ctx:invalidate()
        elseif ev.key == "right" and rows[st.lSel] and rows[st.lSel].k == "m" then app.togStar(ctx, rows[st.lSel].m)
        elseif ev.key == "ok" and rows[st.lSel] then actM(ctx, app, st, rows[st.lSel]) end
      else
        if ev.key == "right" and st.curM then app.togStar(ctx, st.curM); return true end
        if #st.cList == 0 then return true end
        local rows = cRows(st)
        if ev.key == "up" then st.cSel = ((st.cSel - 2) % #rows) + 1; ctx:invalidate()
        elseif ev.key == "down" then st.cSel = (st.cSel % #rows) + 1; ctx:invalidate()
        elseif ev.key == "ok" and rows[st.cSel] then actC(ctx, app, st, rows[st.cSel]) end
      end
    end
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and (ev.phase == "up" or not ev.phase) and ev.gesture == "tap" then
    if ev.y <= 48 and ev.x >= W - 104 then app.goBack(ctx); return true end
    if scr == "manga_list" then
      local idx, r = ui.hitList(ev, H, mRows(st), st.lSel, 58, 62)
      if r then
        st.lSel = idx
        if r.k == "m" and ev.x >= W - 96 then app.togStar(ctx, r.m) else actM(ctx, app, st, r) end
      end
    elseif #st.cList > 0 then
      local idx, r = ui.hitList(ev, H, cRows(st), st.cSel, 58, 56)
      if r then st.cSel = idx; actC(ctx, app, st, r) end
    end
  end
  return true
end

return B

-- lib/stream.lua: Live Streaming Manga Reader for CrossDeck Neko-Lite.
local S = {}

local IMG_TMP = "tmp/stream_page.img"
local BMP_TMP = "tmp/stream_page.bmp"
local STICKY_FB_LIMIT = 2

local st = nil
local timer = nil

local function cancelTimer()
  if timer and timer.cancel then pcall(timer.cancel, timer) end
  timer = nil
end

local function sched(ctx, ms, fn)
  cancelTimer()
  if ctx.after then
    timer = ctx:after(ms, function()
      timer = nil
      fn()
    end)
  else
    fn()
  end
end

local function curChapter()
  return st and st.chapters[st.chIdx] or nil
end

local function nextChapterIdx()
  if not st then return nil end
  local cur = curChapter()
  if not cur then return nil end
  local step = (st.order == "asc") and 1 or -1
  local i = st.chIdx + step
  while i >= 1 and i <= #st.chapters do
    local c = st.chapters[i]
    if c and (c.chapter == "" or c.chapter ~= cur.chapter) then
      return i
    end
    i = i + step
  end
  return nil
end

local function fetchPage(ctx)
  if not st or not st.atHome then return end
  local md = require("lib/mangadex")
  local idx = st.pageIdx
  st.loading = true
  st.err = nil
  st.ready = false
  ctx:invalidate()

  sched(ctx, 20, function()
    if not st or not st.atHome then return end
    local ds = st.dataSaver or (st.stickyFb >= STICKY_FB_LIMIT)
    local primary = md.pageUrl(st.atHome, idx, ds)
    local fallback = md.fallbackUrl(st.atHome, idx, ds)
    if not primary then
      st.loading, st.err = false, "Invalid page URL"
      ctx:invalidate()
      return
    end

    local res = ctx.net:download({
      url = primary,
      dest = IMG_TMP,
      headers = md.IMG_HEADERS,
      timeout_ms = 25000,
    })
    if res and res.cancelled then
      st.loading, st.err = false, "Cancelled"
      ctx:invalidate()
      return
    end

    local okDl = res and res.ok == true
    local probe = okDl and ctx.library:probe_image(IMG_TMP) or nil
    local needFb = (not okDl) or (not probe) or (not probe.ok) or (not probe.decodable) or (not ds and (probe.full_res == false or probe.oversized))

    if needFb and fallback then
      local fb = ctx.net:download({
        url = fallback,
        dest = IMG_TMP,
        headers = md.IMG_HEADERS,
        timeout_ms = 25000,
      })
      if fb and fb.cancelled then
        st.loading, st.err = false, "Cancelled"
        ctx:invalidate()
        return
      end
      if fb and fb.ok then
        local fp = ctx.library:probe_image(IMG_TMP)
        if fp and fp.ok and fp.decodable then
          okDl, probe = true, fp
          if not ds then st.stickyFb = st.stickyFb + 1 end
        end
      end
    elseif okDl and probe and probe.ok and probe.decodable then
      if not ds then st.stickyFb = 0 end
    end

    if not okDl or not probe or not probe.ok or not probe.decodable then
      st.loading, st.err = false, (res and res.error) or "Failed loading page"
      ctx:invalidate()
      return
    end

    local d = ctx.device and ctx.device:display()
    local mw = (d and d.w) or st.screenW or 480
    local mh = (d and d.h) or st.screenH or 800
    local convOk = ctx.library:convert_page_bmp(IMG_TMP, BMP_TMP, mw, mh)
    if ctx.gc then ctx:gc() end
    if not convOk then
      st.loading, st.err = false, "Failed converting page"
      ctx:invalidate()
      return
    end

    st.loading = false
    st.ready = true
    st.err = nil
    ctx:invalidate()
  end)
end

local function startChapter(ctx)
  if not st then return end
  local ch = curChapter()
  if not ch then return end
  local md = require("lib/mangadex")
  st.atHome = nil
  st.atEnd = false
  st.ready = false
  st.loading = true
  st.err = nil
  st.pageIdx = 1
  st.totalPages = ch.pages or 0
  st.stickyFb = 0
  ctx:invalidate()

  sched(ctx, 25, function()
    if not st then return end
    local ah, err = md.atHome(ctx, ch.id)
    if not ah then
      st.loading, st.err = false, err or "Failed connecting to page server"
      ctx:invalidate()
      return
    end
    st.atHome = ah
    st.totalPages = md.pageCount(ah, st.dataSaver)
    if st.totalPages == 0 then
      st.loading, st.err = false, "Chapter has no pages"
      ctx:invalidate()
      return
    end
    fetchPage(ctx)
  end)
end

local function markCurrentRead(ctx)
  if not st then return end
  local ch = curChapter()
  if not ch then return end
  local md = require("lib/mangadex")
  local localPath = md.chapterPath(st.manga.title, ch.chapter, ch.id)
  if ctx.library and ctx.library.mark_read then
    pcall(ctx.library.mark_read, ctx.library, localPath, true)
  end
  if st.onMarkRead then st.onMarkRead(ctx, ch.id, localPath) end
end

local function exitStream(ctx)
  local cb = st and st.onExit
  S.stop(ctx)
  if cb then cb(ctx) end
end

function S.open(ctx, opts)
  cancelTimer()
  st = {
    manga = opts.manga,
    chapters = opts.chapters or {},
    chIdx = opts.index or 1,
    order = opts.order or "desc",
    dataSaver = opts.settings and opts.settings.data_saver == true or false,
    hdXtc = not (opts.settings and opts.settings.hd_xtc == false),
    screenW = opts.screenW or 480,
    screenH = opts.screenH or 800,
    atHome = nil,
    pageIdx = 1,
    totalPages = 0,
    stickyFb = 0,
    showHud = true,
    atEnd = false,
    endSel = 1,
    loading = true,
    ready = false,
    err = nil,
    onMarkRead = opts.onMarkRead,
    onExit = opts.onExit,
  }
  startChapter(ctx)
end

function S.stop(ctx)
  cancelTimer()
  if ctx and ctx.library and ctx.library.remove then
    pcall(ctx.library.remove, ctx.library, IMG_TMP)
    pcall(ctx.library.remove, ctx.library, BMP_TMP)
  end
  st = nil
end

function S.isActive()
  return st ~= nil
end

local function endActions()
  local nxt = nextChapterIdx()
  local acts = {}
  if nxt then
    local md = require("lib/mangadex")
    acts[#acts + 1] = { id = "next", t = "Mark Read & Next (" .. md.chapterLabel(st.chapters[nxt]) .. ")", v = "NEXT", nxt = nxt }
  end
  acts[#acts + 1] = { id = "mark_back", t = "Mark Read & Back", v = "READ" }
  acts[#acts + 1] = { id = "back", t = "Back to Chapters", v = "BACK" }
  return acts
end

local function runEndAction(ctx, a)
  if not a then return end
  if a.id == "next" and a.nxt then
    markCurrentRead(ctx)
    local nxtCh = st.chapters[a.nxt]
    local md = require("lib/mangadex")
    local localPath = md.chapterPath(st.manga.title, nxtCh.chapter, nxtCh.id)
    local minW = ((not st.dataSaver) and st.hdXtc) and (st.screenW * 2) or st.screenW
    if ctx.library and ctx.library.xtc_complete and ctx.library:xtc_complete(localPath, nxtCh.pages or 1, minW) then
      exitStream(ctx)
      ctx.library:open(localPath)
      return
    end
    st.chIdx = a.nxt
    st.endSel = 1
    startChapter(ctx)
  elseif a.id == "mark_back" then
    markCurrentRead(ctx)
    ctx.dialog:toast("Marked read")
    exitStream(ctx)
  else
    exitStream(ctx)
  end
end

local function nextPage(ctx)
  if not st or st.loading then return end
  if st.pageIdx < st.totalPages then
    st.pageIdx = st.pageIdx + 1
    fetchPage(ctx)
  else
    st.atEnd = true
    st.endSel = 1
    ctx:invalidate()
  end
end

local function prevPage(ctx)
  if not st or st.loading then return end
  if st.atEnd then
    st.atEnd = false
    ctx:invalidate()
  elseif st.pageIdx > 1 then
    st.pageIdx = st.pageIdx - 1
    fetchPage(ctx)
  end
end

function S.draw(ctx, g, ui)
  if not st then return end
  local W, H = g:size()
  st.screenW, st.screenH = W, H
  local ch = curChapter()
  local md = require("lib/mangadex")
  local chLbl = md.chapterLabel(ch)

  if st.atEnd then
    g:clear(0)
    ui.hdr(g, W, "Chapter Complete", chLbl, "Back")
    local bx, by, bw = 20, 74, W - 40
    ui.rr(g, bx, by, bw, 118, 10, 0, 2)
    ui.tx(g, bx + 16, by + 16, "End of " .. chLbl, "large", 1, nil, 1, bw - 32)
    ui.tx(g, bx + 16, by + 56, st.manga.title or "", "medium", 0, nil, 1, bw - 32)
    ui.tx(g, bx + 16, by + 84, tostring(st.totalPages) .. " pages streamed", "small", 0, nil, 1, bw - 32)

    local acts = endActions()
    st.endSel = math.max(1, math.min(#acts, st.endSel))
    for i, a in ipairs(acts) do
      local y, on = by + 142 + (i - 1) * 60, (i == st.endSel)
      ui.rr(g, bx, y, bw, 50, 8, on and 1 or 0, 1, on and "light_gray" or 1)
      if on then ui.rr(g, bx, y, bw, 50, 8, 0, 1, 1) end
      local pw = ui.mw(g, a.v, "small", 1) + 14
      ui.pill(g, bx + bw - pw - 12, y + 14, a.v, false, false)
      ui.tx(g, bx + 16, y + 13, a.t, "medium", 1, nil, 1, bw - pw - 36)
    end
    ui.ftr(g, W, H, "OK: Select · Left: Last Page · Back: Chapters")
    return
  end

  g:clear(0)
  if st.ready then
    g:image_file(BMP_TMP, 0, 0, W, H)
  end

  if st.loading or st.err then
    local bw, bh = W - 64, 128
    local bx, by = math.floor((W - bw) / 2), math.floor((H - bh) / 2)
    ui.rr(g, bx, by, bw, bh, 12, 1, 1, 0)
    ui.rr(g, bx, by, bw, bh, 12, 0, 2, 1)
    if st.loading then
      ui.tx(g, W / 2, by + 26, "Loading " .. chLbl, "medium", 1, "center", 1, bw - 24)
      local sub = (st.totalPages > 0) and string.format("Page %d / %d...", st.pageIdx, st.totalPages) or "Connecting to page server..."
      ui.tx(g, W / 2, by + 62, sub, "small", 0, "center", 1, bw - 24)
      ui.tx(g, W / 2, by + 92, "Back: Cancel", "small", 0, "center", 1, bw - 24)
    else
      ui.tx(g, W / 2, by + 22, "Stream Error", "medium", 1, "center", 1, bw - 24)
      ui.tx(g, W / 2, by + 54, st.err or "Error", "small", 0, "center", 1, bw - 24)
      ui.tx(g, W / 2, by + 88, "OK: Retry · Back: Chapters", "small", 1, "center", 1, bw - 24)
    end
  end

  if st.showHud and st.totalPages > 0 and not st.loading then
    local txt = string.format("%s · %d/%d", chLbl, st.pageIdx, st.totalPages)
    local pw = ui.mw(g, txt, "small", 1) + 22
    local px = math.floor((W - pw) / 2)
    local py = H - 32
    ui.rr(g, px, py, pw, 24, 10, 1, 1, 0)
    ui.rr(g, px, py, pw, 24, 10, 0, 2, 1)
    ui.tx(g, px + 11, py + 2, txt, "small", 1, nil, 1)
  end
end

function S.input(ctx, ev, ui)
  if not st or type(ev) ~= "table" then return false end
  local W, H = st.screenW or 480, st.screenH or 800

  if st.atEnd then
    local acts = endActions()
    if ev.type == "key" then
      if ev.key == "back" then
        if ev.phase == "up" or not ev.phase then exitStream(ctx) end
        return true
      end
      if ev.phase == "down" or ev.phase == "hold" or not ev.phase then
        if ev.key == "up" then st.endSel = ((st.endSel - 2) % #acts) + 1; ctx:invalidate()
        elseif ev.key == "down" then st.endSel = (st.endSel % #acts) + 1; ctx:invalidate()
        elseif ev.key == "left" then prevPage(ctx)
        elseif ev.key == "ok" then runEndAction(ctx, acts[st.endSel]) end
      end
      return true
    elseif (ev.type == "pointer" or ev.type == "touch") and (ev.phase == "up" or not ev.phase) and ev.gesture == "tap" then
      if ev.y <= 48 and ev.x >= W - 104 then exitStream(ctx); return true end
      for i, a in ipairs(acts) do
        local y = 74 + 142 + (i - 1) * 60
        if ev.y >= y and ev.y <= y + 52 then st.endSel = i; runEndAction(ctx, a); return true end
      end
    end
    return true
  end

  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then exitStream(ctx) end
      return true
    end
    if ev.phase == "down" or ev.phase == "hold" or not ev.phase then
      if st.err then
        if ev.key == "ok" then
          if st.atHome then fetchPage(ctx) else startChapter(ctx) end
        end
        return true
      end
      if ev.key == "right" or ev.key == "down" then nextPage(ctx)
      elseif ev.key == "left" or ev.key == "up" then prevPage(ctx)
      elseif ev.key == "ok" then st.showHud = not st.showHud; ctx:invalidate() end
    end
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and (ev.phase == "up" or not ev.phase) then
    if ev.gesture == "swipe_left" or ev.gesture == "swipe_up" then nextPage(ctx); return true
    elseif ev.gesture == "swipe_right" or ev.gesture == "swipe_down" then prevPage(ctx); return true
    elseif ev.gesture == "tap" then
      if st.err then
        if st.atHome then fetchPage(ctx) else startChapter(ctx) end
        return true
      end
      if ev.x < W * 0.30 then prevPage(ctx)
      elseif ev.x > W * 0.70 or ev.y > H * 0.75 then nextPage(ctx)
      else st.showHud = not st.showHud; ctx:invalidate() end
      return true
    end
  end
  return true
end

return S

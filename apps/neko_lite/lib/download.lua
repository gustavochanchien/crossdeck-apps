-- lib/download.lua: Single & batch chapter .xtc downloader for Neko-Lite.
local D = {}

local MIN_FREE_MB = 20
local BATCH_DELAY_MS = 1600
local STICKY_FB_LIMIT = 2

local S = nil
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

local function cleanupFiles(ctx, list)
  if not ctx.library or not ctx.library.remove then return end
  for _, p in ipairs(list or {}) do
    pcall(ctx.library.remove, ctx.library, p)
  end
end

local function meetsCompleteness(got, expected)
  if expected <= 0 or got <= 0 then return false end
  if expected <= 2 then return got == expected end
  local minReq = math.max(2, math.floor((expected * 8 + 9) / 10))
  return got >= minReq
end

local function finish(ctx, statusText)
  if not S then return end
  S.running = false
  S.done = true
  S.status = statusText or "Done"
  if S.tmpFiles then
    cleanupFiles(ctx, S.tmpFiles)
    S.tmpFiles = {}
  end
  if ctx.gc then ctx:gc() end
  ctx:invalidate()
end

local function downloadPage(ctx, md, idx)
  local ds = S.dataSaver or (S.stickyFb >= STICKY_FB_LIMIT)
  local primary = md.pageUrl(S.atHome, idx, ds)
  local fallback = md.fallbackUrl(S.atHome, idx, ds)
  if not primary then return nil, "Invalid page URL" end

  local dest = string.format("tmp/p%03d.img", idx)
  local res = ctx.net:download({
    url = primary,
    dest = dest,
    headers = md.IMG_HEADERS,
    timeout_ms = 25000,
  })
  if res and res.cancelled then return nil, "cancelled" end
  local pOk = res and res.ok == true
  local probe = pOk and ctx.library:probe_image(dest) or nil
  if pOk and probe and probe.ok and probe.decodable and (ds or (probe.full_res ~= false and not probe.oversized)) then
    if not ds then S.stickyFb = 0 end
    S.bytes = S.bytes + (tonumber(res.bytes) or 0)
    return dest
  end

  if fallback then
    local fbDest = (pOk and probe and probe.decodable) and string.format("tmp/p%03d_fb.img", idx) or dest
    local fbRes = ctx.net:download({
      url = fallback,
      dest = fbDest,
      headers = md.IMG_HEADERS,
      timeout_ms = 25000,
    })
    if fbRes and fbRes.cancelled then return nil, "cancelled" end
    if fbRes and fbRes.ok then
      local fbProbe = ctx.library:probe_image(fbDest)
      if fbProbe and fbProbe.ok and fbProbe.decodable and not fbProbe.oversized then
        if not ds then S.stickyFb = S.stickyFb + 1 end
        S.bytes = S.bytes + (tonumber(fbRes.bytes) or 0)
        if fbDest ~= dest and ctx.library.remove then pcall(ctx.library.remove, ctx.library, dest) end
        return fbDest
      elseif fbDest ~= dest and ctx.library.remove then
        pcall(ctx.library.remove, ctx.library, fbDest)
      end
    end
  end

  if pOk and probe and probe.ok and probe.decodable then
    S.stickyFb = 0
    S.bytes = S.bytes + (tonumber(res.bytes) or 0)
    return dest
  end
  if ctx.library.remove then pcall(ctx.library.remove, ctx.library, dest) end
  return nil, (res and res.error) or "Page download failed"
end

local stepChapter

local function packChapter(ctx, md)
  if not S or S.cancelled then finish(ctx, "Cancelled"); return end
  local ch = S.chapters[S.chIdx]
  if not meetsCompleteness(#S.pagePaths, S.pageTotal) then
    cleanupFiles(ctx, S.tmpFiles)
    S.tmpFiles = {}
    S.failed = S.failed + 1
    S.lastErr = string.format("Incomplete chapter (%d/%d pages)", #S.pagePaths, S.pageTotal)
    if #S.chapters == 1 then finish(ctx, S.lastErr); return end
    S.chIdx = S.chIdx + 1
    sched(ctx, BATCH_DELAY_MS, function() stepChapter(ctx, md) end)
    return
  end

  S.status = "Packing .xtc (" .. #S.pagePaths .. " pages)..."
  ctx:invalidate()

  sched(ctx, 20, function()
    if not S or S.cancelled then finish(ctx, "Cancelled"); return end
    local chTitle = S.manga.title .. " - " .. md.chapterLabel(ch)
    if ch.title and #ch.title > 0 then chTitle = chTitle .. ": " .. ch.title end
    local hd = (not S.dataSaver) and (S.hdXtc ~= false)
    local out = ctx.library:build_xtc({
      pages = S.pagePaths,
      output = S.outPath,
      title = chTitle,
      author = "MangaDex / Neko-Lite",
      hd = hd,
    })
    cleanupFiles(ctx, S.tmpFiles)
    S.tmpFiles = {}
    S.pagePaths = {}
    S.atHome = nil
    if ctx.gc then ctx:gc() end

    if out and out.cancelled then
      finish(ctx, "Cancelled")
      return
    end
    if out and out.ok then
      S.saved = S.saved + 1
      S.lastSavedPath = out.path or S.outPath
      S.lastSavedLabel = md.chapterLabel(ch)
    else
      S.failed = S.failed + 1
      S.lastErr = (out and out.error) or "XTC build failed"
    end

    if S.chIdx >= #S.chapters then
      if #S.chapters == 1 then
        finish(ctx, S.saved > 0 and ("Saved " .. S.lastSavedLabel) or (S.lastErr or "Download failed"))
      else
        finish(ctx, string.format("Done: %d saved, %d skipped, %d failed", S.saved, S.skipped, S.failed))
      end
      return
    end

    S.chIdx = S.chIdx + 1
    S.status = "Rate-limit pause before next chapter..."
    ctx:invalidate()
    sched(ctx, BATCH_DELAY_MS, function() stepChapter(ctx, md) end)
  end)
end

local function stepPage(ctx, md)
  if not S or S.cancelled then finish(ctx, "Cancelled"); return end
  if S.pageIdx > S.pageTotal then
    packChapter(ctx, md)
    return
  end

  local idx = S.pageIdx
  local ch = S.chapters[S.chIdx]
  S.status = string.format("%s · Page %d/%d", md.chapterLabel(ch), idx, S.pageTotal)
  ctx:invalidate()

  sched(ctx, 15, function()
    if not S or S.cancelled then finish(ctx, "Cancelled"); return end
    local path, err = downloadPage(ctx, md, idx)
    if err == "cancelled" then finish(ctx, "Cancelled"); return end
    if path then
      S.pagePaths[#S.pagePaths + 1] = path
      S.tmpFiles[#S.tmpFiles + 1] = path
    else
      S.pageFails = S.pageFails + 1
      S.lastErr = err or "Page failed"
    end
    S.pageIdx = idx + 1
    -- Abort chapter early if >25% of pages already failed
    if S.pageTotal >= 4 and S.pageFails > math.max(2, math.floor(S.pageTotal * 0.25)) then
      packChapter(ctx, md)
      return
    end
    stepPage(ctx, md)
  end)
end

stepChapter = function(ctx, md)
  if not S or S.cancelled then finish(ctx, "Cancelled"); return end
  if S.chIdx > #S.chapters then
    finish(ctx, string.format("Done: %d saved, %d skipped, %d failed", S.saved, S.skipped, S.failed))
    return
  end

  local ch = S.chapters[S.chIdx]
  local freeMb = ctx.library.free_mb and tonumber(ctx.library:free_mb()) or 999
  if freeMb < MIN_FREE_MB then
    S.lastErr = string.format("Low SD space (%d MB free, need >=%d MB)", math.floor(freeMb), MIN_FREE_MB)
    finish(ctx, S.lastErr)
    return
  end

  local seriesDir = md.seriesDir(S.manga.title)
  local outPath = md.chapterPath(S.manga.title, ch.chapter, ch.id)
  local hd = (not S.dataSaver) and (S.hdXtc ~= false)
  local minW = hd and (S.screenW * 2) or S.screenW

  if ctx.library.xtc_complete and ctx.library:xtc_complete(outPath, ch.pages or 1, minW) then
    S.skipped = S.skipped + 1
    if not S.lastSavedPath then
      S.lastSavedPath = outPath
      S.lastSavedLabel = md.chapterLabel(ch)
    end
    if #S.chapters == 1 then
      finish(ctx, md.chapterLabel(ch) .. " already downloaded")
      return
    end
    S.chIdx = S.chIdx + 1
    S.status = "Skipped " .. md.chapterLabel(ch) .. " (already saved)"
    ctx:invalidate()
    sched(ctx, 20, function() stepChapter(ctx, md) end)
    return
  end

  if ctx.library.mkdir then
    pcall(ctx.library.mkdir, ctx.library, "/Manga")
    pcall(ctx.library.mkdir, ctx.library, seriesDir)
  end

  S.outPath = outPath
  S.status = "Connecting to page server for " .. md.chapterLabel(ch) .. "..."
  ctx:invalidate()

  sched(ctx, 20, function()
    if not S or S.cancelled then finish(ctx, "Cancelled"); return end
    local ah, err = md.atHome(ctx, ch.id)
    if not ah then
      S.failed = S.failed + 1
      S.lastErr = err or "Page server failed"
      if #S.chapters == 1 then finish(ctx, S.lastErr); return end
      S.chIdx = S.chIdx + 1
      sched(ctx, BATCH_DELAY_MS, function() stepChapter(ctx, md) end)
      return
    end
    S.atHome = ah
    S.pageIdx = 1
    S.pageTotal = md.pageCount(ah, S.dataSaver)
    S.pagePaths = {}
    S.tmpFiles = {}
    S.pageFails = 0
    S.stickyFb = 0
    if S.pageTotal == 0 then
      S.failed = S.failed + 1
      S.lastErr = "No streamable pages"
      if #S.chapters == 1 then finish(ctx, S.lastErr); return end
      S.chIdx = S.chIdx + 1
      sched(ctx, BATCH_DELAY_MS, function() stepChapter(ctx, md) end)
      return
    end
    stepPage(ctx, md)
  end)
end

function D.start(ctx, opts)
  cancelTimer()
  local md = require("lib/mangadex")
  S = {
    manga = opts.manga,
    chapters = opts.chapters or {},
    chIdx = 1,
    pageIdx = 0,
    pageTotal = 0,
    pagePaths = {},
    tmpFiles = {},
    pageFails = 0,
    stickyFb = 0,
    saved = 0,
    skipped = 0,
    failed = 0,
    bytes = 0,
    dataSaver = opts.settings and opts.settings.data_saver == true or false,
    hdXtc = not (opts.settings and opts.settings.hd_xtc == false),
    screenW = opts.screenW or 480,
    running = true,
    done = false,
    cancelled = false,
    status = "Preparing download...",
    lastSavedPath = nil,
    lastSavedLabel = nil,
    lastErr = nil,
    sel = 1,
    onDone = opts.onDone,
  }
  if #S.chapters == 0 then
    finish(ctx, "No chapters selected")
    return
  end
  ctx:invalidate()
  sched(ctx, 25, function() stepChapter(ctx, md) end)
end

function D.stop()
  cancelTimer()
  if S then S.cancelled = true end
  S = nil
end

function D.isActive()
  return S ~= nil
end

function D.draw(ctx, g, ui)
  if not S then return end
  local W, H = g:size()
  g:clear(0)
  local badge = S.done and (S.saved > 0 and "SAVED" or "DONE") or string.format("%d/%d", math.min(S.chIdx, #S.chapters), #S.chapters)
  ui.hdr(g, W, "Downloading .xtc", badge, S.done and "Back" or "Cancel")

  local cx, cy, cw = 18, 66, W - 36
  ui.rr(g, cx, cy, cw, 206, 10, 0, 2)
  ui.tx(g, cx + 14, cy + 14, S.manga.title or "Manga", "medium", 1, nil, 1, cw - 28)
  local modeLbl = S.dataSaver and "Data Saver (SD .xtc)" or (S.hdXtc and "HD 2x .xtc" or "Standard .xtc")
  ui.tx(g, cx + 14, cy + 44, modeLbl .. " · " .. string.format("%.1f MB", S.bytes / 1048576), "small", 0, nil, 1, cw - 28)

  -- Progress bar
  local barY = cy + 78
  ui.rr(g, cx + 14, barY, cw - 28, 16, 6, 0, 1)
  local frac = 0
  if S.done then
    frac = (S.saved + S.skipped > 0) and 1 or 0
  elseif S.pageTotal > 0 then
    local chFrac = math.max(0, (S.pageIdx - 1) / S.pageTotal)
    frac = ((S.chIdx - 1) + chFrac) / math.max(1, #S.chapters)
  end
  if frac > 0 then
    ui.rr(g, cx + 14, barY, math.max(12, math.floor((cw - 28) * math.min(1, frac))), 16, 6, 1)
  end

  ui.tx(g, cx + 14, barY + 28, S.status or "", "small", 1, nil, 1, cw - 28)
  local stats = string.format("Saved: %d   Skipped: %d   Failed: %d", S.saved, S.skipped, S.failed)
  ui.tx(g, cx + 14, barY + 56, stats, "small", 0, nil, 1, cw - 28)
  if S.lastErr and #S.lastErr > 0 then
    ui.tx(g, cx + 14, barY + 82, "Note: " .. S.lastErr, "small", 0, nil, 1, cw - 28)
  end

  local ay = cy + 228
  if S.done then
    local btns = {}
    if S.lastSavedPath then
      btns[#btns + 1] = { id = "read", t = "Read Now (" .. (S.lastSavedLabel or ".xtc") .. ")", v = "OPEN" }
    end
    btns[#btns + 1] = { id = "back", t = "Back to Chapters", v = "BACK" }
    S.sel = math.max(1, math.min(#btns, S.sel))
    for i, b in ipairs(btns) do
      local y, on = ay + (i - 1) * 60, (i == S.sel)
      ui.rr(g, cx, y, cw, 50, 8, on and 1 or 0, 1, on and "light_gray" or 1)
      if on then ui.rr(g, cx, y, cw, 50, 8, 0, 1, 1) end
      ui.tx(g, cx + 16, y + 13, b.t, "medium", 1, nil, 1, cw - 96)
      ui.pill(g, cx + cw - ui.mw(g, b.v, "small", 1) - 26, y + 14, b.v, false, false)
    end
    ui.ftr(g, W, H, "OK: Select · Back: Chapters")
  else
    ui.rr(g, cx, ay, cw, 50, 8, 1, 1, "light_gray")
    ui.rr(g, cx, ay, cw, 50, 8, 0, 2, 1)
    ui.tx(g, cx + 16, ay + 13, "Cancel Download", "medium", 1, nil, 1, cw - 32)
    ui.ftr(g, W, H, "Back or OK: Cancel · Saved to /Manga/")
  end
end

local function closeSelf(ctx)
  local cb = S and S.onDone
  D.stop()
  if cb then cb(ctx) end
end

function D.input(ctx, ev, ui)
  if not S or type(ev) ~= "table" then return false end
  local W = (ctx.device and ctx.device:display() and ctx.device:display().w) or 480

  if ev.type == "key" then
    if ev.key == "back" then
      if ev.phase == "up" or not ev.phase then
        if S.running then
          S.cancelled = true
          cancelTimer()
          finish(ctx, "Cancelled")
        else
          closeSelf(ctx)
        end
      end
      return true
    end
    if ev.phase == "down" or ev.phase == "hold" or not ev.phase then
      if S.running then
        if ev.key == "ok" then
          S.cancelled = true
          cancelTimer()
          finish(ctx, "Cancelled")
        end
        return true
      end
      local n = S.lastSavedPath and 2 or 1
      if ev.key == "up" then S.sel = ((S.sel - 2) % n) + 1; ctx:invalidate()
      elseif ev.key == "down" then S.sel = (S.sel % n) + 1; ctx:invalidate()
      elseif ev.key == "ok" then
        if S.lastSavedPath and S.sel == 1 then
          local p = S.lastSavedPath
          closeSelf(ctx)
          if ctx.library and ctx.library.open then ctx.library:open(p) end
        else
          closeSelf(ctx)
        end
      end
    end
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and (ev.phase == "up" or not ev.phase) and ev.gesture == "tap" then
    if ev.y <= 48 and ev.x >= W - 104 then
      if S.running then
        S.cancelled = true
        cancelTimer()
        finish(ctx, "Cancelled")
      else
        closeSelf(ctx)
      end
      return true
    end
    local ay = 66 + 228
    if S.running then
      if ev.y >= ay and ev.y <= ay + 54 then
        S.cancelled = true
        cancelTimer()
        finish(ctx, "Cancelled")
      end
      return true
    end
    local n = S.lastSavedPath and 2 or 1
    for i = 1, n do
      local y = ay + (i - 1) * 60
      if ev.y >= y and ev.y <= y + 52 then
        S.sel = i
        if S.lastSavedPath and i == 1 then
          local p = S.lastSavedPath
          closeSelf(ctx)
          if ctx.library and ctx.library.open then ctx.library:open(p) end
        else
          closeSelf(ctx)
        end
        return true
      end
    end
  end
  return true
end

return D

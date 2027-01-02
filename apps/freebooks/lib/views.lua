-- Lazy-loaded sub-screens for FreeBooks (Charts, Topics, Books, Detail, Done, Downloads, Settings).
local M = {}

local fl, mn, mx, tn, ts, sf = math.floor, math.min, math.max, tonumber, tostring, string.format
local S, MD, L, C = "small", "medium", "large", "center"

M.CHARTS = {
  { id = "popular", t = "Most Popular Classics", s = "All-time most downloaded public-domain EPUBs" },
  { id = "recent", t = "Recently Added", s = "Newest digitized releases & fresh additions" },
  { id = "canon", t = "Essential Canon", s = "Harvard Classics & foundational literature" },
  { id = "short", t = "Short Stories & Tales", s = "Quick novellas, anthologies & short fiction" },
}
M.GROUPS = {
  { k = "all", l = "All" }, { k = "fiction", l = "Fiction" },
  { k = "non_fiction", l = "Non-Fic" }, { k = "curated", l = "Curated" },
}

local function fmtB(b)
  b = tn(b) or 0
  return b >= 1073741824 and sf("%.1f GB", b / 1073741824) or b >= 1048576 and sf("%.1f MB", b / 1048576)
    or b >= 1024 and sf("%d KB", fl((b + 512) / 1024)) or sf("%d B", fl(b))
end
local function fmtD(n)
  n = tn(n) or 0
  return n >= 1000000 and sf("%.1fM", n / 1000000) or n >= 1000 and sf("%.1fk", n / 1000) or ts(fl(n))
end
local function scrl(u, tp, rh, vis, n, si)
  if n <= vis then return end
  local shT = vis * rh - 8
  u.rr(u.W - 14, tp, 4, shT, 2, 0, 1)
  local th = mx(18, fl(shT * vis / n))
  u.rr(u.W - 14, tp + fl((shT - th) * (si - 1) / mx(1, n - vis)), 4, th, 2, 1)
end

function M.draw(ctx, g, u, st)
  local W, H, scr, sel = u.W, u.H, st.scr, st.sel
  local tp, rh, vis, stI, rW, n = st.tp, st.rh, st.vis, st.stI, st.rW, st.n
  local si = u.sInfo(st.cfg.src)

  if scr == "charts" then
    u.hdr("Popular Charts", "< Back", si.t, false)
    for i, c in ipairs(M.CHARTS) do
      u.dRow(tp + (i - 1) * rh, rh - 10, i == sel, c.t, c.s, "OPEN", i == sel, rW)
    end
  elseif scr == "topics" then
    u.hdr("Curated Topics", "< Back", si.t, false)
    local x, boxes = 14, st.tBox
    for i = #boxes, 1, -1 do boxes[i] = nil end
    for i, gr in ipairs(M.GROUPS) do
      local tw = u.mw(gr.l, S, 1) + 20
      local act = (i == st.gIdx)
      if act then
        g:round_rect(x, 54, tw, 28, 7, { fill = true, color = "light_gray" })
        u.rr(x, 54, tw, 28, 7, 0, 2)
      else
        u.rr(x, 54, tw, 28, 7, 0, 1)
      end
      u.tx(x + 10, 58, gr.l, S, 1)
      boxes[i] = { x = x, w = tw }
      x = x + tw + 8
    end
    for i = stI, mn(n, stI + vis - 1) do
      local t = st.topics[i]
      u.dRow(tp + (i - stI) * rh, rh - 8, i == sel, t.label, t.sub, nil, false, rW)
    end
    scrl(u, tp, rh, vis, n, stI)
  elseif scr == "books" then
    local bdg = st.lMode == "starred" and (n .. " saved") or ("P" .. st.lPage .. (st.hasNext and "+" or ""))
    u.hdr(st.lTitle, "< Back", bdg, false)
    if #st.lWarn > 0 then
      u.rr(14, 54, W - 28, 24, 6, 0, 1)
      u.tx(22, 57, st.lWarn, S, 1, nil, W - 44)
    end
    if n == 0 then
      u.rr(14, tp + 30, W - 28, 120, 10, 0, 1)
      u.tx(W // 2, tp + 62, st.lMode == "starred" and "No Starred Books Yet" or "No Books Found", MD, 1, C)
      u.tx(W // 2, tp + 96, st.lMode == "starred" and "Star any book from Book Detail." or "Try another search or switch source.", S, 0, C, W - 64)
    else
      for i = stI, mn(n, stI + vis - 1) do
        local b, ry = st.books[i], tp + (i - stI) * rh
        u.card(14, ry, rW, rh - 8, i == sel)
        local rx = 14 + rW - 10
        local bg = st.badges[i]
        if bg == "sd" then
          local pw = u.mw("SD", S, 1) + 14; rx = rx - pw; u.pill(rx, ry + 11, "SD", true); rx = rx - 6
        elseif bg == "part" then
          local pw = u.mw("PART", S, 1) + 14; rx = rx - pw; u.pill(rx, ry + 11, "PART", false); rx = rx - 6
        end
        local tg = u.sInfo(b.source).t
        local tw = u.mw(tg, S, 1) + 14; rx = rx - tw; u.pill(rx, ry + 11, tg, false); rx = rx - 6
        if u.isStar(ctx, b) then
          local sw = u.mw("*", S, 1) + 12; rx = rx - sw; u.pill(rx, ry + 11, "*", false); rx = rx - 6
        end
        u.tx(26, ry + 10, b.title, MD, 1, nil, mx(60, rx - 30))
        local mt = (#(b.author or "") > 0 and b.author or u.sInfo(b.source).n)
          .. ((b.year or 0) > 0 and (" · " .. b.year) or "")
          .. ((b.downloads or 0) > 0 and (" · " .. fmtD(b.downloads) .. " dl") or "")
        u.tx(26, ry + 41, mt, S, 0, nil, rW - 24)
      end
      scrl(u, tp, rh, vis, n, stI)
    end
  elseif scr == "detail" and st.curB then
    local bk = st.curB
    local bsi = u.sInfo(bk.source)
    u.hdr("Book Detail", "< Back", bsi.t, false)
    u.rr(14, 56, W - 28, 202, 10, 0, 2)
    local ty = 66 + (g:text_box(26, 66, W - 52, 54, bk.title or "Untitled", { font = MD, bold = true }) or 26) + 4
    u.tx(26, ty, #(bk.author or "") > 0 and bk.author or bsi.n, S, 1, nil, W - 52)
    ty = ty + 24
    local ms = bsi.n .. " · " .. (bk.lang or "en"):upper()
      .. ((bk.downloads or 0) > 0 and (" · " .. fmtD(bk.downloads) .. " dl") or "")
      .. ((bk.size or 0) > 0 and (" · " .. fmtB(bk.size)) or "")
      .. (st.dSt and st.dSt.state == "sd" and " · ON SD"
        or (st.dSt and (st.dSt.part_size or 0) > 0 and (" · PART " .. fmtB(st.dSt.part_size)) or ""))
    u.tx(26, ty, ms, S, 0, nil, W - 52)
    ty = ty + 24
    u.ln(26, ty, W - 26, ty, 1)
    local sub = #(bk.subject or "") > 0 and bk.subject or "Public-domain EPUB ready for offline reading."
    g:text_box(26, ty + 8, W - 52, mx(24, 248 - ty), sub, { font = S })
    for i = stI, mn(n, stI + vis - 1) do
      local a = st.dActs[i]
      u.dRow(tp + (i - stI) * rh, rh - 8, i == sel, a.t, a.s, a.v, a.hi, rW)
    end
    scrl(u, tp, rh, vis, n, stI)
  elseif scr == "done" then
    local bk = st.curB
    u.hdr("Book Ready", "< Back", "EPUB", true)
    u.rr(14, 68, W - 28, 344, 12, 0, 2)
    g:circle(W // 2, 126, 30, { fill = false, thickness = 3, color = 1 })
    g:polyline({ { W // 2 - 13, 126 }, { W // 2 - 3, 137 }, { W // 2 + 15, 115 } }, { thickness = 3, color = 1 })
    u.tx(W // 2, 170, "Saved for Offline Reading", L, 1, C)
    g:text_box(32, 214, W - 64, 54, bk and bk.title or "EPUB", { font = MD, bold = true, align = C })
    local meta = (bk and #(bk.author or "") > 0 and bk.author or "FreeBooks")
      .. (st.rBytes > 0 and (" · " .. fmtB(st.rBytes)) or "")
    u.tx(W // 2, 280, meta, S, 0, C, W - 64)
    u.ln(36, 314, W - 36, 314, 1)
    u.tx(W // 2, 330, st.rPath, S, 0, C, W - 64)
    u.dRow(tp, rh - 10, sel == 1, "Read Now", "Open in CrossDeck EPUB reader", "READ", true, W - 28)
    u.dRow(tp + rh, rh - 10, sel == 2, "Back to List", "Continue browsing FreeBooks", "BACK", false, W - 28)
  elseif scr == "downloads" then
    local dlI = st.dlI
    local fb = dlI.free_mb and (dlI.free_mb .. " MB free") or (dlI.complete .. " books")
    u.hdr("Downloads", "< Back", fb, false)
    if n == 0 then
      u.rr(14, 96, W - 28, 124, 10, 0, 1)
      u.tx(W // 2, 126, "No Downloaded EPUBs Yet", MD, 1, C)
      u.tx(W // 2, 162, "Browse Popular Charts or Search to download books.", S, 0, C, W - 64)
    else
      for i = stI, mn(n, stI + vis - 1) do
        local it = dlI.items[i]
        local tg = it.is_partial and "PART" or (it.is_read and "READ" or "EPUB")
        u.dRow(tp + (i - stI) * rh, rh - 8, i == sel, it.title,
          (it.is_partial and "Incomplete · " or "") .. fmtB(it.size), tg, not it.is_partial, rW)
      end
      scrl(u, tp, rh, vis, n, stI)
    end
  elseif scr == "settings" then
    local s = st.cfg
    u.hdr("Settings", "< Back", nil, false)
    local rows = {
      { "Default Source", si.n, si.t, false },
      { "Lightweight EPUBs", "Prefer no-images EPUBs on Gutenberg", s.text_only and "ON" or "OFF", s.text_only },
      { "Standard Ebooks Email", #s.se_email > 0 and s.se_email or "Not set", "EDIT", #s.se_email > 0 },
      { "Clear Starred Books", #s.starred .. " saved in reading list", "CLEAR", false },
    }
    for i, r in ipairs(rows) do
      u.dRow(tp + (i - 1) * rh, rh - 8, i == sel, r[1], r[2], r[3], r[4], W - 28)
    end
  end

  if st.sh then
    local acts = st.sh.acts
    local shS = mx(1, mn(#acts, st.shS))
    local bh = 68 + #acts * 52
    local bx, by, bw = 28, fl((H - bh) / 2), W - 56
    u.rr(bx, by, bw, bh, 12, 1, 1, true)
    u.rr(bx, by, bw, bh, 12, 0, 2, false)
    u.tx(bx + 16, by + 14, st.sh.title, MD, 1, nil, bw - 32)
    u.ln(bx + 12, by + 46, bx + bw - 12, by + 46, 1)
    for i, a in ipairs(acts) do
      local ay = by + 56 + (i - 1) * 52
      u.card(bx + 12, ay, bw - 24, 44, i == shS)
      u.tx(bx + 26, ay + 10, a.t, MD, 1, nil, bw - 52)
    end
  end
end

function M.act_detail(ctx, app, a)
  local bk, s, dSt = app.curB(), app.cfg(), app.dSt()
  if not a or not bk then return end
  local ni = type(bk.no_images_url) == "string" and #bk.no_images_url > 0
  if a.k == "open" then
    app.openEpub(ctx, dSt.path)
  elseif a.k == "resume" then
    app.startDl(ctx, bk, dSt.text_only, true, "books")
  elseif a.k == "dl" then
    app.startDl(ctx, bk, s.text_only and ni, false, "books")
  elseif a.k == "dl_alt" then
    app.startDl(ctx, bk, not s.text_only, false, "books")
  elseif a.k == "discard" then
    app.withMod(ctx, "lib/downloads", function(d) d.discard_partial(ctx, dSt.path) end)
    app.scanDl(ctx); app.scanBdg(ctx); app.buildDet(ctx)
    ctx.dialog:toast("Partial discarded"); ctx:invalidate()
  elseif a.k == "star" then
    app.togStar(ctx, bk); app.buildDet(ctx); ctx:invalidate()
  elseif a.k == "del" then
    ctx.dialog:confirm({ title = "Delete EPUB?", text = 'Delete "' .. (bk.title or "book") .. '" from SD?' }, function(c, ok)
      if ok then
        app.withMod(c, "lib/downloads", function(d) d.delete_book(c, dSt.path) end)
        app.scanDl(c); app.scanBdg(c); app.buildDet(c)
        c.dialog:toast("Deleted"); c:invalidate()
      end
    end)
  end
end

function M.act_settings(ctx, app, sel)
  local s = app.cfg()
  if sel == 1 then
    app.cycSrc(ctx, 1)
  elseif sel == 2 then
    s.text_only = not s.text_only; app.saveSt(ctx); ctx:invalidate()
  elseif sel == 3 then
    ctx.input:text({ title = "Standard Ebooks Email", text = s.se_email, max_bytes = 96 }, function(c, v)
      if type(v) == "string" then
        local sc = app.cfg(c)
        sc.se_email = v:gsub("^%s+", ""):gsub("%s+$", "")
        app.saveSt(c)
        c.dialog:toast(#sc.se_email > 0 and "Patrons email saved" or "Patrons email cleared")
        c:invalidate()
      end
    end)
  elseif sel == 4 and #s.starred > 0 then
    ctx.dialog:confirm({ title = "Clear Starred?", text = "Remove all " .. #s.starred .. " starred books?" }, function(c, ok)
      if ok then
        app.cfg(c).starred = {}; app.saveSt(c)
        c.dialog:toast("Starred cleared"); c:invalidate()
      end
    end)
  end
end

function M.make_dl_sheet(ctx, app, item)
  if not item then return nil end
  local acts = {}
  if item.is_partial then
    local ok, found = app.withMod(ctx, "lib/downloads", function(d)
      return d.find_book_for_path(app.books(), app.cfg().starred, item.path)
    end)
    if ok and found then
      acts[#acts + 1] = { k = "resume", t = "Resume Download", bk = found.b, tx = found.tx }
    end
    acts[#acts + 1] = { k = "discard", t = "Discard Partial (.part)" }
  else
    acts[1] = { k = "open", t = "Read Now" }
    acts[2] = { k = "del", t = "Delete from SD" }
  end
  acts[#acts + 1] = { k = "cancel", t = "Cancel" }
  return { title = item.title, item = item, acts = acts }
end

function M.run_sheet(ctx, app, sh, idx)
  local a, it = sh and sh.acts[idx], sh and sh.item
  if not a or not it or a.k == "cancel" then ctx:invalidate(); return end
  if a.k == "open" then
    app.openEpub(ctx, it.path)
  elseif a.k == "resume" and a.bk then
    app.startDl(ctx, a.bk, a.tx, true, "downloads")
  elseif a.k == "discard" then
    app.withMod(ctx, "lib/downloads", function(d) d.discard_partial(ctx, it.path) end)
    app.scanDl(ctx); ctx.dialog:toast("Partial removed")
  elseif a.k == "del" then
    ctx.dialog:confirm({ title = "Delete EPUB?", text = 'Remove "' .. it.title .. '" from SD?' }, function(c, ok)
      if ok then
        app.withMod(c, "lib/downloads", function(d) d.delete_book(c, it.path) end)
        app.scanDl(c); c.dialog:toast("Book deleted"); c:invalidate()
      end
    end)
    return
  end
  ctx:invalidate()
end

function M.sheet_input(ctx, app, st, ev, W, H)
  local sh = st.sh
  if not sh then return false end
  if ev.type == "key" then
    local k, na = ev.key, #sh.acts
    if k == "up" then
      st.shS = ((st.shS - 2) % na) + 1; ctx:invalidate()
    elseif k == "down" then
      st.shS = (st.shS % na) + 1; ctx:invalidate()
    elseif k == "ok" then
      st.sh = nil; M.run_sheet(ctx, app, sh, st.shS)
    end
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.gesture == "tap" then
    local x, y = ev.x or 0, ev.y or 0
    local bh = 68 + #sh.acts * 52
    local bx, by, bw = 28, fl((H - bh) / 2), W - 56
    if x < bx or x > bx + bw or y < by or y > by + bh then
      st.sh = nil; ctx:invalidate(); return true
    end
    local idx = fl((y - (by + 56)) / 52) + 1
    if y >= by + 56 and sh.acts[idx] then
      st.sh = nil; M.run_sheet(ctx, app, sh, idx)
    end
    return true
  end
  return true
end

return M

-- FreeBooks download manager & /Books/FreeBooks SD card integration.
local M = {}

local fl, tn, ts, sf = math.floor, tonumber, tostring, string.format

M.DIR = "/Books/FreeBooks"
M.MIN_BYTES = 256
M.MAX_BYTES = 67108864
M.RESERVE_MB = 16

function M.fmt_bytes(b)
  b = tn(b) or 0
  if b >= 1073741824 then return sf("%.1f GB", b / 1073741824) end
  if b >= 1048576 then return sf("%.1f MB", b / 1048576) end
  if b >= 1024 then return sf("%d KB", fl((b + 512) / 1024)) end
  return sf("%d B", fl(b))
end

function M.sanitize(raw, maxLen)
  maxLen = maxLen or 44
  local s = ts(raw or ""):gsub("[%z\1-\31\127-\255/\\:%*%?\"<>|]", " ")
  s = s:gsub("%s+", " "):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", ""):gsub("%.%.+", "_")
  if #s > maxLen then s = s:sub(1, maxLen):gsub("[%s%.]+$", "") end
  return (#s > 0) and s or "Untitled"
end

-- Deterministic safe path: /Books/FreeBooks/Author - Title.epub (stem <= 64 chars)
function M.book_path(book, text_only)
  local title = M.sanitize(book and book.title or "", 34)
  local rawAuth = (book and type(book.author) == "string") and book.author or ""
  local auth = (#rawAuth > 0) and M.sanitize(rawAuth, 24) or ""
  local base = (#auth == 0 or auth == "Untitled") and title or (auth .. " - " .. title)
  if text_only then
    if #base > 57 then base = base:sub(1, 57):gsub("[%s%.]+$", "") end
    base = base .. " (Text)"
  elseif #base > 64 then
    base = base:sub(1, 64):gsub("[%s%.]+$", "")
  end
  return M.DIR .. "/" .. base .. ".epub"
end

local function lib_exists(ctx, path)
  if not ctx or not ctx.library or not ctx.library.exists then return false end
  local ok, res = pcall(ctx.library.exists, ctx.library, path)
  return ok and res == true
end

local function lib_size(ctx, path)
  if not ctx or not ctx.library or not ctx.library.stat then return 0 end
  local ok, st = pcall(ctx.library.stat, ctx.library, path)
  if ok and type(st) == "table" then return fl(tn(st.size) or 0) end
  return 0
end

local function lib_remove(ctx, path)
  if not ctx or not ctx.library or not ctx.library.remove then return false end
  local ok, res = pcall(ctx.library.remove, ctx.library, path)
  return ok and res == true
end

function M.book_status(ctx, book, prefer_text_only)
  local pref = prefer_text_only == true and type(book.no_images_url) == "string" and #book.no_images_url > 0
  local p1 = M.book_path(book, pref)
  local p2 = M.book_path(book, not pref)
  local out = {
    state = "none",
    path = p1,
    size = 0,
    part_path = p1 .. ".part",
    part_size = 0,
    text_only = pref,
  }
  if lib_exists(ctx, p1) then
    out.state, out.path, out.size = "sd", p1, lib_size(ctx, p1)
  elseif p2 ~= p1 and lib_exists(ctx, p2) then
    out.state, out.path, out.size, out.text_only = "sd", p2, lib_size(ctx, p2), not pref
  end
  if lib_exists(ctx, p1 .. ".part") then
    out.part_path, out.part_size = p1 .. ".part", lib_size(ctx, p1 .. ".part")
    if out.state == "none" then out.state = "part" end
  elseif p2 ~= p1 and lib_exists(ctx, p2 .. ".part") then
    out.part_path, out.part_size = p2 .. ".part", lib_size(ctx, p2 .. ".part")
    if out.state == "none" then out.state, out.path, out.text_only = "part", p2, not pref end
  end
  return out
end

function M.annotate_list(ctx, books, prefer_text_only)
  local badges = {}
  if not ctx or not ctx.library or type(books) ~= "table" then return badges end
  for i, bk in ipairs(books) do
    local st = M.book_status(ctx, bk, prefer_text_only)
    if st.state == "sd" or st.state == "part" then
      badges[i] = st.state
    end
  end
  return badges
end

function M.scan(ctx)
  local out = { items = {}, complete = 0, partial = 0, total_bytes = 0, free_mb = nil }
  if not ctx or not ctx.library then return out end
  if ctx.library.free_mb then
    local ok, mb = pcall(ctx.library.free_mb, ctx.library)
    if ok and tn(mb) then out.free_mb = fl(tn(mb)) end
  end
  if not ctx.library.list then return out end
  local ok, entries = pcall(ctx.library.list, ctx.library, M.DIR)
  if not ok or type(entries) ~= "table" then return out end

  local parts, done = {}, {}
  for _, e in ipairs(entries) do
    if type(e) == "table" and not e.is_dir and type(e.name) == "string" and e.name:sub(1, 1) ~= "." then
      local name = e.name
      local lo = name:lower()
      local sz = fl(tn(e.size) or 0)
      local full = (type(e.path) == "string" and #e.path > 0) and e.path or (M.DIR .. "/" .. name)
      if lo:sub(-10) == ".epub.part" then
        local targetName = name:sub(1, #name - 5)
        local targetPath = M.DIR .. "/" .. targetName
        parts[#parts + 1] = {
          name = targetName,
          title = targetName:sub(1, #targetName - 5),
          path = targetPath,
          part_path = full,
          size = sz,
          is_partial = true,
          is_read = false,
        }
        out.partial = out.partial + 1
      elseif lo:sub(-5) == ".epub" then
        done[#done + 1] = {
          name = name,
          title = name:sub(1, #name - 5),
          path = full,
          size = sz,
          is_partial = false,
          is_read = e.is_read == true,
        }
        out.complete = out.complete + 1
        out.total_bytes = out.total_bytes + sz
      end
    end
  end

  local byName = function(a, b) return a.title:lower() < b.title:lower() end
  table.sort(parts, byName)
  table.sort(done, byName)
  for _, p in ipairs(parts) do out.items[#out.items + 1] = p end
  for _, d in ipairs(done) do out.items[#out.items + 1] = d end
  return out
end

function M.discard_partial(ctx, epub_path)
  if type(epub_path) ~= "string" or #epub_path == 0 then return false end
  local base = epub_path:gsub("%.part$", "")
  local removed = lib_remove(ctx, base .. ".part")
  lib_remove(ctx, base .. ".part.meta")
  lib_remove(ctx, base .. ".part.meta.tmp")
  return removed
end

function M.delete_book(ctx, epub_path)
  if type(epub_path) ~= "string" or #epub_path == 0 then return false end
  M.discard_partial(ctx, epub_path)
  return lib_remove(ctx, epub_path)
end

function M.open_book(ctx, epub_path)
  if not ctx or not ctx.library or not ctx.library.open then
    return false, "Requires CrossDeck v1.2+ library API"
  end
  if not lib_exists(ctx, epub_path) then
    return false, "EPUB file not found on SD card"
  end
  local ok, res = pcall(ctx.library.open, ctx.library, epub_path)
  if not ok or res == false then
    return false, "Could not open EPUB in reader"
  end
  return true, nil
end

function M.download(ctx, book, opts)
  opts = opts or {}
  if not ctx or not ctx.net or not ctx.net.download then
    return { ok = false, error = "Requires CrossDeck v1.2+ download API" }
  end
  if type(book) ~= "table" then return { ok = false, error = "No book selected" } end

  local use_text = (opts.text_only == true) and type(book.no_images_url) == "string" and #book.no_images_url > 0
  local url = use_text and book.no_images_url or (book.epub_url or "")
  if type(url) ~= "string" or url:sub(1, 8) ~= "https://" then
    return { ok = false, error = "No safe HTTPS EPUB URL available" }
  end

  if ctx.library and ctx.library.mkdir then
    pcall(ctx.library.mkdir, ctx.library, M.DIR)
  end

  if ctx.net.keep_wifi then pcall(ctx.net.keep_wifi, ctx.net, 240000) end
  local st = ctx.net.status and ctx.net:status()
  if not st or not st.connected then
    if not ctx.net.connect then return { ok = false, error = "No Wi-Fi connection" } end
    local wok, wrsn = ctx.net:connect(15000)
    if not wok then
      local msg = (wrsn == "no_saved_wifi") and "No saved Wi-Fi (set in Settings)"
        or ((wrsn == "low_memory") and "Low memory for Wi-Fi" or "Wi-Fi connection timed out")
      return { ok = false, error = msg }
    end
    if ctx.net.keep_wifi then pcall(ctx.net.keep_wifi, ctx.net, 240000) end
  end

  local dest = opts.dest or M.book_path(book, use_text)
  local resume = (opts.resume ~= false)
  if not resume then M.discard_partial(ctx, dest) end

  local headers = { Accept = "application/epub+zip,application/octet-stream,*/*" }
  if book.source == "standard_ebooks" and type(opts.se_email) == "string" and #opts.se_email > 0 and ctx.base64 then
    headers.Authorization = "Basic " .. ctx.base64:encode(opts.se_email .. ":")
  end

  if ctx.gc then ctx:gc() end
  local title = ts(book.title or "EPUB"):sub(1, 32)
  local res = ctx.net:download({
    url = url,
    dest = dest,
    headers = headers,
    timeout_ms = 45000,
    resume = resume,
    verify_zip = true,
    min_bytes = M.MIN_BYTES,
    max_bytes = M.MAX_BYTES,
    reserve_mb = M.RESERVE_MB,
    label = "Downloading " .. title,
  })
  if ctx.gc then ctx:gc() end

  if type(res) ~= "table" then
    return { ok = false, error = "Download failed" }
  end
  if res.ok then
    return {
      ok = true,
      path = res.path or dest,
      bytes = fl(tn(res.bytes) or 0),
      total_bytes = fl(tn(res.total_bytes) or 0),
      resumed = res.resumed == true,
    }
  end
  if res.cancelled then
    return { ok = false, cancelled = true, error = "Download paused (resumable)" }
  end
  local err = res.error
  if type(err) ~= "string" or #err == 0 then
    local code = tn(res.status) or 0
    err = (code == 401 or code == 403) and ("Unauthorized (HTTP " .. code .. ")")
      or ((code == 404 or code == 410) and ("EPUB not found (HTTP " .. code .. ")")
      or ((code == 429) and "Rate-limited (429) — try again soon"
      or ((code > 0) and ("Download failed (HTTP " .. code .. ")") or "Download interrupted — reopen to resume")))
  end
  return { ok = false, error = err, bytes = fl(tn(res.bytes) or 0) }
end

function M.build_detail_actions(ctx, book, is_starred, pref_text_only)
  local acts = {}
  local st = M.book_status(ctx, book, pref_text_only)
  local has_noimg = type(book.no_images_url) == "string" and #book.no_images_url > 0
  if st.state == "sd" then
    acts[#acts + 1] = { k = "open", t = "Read Now", s = "Open in EPUB reader · " .. M.fmt_bytes(st.size), v = "OPEN", hi = true }
  end
  if (st.part_size or 0) > 0 then
    acts[#acts + 1] = { k = "resume", t = "Resume Download", s = "Continue from " .. M.fmt_bytes(st.part_size), v = "RESUME", hi = true }
  end
  local dl_t = (st.state == "sd") and "Redownload EPUB"
    or ((pref_text_only and has_noimg) and "Download Text-Only" or "Download EPUB")
  local dl_s = (pref_text_only and has_noimg) and "Lightweight no-images EPUB" or "Save to /Books/FreeBooks/"
  acts[#acts + 1] = { k = "dl", t = dl_t, s = dl_s, v = "GET" }
  if has_noimg then
    acts[#acts + 1] = {
      k = "dl_alt",
      t = pref_text_only and "Download Full EPUB" or "Download Text-Only",
      s = pref_text_only and "Standard edition with images" or "Smaller no-images EPUB",
      v = "ALT",
    }
  end
  if (st.part_size or 0) > 0 then
    acts[#acts + 1] = { k = "discard", t = "Discard Partial", s = "Delete incomplete .part file", v = "CLEAR" }
  end
  acts[#acts + 1] = {
    k = "star",
    t = is_starred and "Remove Star" or "Star Book",
    s = is_starred and "Saved in Starred Books" or "Save to reading list",
    v = is_starred and "SAVED" or "STAR",
    hi = is_starred,
  }
  if st.state == "sd" then
    acts[#acts + 1] = { k = "del", t = "Delete from SD", s = st.path, v = "DEL" }
  end
  return st, acts
end

function M.find_book_for_path(books, starred, target_path)
  local function scan(list)
    if type(list) ~= "table" then return nil end
    for _, b in ipairs(list) do
      if M.book_path(b, false) == target_path then return { b = b, tx = false } end
      if M.book_path(b, true) == target_path then return { b = b, tx = true } end
    end
    return nil
  end
  return scan(books) or scan(starred)
end

return M

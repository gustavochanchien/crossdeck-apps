-- FreeBooks source integrations: Gutenberg (Gutendex), Internet Archive,
-- English Wikisource (MediaWiki + WS Export), and optional Standard Ebooks OPDS.
local M = {}

local sf, fl, mn, mx, tn, ts = string.format, math.floor, math.min, math.max, tonumber, tostring

M.TOPICS = {
  -- Curated
  { label = "Essential Classics",   sub = "Harvard Classics & canonical literature",  group = "curated",     gut = "harvard classics",   arc = "classics" },
  { label = "Best Books Ever",      sub = "Most-read public-domain masterpieces",     group = "curated",     gut = "best books ever",    arc = "classic" },
  { label = "Short Stories",        sub = "Anthologies, tales & quick reads",         group = "curated",     gut = "short stories",      arc = "short stories" },
  { label = "Banned & Bold",        sub = "Historically challenged classic works",    group = "curated",     gut = "banned books",       arc = "classic literature" },
  -- Fiction
  { label = "Science Fiction",      sub = "Wells, Verne, Shelley & early sci-fi",     group = "fiction",     gut = "science fiction",    arc = "science fiction" },
  { label = "Fantasy & Myth",       sub = "Legends, fairy tales & mythic worlds",     group = "fiction",     gut = "fantasy",            arc = "fantasy" },
  { label = "Mystery & Detective",  sub = "Sherlock Holmes, Poe & whodunits",         group = "fiction",     gut = "detective",          arc = "detective" },
  { label = "Adventure & Sea",      sub = "Treasure islands, voyages & quests",       group = "fiction",     gut = "adventure",          arc = "adventure" },
  { label = "Horror & Gothic",      sub = "Dracula, Lovecraft & ghost stories",       group = "fiction",     gut = "horror",             arc = "horror" },
  { label = "Romance",              sub = "Austen, Bronte & romantic classics",       group = "fiction",     gut = "romance",            arc = "romance" },
  { label = "Historical Fiction",   sub = "Epics & dramas set across eras",           group = "fiction",     gut = "historical fiction", arc = "historical fiction" },
  { label = "Humor & Satire",       sub = "Twain, Wilde, Swift & sharp wit",          group = "fiction",     gut = "humor",              arc = "humor" },
  { label = "Children & Fables",    sub = "Alice, Aesop & timeless stories",          group = "fiction",     gut = "children",           arc = "children" },
  -- Non-Fiction
  { label = "Philosophy & Ethics",  sub = "Plato, Marcus Aurelius & thinkers",        group = "non_fiction", gut = "philosophy",         arc = "philosophy" },
  { label = "History & Antiquity",  sub = "Ancient worlds, wars & chronicles",        group = "non_fiction", gut = "history",            arc = "history" },
  { label = "Biography & Memoirs",  sub = "Lives, letters & autobiographies",         group = "non_fiction", gut = "biography",          arc = "biography" },
  { label = "Science & Nature",     sub = "Darwin, physics, astronomy & biology",     group = "non_fiction", gut = "science",            arc = "science" },
  { label = "Psychology & Mind",    sub = "Human behavior, thought & society",        group = "non_fiction", gut = "psychology",         arc = "psychology" },
  { label = "Poetry & Drama",       sub = "Shakespeare, Homer & classic verse",       group = "non_fiction", gut = "poetry",             arc = "poetry" },
  { label = "Travel & Exploration", sub = "Expeditions, journals & geography",        group = "non_fiction", gut = "travel",             arc = "travel" },
}

local ARCHIVE_OPEN_FILTER =
  "mediatype:texts AND format:EPUB AND -access-restricted-item:true AND " ..
  "-collection:inlibrary AND -collection:printdisabled AND -collection:lending"

local WIKI_SKIP_PREFIXES = {
  "author:", "portal:", "index:", "page:", "category:", "wikisource:", "template:", "help:", "file:",
}

local GUT_FILTER = {
  count = true,
  next = true,
  results = {
    {
      id = true,
      title = true,
      copyright = true,
      download_count = true,
      authors = { { name = true } },
      subjects = true,
      bookshelves = true,
      languages = true,
      formats = { ["application/epub+zip"] = true },
    },
  },
}

local ARC_FILTER = {
  response = {
    numFound = true,
    start = true,
    docs = {
      {
        identifier = true,
        title = true,
        creator = true,
        year = true,
        date = true,
        downloads = true,
        language = true,
        subject = true,
      },
    },
  },
}

local ARC_FILES_FILTER = {
  result = {
    { name = true, format = true, size = true, private = true },
  },
}

local WIKI_FILTER = {
  continue = { sroffset = true, cmcontinue = true },
  query = {
    searchinfo = { totalhits = true },
    search = { { ns = true, pageid = true, title = true, snippet = true } },
    categorymembers = { { ns = true, pageid = true, title = true } },
  },
}

-- Helpers

local function trim(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function first_str(v)
  if type(v) == "string" then return v end
  if type(v) == "table" and type(v[1]) == "string" then return v[1] end
  return ""
end

function M.topics_for_group(group)
  if not group or group == "all" then return M.TOPICS end
  local out = {}
  for _, t in ipairs(M.TOPICS) do
    if t.group == group then out[#out + 1] = t end
  end
  return out
end

function M.url_encode(ctx, raw)
  raw = ts(raw or "")
  if ctx and ctx.url and ctx.url.encode then
    local ok, enc = pcall(ctx.url.encode, ctx.url, raw)
    if ok and type(enc) == "string" then return enc end
  end
  return (raw:gsub("([^%w%-_%.~])", function(c) return sf("%%%02X", c:byte()) end))
end

local function encode_path_slashes(raw)
  return (ts(raw or ""):gsub("([^%w%-_%.~/])", function(c) return sf("%%%02X", c:byte()) end))
end

function M.is_safe_https(u)
  if type(u) ~= "string" or #u < 12 or #u > 512 then return false end
  if u:sub(1, 8) ~= "https://" then return false end
  if u:find("[%z\1-\32\127-\255\\]") then return false end
  local auth = u:match("^https://([^/%?]+)")
  if not auth or #auth == 0 or auth:find("@", 1, true) then return false end
  local host = auth:match("^([^:]+)")
  if not host or not host:find(".", 1, true) or host:sub(1, 1) == "." or host:sub(-1) == "." then return false end
  return true
end

local function is_safe_gut_id(id)
  return type(id) == "string" and #id >= 1 and #id <= 10 and id:match("^%d+$") ~= nil
end

local function is_safe_arc_id(id)
  if type(id) ~= "string" or #id == 0 or #id > 120 then return false end
  if id:sub(1, 1) == "." or id:find("..", 1, true) then return false end
  return id:match("^[%w%-_%.]+$") ~= nil
end

local function is_safe_arc_file(name)
  if type(name) ~= "string" or #name == 0 or #name > 192 then return false end
  local c1 = name:sub(1, 1)
  if c1 == "." or c1 == "/" or name:find("..", 1, true) then return false end
  if name:find("[%z\1-\31\127-\255\\%?#]") then return false end
  return true
end

local function upgrade_gutenberg(u)
  if type(u) ~= "string" then return "" end
  local lo = u:lower()
  if lo:sub(1, 25) == "http://www.gutenberg.org/" then
    return "https://www.gutenberg.org/" .. u:sub(26)
  elseif lo:sub(1, 21) == "http://gutenberg.org/" then
    return "https://www.gutenberg.org/" .. u:sub(22)
  end
  return u
end

function M.normalize_author(raw)
  local s = trim(raw)
  if #s == 0 then return "" end
  local head, tail = s:match("^(.+),([^,]+)$")
  if head and tail then
    tail = trim(tail)
    if #tail > 0 and tail:find("%d") and tail:match("^[%d%-%s%.%?cbd]+$") then
      s = trim(head)
    end
  end
  local last, first = s:match("^([^,]+),([^,]+)$")
  if last and first then
    last, first = trim(last), trim(first)
    if #first > 0 and #last > 0 and #first <= 48 and #last <= 48 then
      return first .. " " .. last
    end
  end
  return s
end

function M.strip_html(raw, maxLen)
  if type(raw) ~= "string" or #raw == 0 then return "" end
  local s = raw:gsub("<[^>]->", " ")
  s = s:gsub("&amp;", "&"):gsub("&quot;", '"'):gsub("&#0?39;", "'"):gsub("&apos;", "'")
       :gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&nbsp;", " ")
  s = trim(s:gsub("%s+", " "))
  if maxLen and #s > maxLen then s = s:sub(1, maxLen) end
  return s
end

local function escape_lucene(raw)
  local s = ts(raw or ""):gsub("[%z\1-\31\127-\255\"\\+%-%&|!%(%)%{%}%[%]%^~%*%?:/]", " ")
  return trim(s:gsub("%s+", " "))
end

local function parse_year(v)
  if type(v) == "number" then
    local y = fl(v)
    return (y >= 1000 and y <= 2999) and y or 0
  end
  if type(v) == "string" then
    local y = tn(v:match("(%d%d%d%d)"))
    if y and y >= 1000 and y <= 2999 then return y end
  end
  return 0
end

function M.fmt_downloads(n)
  n = tn(n) or 0
  if n >= 1000000 then return sf("%.1fM", n / 1000000) end
  if n >= 1000 then return sf("%.1fk", n / 1000) end
  return ts(fl(n))
end

function M.fmt_bytes(b)
  b = tn(b) or 0
  if b >= 1073741824 then return sf("%.1f GB", b / 1073741824) end
  if b >= 1048576 then return sf("%.1f MB", b / 1048576) end
  if b >= 1024 then return sf("%d KB", fl((b + 512) / 1024)) end
  return sf("%d B", fl(b))
end

-- Network & Wi-Fi

function M.ensure_wifi(ctx)
  if not ctx or not ctx.net then return false, "Network API unavailable" end
  if ctx.net.keep_wifi then pcall(ctx.net.keep_wifi, ctx.net, 180000) end
  local st = ctx.net.status and ctx.net:status()
  if st and st.connected then return true end
  if not ctx.net.connect then return false, "No Wi-Fi (connect in Settings)" end
  local ok, reason = ctx.net:connect(15000)
  if ok then
    if ctx.net.keep_wifi then pcall(ctx.net.keep_wifi, ctx.net, 180000) end
    return true
  end
  if reason == "no_saved_wifi" then return false, "No saved Wi-Fi (set in Settings)" end
  if reason == "low_memory" or reason == "low_memory_wifi" then return false, "Low RAM (Wi-Fi) — retry" end
  if reason == "permission_denied" then return false, "Network permission denied" end
  return false, "Wi-Fi connection timed out"
end

local function http_error(label, status, err)
  status = tn(status) or 0
  if err == "no_network" or err == "no_wifi" then return "No Wi-Fi connection" end
  if err == "low_memory" or err == "low_memory_tls" then return "Low RAM (TLS) — retry" end
  if err == "low_memory_wifi" then return "Low RAM (Wi-Fi) — retry" end
  if err == "low_memory_body" then return "Low RAM (HTTP) — retry" end
  if err == "timeout" then return label .. " timed out" end
  if status == 401 or status == 403 then return label .. " unauthorized (HTTP " .. status .. ")" end
  if status == 404 or status == 410 then return label .. " not found (HTTP " .. status .. ")" end
  if status == 429 then return label .. " rate-limited (429) — wait a moment" end
  if status > 0 then return label .. " failed (HTTP " .. status .. ")" end
  if type(err) == "string" and #err > 0 then return label .. ": " .. err end
  return label .. " unreachable"
end

local function fetch_raw(ctx, url, label, opts)
  if not M.is_safe_https(url) then return nil, "Blocked unsafe URL" end
  local wok, werr = M.ensure_wifi(ctx)
  if not wok then return nil, werr end
  if ctx.gc then ctx:gc() end
  opts = opts or {}
  local resp
  local req = {
    url = url,
    method = "GET",
    timeout_ms = opts.timeout_ms or 25000,
    headers = opts.headers,
    json_filter = opts.json_filter,
    max_items = opts.max_items,
  }
  ctx.net:request(req, function(_, r) resp = r end)
  if type(resp) ~= "table" then return nil, label .. " request failed" end
  if resp.error and resp.error ~= "" and not resp.ok then
    return nil, http_error(label, resp.status, resp.error)
  end
  local st = tn(resp.status) or 0
  if not resp.ok or st < 200 or st >= 300 then
    return nil, http_error(label, st, resp.error)
  end
  return resp, nil
end

local function fetch_json(ctx, url, label, filter, max_items)
  local resp, err = fetch_raw(ctx, url, label, {
    headers = { Accept = "application/json" },
    json_filter = filter,
    max_items = max_items,
  })
  if not resp then return nil, err end
  if type(resp.json) == "table" then
    local d = resp.json
    resp = nil
    return d, nil
  end
  local body = resp.body
  resp = nil
  if type(body) ~= "string" or #body == 0 then return nil, label .. " returned empty data" end
  if ctx.gc then ctx:gc() end
  local ok, data = pcall(ctx.json.decode, body)
  body = nil
  if ctx.gc then ctx:gc() end
  if not ok or type(data) ~= "table" then return nil, label .. " returned invalid JSON" end
  return data, nil
end

-- 1. Project Gutenberg (Gutendex)

local function gut_url(ctx, kind, q, page)
  page = mx(1, fl(tn(page) or 1))
  local base = "https://gutendex.com/books/?mime_type=application%2Fepub%2Bzip&languages=en&page=" .. page
  if kind == "recent" then return base .. "&sort=descending" end
  if kind == "topic" and q and #q > 0 then return base .. "&topic=" .. M.url_encode(ctx, q) end
  if kind == "search" and q and #q > 0 then return base .. "&search=" .. M.url_encode(ctx, q) end
  return base
end

local function fetch_gutenberg(ctx, kind, q, page, limit)
  limit = limit or 12
  local d, err = fetch_json(ctx, gut_url(ctx, kind, q, page), "Gutenberg", GUT_FILTER, limit)
  if not d then return nil, err end
  local books = {}
  local res = type(d.results) == "table" and d.results or {}
  for _, item in ipairs(res) do
    if #books >= limit then break end
    if type(item) == "table" and item.copyright ~= true then
      local id = ts(item.id or "")
      local title = type(item.title) == "string" and trim(item.title):sub(1, 140) or ""
      local fmts = type(item.formats) == "table" and item.formats or {}
      local epub, noimg = "", ""
      for k, v in pairs(fmts) do
        if type(k) == "string" and k:lower():sub(1, 20) == "application/epub+zip" and type(v) == "string" then
          local u = upgrade_gutenberg(v)
          if M.is_safe_https(u) then
            if u:lower():find("noimages", 1, true) then
              noimg = u
              if #epub == 0 then epub = u end
            else
              epub = u
            end
          end
        end
      end
      if #title > 0 and is_safe_gut_id(id) and M.is_safe_https(epub) then
        if #noimg == 0 then noimg = "https://www.gutenberg.org/ebooks/" .. id .. ".epub.noimages" end
        local author = ""
        if type(item.authors) == "table" and type(item.authors[1]) == "table" and type(item.authors[1].name) == "string" then
          author = M.normalize_author(item.authors[1].name:sub(1, 100))
        end
        local subj = ""
        if type(item.subjects) == "table" and type(item.subjects[1]) == "string" then
          subj = item.subjects[1]:sub(1, 120)
        elseif type(item.bookshelves) == "table" and type(item.bookshelves[1]) == "string" then
          subj = item.bookshelves[1]:gsub("^[Cc]ategory:%s*", ""):gsub("^[Bb]rowsing:%s*", ""):sub(1, 120)
        end
        local lang = (type(item.languages) == "table" and type(item.languages[1]) == "string") and item.languages[1]:sub(1, 8) or "en"
        books[#books + 1] = {
          source = "gutenberg",
          id = id,
          title = title,
          author = author,
          subject = subj,
          lang = lang,
          epub_url = epub,
          no_images_url = noimg,
          year = 0,
          downloads = fl(tn(item.download_count) or 0),
          size = 0,
        }
      end
    end
  end
  return {
    books = books,
    total = fl(tn(d.count) or #books),
    has_next = (type(d.next) == "string" and M.is_safe_https(d.next)),
  }, nil
end

-- 2. Internet Archive

local function arc_url(ctx, kind, q, page, limit)
  page = mx(1, fl(tn(page) or 1))
  limit = mn(12, mx(1, fl(tn(limit) or 12)))
  local expr, sort = ARCHIVE_OPEN_FILTER, "downloads+desc"
  if kind == "recent" then
    sort = "publicdate+desc"
  elseif kind == "topic" then
    local sub = escape_lucene(q)
    if #sub > 0 then expr = "subject:(" .. sub .. ") AND " .. ARCHIVE_OPEN_FILTER end
  elseif kind == "search" then
    local sq = escape_lucene(q)
    if #sq > 0 then expr = "(" .. sq .. ") AND " .. ARCHIVE_OPEN_FILTER end
  end
  return "https://archive.org/advancedsearch.php?q=" .. M.url_encode(ctx, expr) ..
    "&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=creator&fl%5B%5D=date&fl%5B%5D=year" ..
    "&fl%5B%5D=downloads&fl%5B%5D=language&fl%5B%5D=subject&sort%5B%5D=" .. sort ..
    "&rows=" .. limit .. "&page=" .. page .. "&output=json"
end

local function fetch_archive(ctx, kind, q, page, limit)
  limit = limit or 12
  local d, err = fetch_json(ctx, arc_url(ctx, kind, q, page, limit), "Internet Archive", ARC_FILTER, limit)
  if not d then return nil, err end
  local resp = type(d.response) == "table" and d.response or {}
  local docs = type(resp.docs) == "table" and resp.docs or {}
  local books = {}
  for _, doc in ipairs(docs) do
    if #books >= limit then break end
    if type(doc) == "table" then
      local id = type(doc.identifier) == "string" and doc.identifier or ""
      local title = trim(first_str(doc.title)):sub(1, 140)
      if is_safe_arc_id(id) and #title > 0 then
        local author = M.normalize_author(first_str(doc.creator):sub(1, 100))
        local lang = first_str(doc.language):sub(1, 12)
        if #lang == 0 then lang = "en" end
        local yr = parse_year(doc.year)
        if yr == 0 then yr = parse_year(doc.date) end
        books[#books + 1] = {
          source = "archive",
          id = id,
          title = title,
          author = author,
          subject = first_str(doc.subject):sub(1, 120),
          lang = lang,
          epub_url = "https://archive.org/download/" .. id .. "/" .. encode_path_slashes(id .. ".epub"),
          no_images_url = "",
          year = yr,
          downloads = fl(tn(doc.downloads) or 0),
          size = 0,
          resolved = false,
        }
      end
    end
  end
  local numFound = fl(tn(resp.numFound) or #books)
  local startOff = fl(tn(resp.start) or 0)
  return {
    books = books,
    total = numFound,
    has_next = (startOff + #books) < numFound,
  }, nil
end

function M.resolve_archive(ctx, book)
  if not book or book.source ~= "archive" or not is_safe_arc_id(book.id) then
    return false, "Invalid Archive identifier"
  end
  local url = "https://archive.org/metadata/" .. book.id .. "/files"
  local d, err = fetch_json(ctx, url, "Archive metadata", ARC_FILES_FILTER, 64)
  if not d then return false, err end
  local files = type(d.result) == "table" and d.result or {}
  local bestRank, bestName, bestSize = -1, nil, 0
  for _, f in ipairs(files) do
    if type(f) == "table" then
      local priv = (f.private == true) or (type(f.private) == "string" and f.private:lower() == "true")
      local name = type(f.name) == "string" and f.name or ""
      local fmt = type(f.format) == "string" and f.format:lower() or ""
      local lo = name:lower()
      if not priv and is_safe_arc_file(name) and lo:sub(-5) == ".epub"
         and not lo:find("encrypted", 1, true) and not lo:find(".lcp", 1, true)
         and not fmt:find("encrypted", 1, true) and not fmt:find("lcp", 1, true) then
        local rank = 1
        if fmt:find("epub", 1, true) then rank = 2 end
        if name == (book.id .. ".epub") then
          rank = 4
        elseif not name:find("/", 1, true) and not lo:find("_images", 1, true) then
          rank = mx(rank, 3)
        end
        if rank > bestRank then
          bestRank, bestName, bestSize = rank, name, fl(tn(f.size) or 0)
        end
      end
    end
  end
  if not bestName then return false, "No open EPUB found in Archive item" end
  local resolved = "https://archive.org/download/" .. book.id .. "/" .. encode_path_slashes(bestName)
  if not M.is_safe_https(resolved) then return false, "Invalid Archive EPUB URL" end
  book.epub_url = resolved
  book.size = bestSize
  book.resolved = true
  return true, nil
end

-- 3. English Wikisource

local function is_wiki_meta(title)
  local lo = title:lower()
  for _, p in ipairs(WIKI_SKIP_PREFIXES) do
    if lo:sub(1, #p) == p then return true end
  end
  return false
end

local function fetch_wikisource(ctx, kind, q, page, limit)
  limit = mn(10, mx(1, fl(tn(limit) or 10)))
  page = mx(1, fl(tn(page) or 1))
  local url
  if kind == "popular" or kind == "recent" then
    url = "https://en.wikisource.org/w/api.php?action=query&list=categorymembers" ..
      "&cmtitle=Category:Featured_texts&cmnamespace=0&cmlimit=" .. limit ..
      (kind == "recent" and "&cmsort=timestamp&cmdir=desc" or "") .. "&format=json"
  else
    local offset = (page - 1) * limit
    url = "https://en.wikisource.org/w/api.php?action=query&list=search&srnamespace=0&srlimit=" ..
      limit .. "&sroffset=" .. offset .. "&srsearch=" .. M.url_encode(ctx, q or "") .. "&format=json"
  end
  local d, err = fetch_json(ctx, url, "Wikisource", WIKI_FILTER, limit)
  if not d then return nil, err end
  local qry = type(d.query) == "table" and d.query or {}
  local raw = (type(qry.search) == "table" and qry.search) or (type(qry.categorymembers) == "table" and qry.categorymembers) or {}
  local top, sub = {}, {}
  for _, it in ipairs(raw) do
    if type(it) == "table" and (tn(it.ns) or 0) == 0 and type(it.title) == "string" then
      local title = trim(it.title):sub(1, 140)
      if #title > 0 and not is_wiki_meta(title) then
        local norm = title:gsub(" ", "_")
        local epub = "https://ws-export.wmcloud.org/?format=epub&lang=en&page=" .. M.url_encode(ctx, norm)
        if M.is_safe_https(epub) then
          local bk = {
            source = "wikisource",
            id = ts(it.pageid or title),
            title = title,
            author = "Wikisource",
            subject = M.strip_html(type(it.snippet) == "string" and it.snippet or "", 120),
            lang = "en",
            epub_url = epub,
            no_images_url = "",
            year = 0,
            downloads = 0,
            size = 0,
          }
          if title:find("/", 1, true) then sub[#sub + 1] = bk else top[#top + 1] = bk end
        end
      end
    end
  end
  local books = {}
  for _, b in ipairs(top) do if #books < limit then books[#books + 1] = b end end
  for _, b in ipairs(sub) do if #books < limit then books[#books + 1] = b end end
  local cont = type(d.continue) == "table" and d.continue or {}
  local sinfo = type(qry.searchinfo) == "table" and qry.searchinfo or {}
  return {
    books = books,
    total = fl(tn(sinfo.totalhits) or #books),
    has_next = (cont.sroffset ~= nil and cont.sroffset ~= ctx.json.null)
            or (type(cont.cmcontinue) == "string" and #cont.cmcontinue > 0),
  }, nil
end

-- 4. Optional Standard Ebooks OPDS (Patrons Circle Basic Auth)

local function xml_tag(block, tag)
  local v = block:match("<" .. tag .. "[^>]*>(.-)</" .. tag .. ">")
  return v and M.strip_html(v, 140) or ""
end

local function xml_attr(tagStr, attr)
  return tagStr:match(attr .. '%s*=%s*"([^"]*)"') or tagStr:match(attr .. "%s*=%s*'([^']*)'")
end

local function resolve_se_url(href)
  if type(href) ~= "string" or #href == 0 then return "" end
  href = href:gsub("&amp;", "&")
  if href:sub(1, 8) == "https://" then return href end
  if href:sub(1, 1) == "/" then return "https://standardebooks.org" .. href end
  return ""
end

local function fetch_standard_ebooks(ctx, kind, q, se_email, limit)
  limit = limit or 12
  se_email = trim(se_email)
  if #se_email == 0 then
    return nil, "Standard Ebooks needs a Patrons Circle email (set in Settings)"
  end
  local url
  if kind == "recent" then
    url = "https://standardebooks.org/feeds/opds/new-releases"
  elseif (kind == "search" or kind == "topic") and q and #q > 0 then
    url = "https://standardebooks.org/feeds/opds/all?query=" .. M.url_encode(ctx, q)
  else
    url = "https://standardebooks.org/feeds/opds/all"
  end
  local auth = ""
  if ctx.base64 and ctx.base64.encode then
    auth = "Basic " .. ctx.base64:encode(se_email .. ":")
  else
    return nil, "Base64 API unavailable for Standard Ebooks"
  end
  local resp, err = fetch_raw(ctx, url, "Standard Ebooks", {
    headers = {
      Authorization = auth,
      Accept = "application/atom+xml, application/xml;q=0.9",
    },
  })
  if not resp then
    if err and (err:find("401", 1, true) or err:find("403", 1, true)) then
      return nil, "Standard Ebooks rejected email (HTTP 401). Check Settings."
    end
    return nil, err
  end
  local body = type(resp.body) == "string" and resp.body or ""
  resp = nil
  if #body == 0 then return nil, "Standard Ebooks returned empty feed" end

  local books = {}
  for entry in body:gmatch("<entry[%s>](.-)</entry>") do
    if #books >= limit then break end
    local title = xml_tag(entry, "title")
    local authorBlk = entry:match("<author>(.-)</author>") or ""
    local author = M.normalize_author(xml_tag(authorBlk, "name"))
    local subj = xml_tag(entry, "summary")
    if #subj == 0 then subj = xml_tag(entry, "content") end
    local id = xml_tag(entry, "id")
    local epub = ""
    for link in entry:gmatch("<link%s+([^>]-)/?>") do
      local rel = (xml_attr(link, "rel") or ""):lower()
      local typ = (xml_attr(link, "type") or ""):lower()
      local href = resolve_se_url(xml_attr(link, "href") or "")
      if rel:find("acquisition", 1, true) and not rel:find("buy", 1, true)
         and typ:find("epub+zip", 1, true) and M.is_safe_https(href) then
        if #epub == 0 or href:find("_advanced", 1, true) == nil then
          epub = href
        end
      end
    end
    if #title > 0 and #epub > 0 then
      books[#books + 1] = {
        source = "standard_ebooks",
        id = (#id > 0) and id or epub,
        title = title,
        author = author,
        subject = subj,
        lang = "en",
        epub_url = epub,
        no_images_url = "",
        year = 0,
        downloads = 0,
        size = 0,
      }
    end
  end
  local has_next = false
  for link in body:gmatch("<link%s+([^>]-)/?>") do
    if (xml_attr(link, "rel") or ""):lower() == "next" then has_next = true; break end
  end
  body = nil
  if ctx.gc then ctx:gc() end
  return { books = books, total = #books, has_next = has_next }, nil
end

-- Round-robin multi-source merger (matches FreeBooksClient::mergeMultiSourceResults)

local function norm_key(s)
  return ts(s or ""):lower():gsub("[^%w]+", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 44)
end

local function merge_buckets(buckets, max_total)
  local out, seen, curs = {}, {}, {}
  for i = 1, #buckets do curs[i] = 1 end
  local progressed = true
  while progressed and #out < max_total do
    progressed = false
    for b = 1, #buckets do
      if #out >= max_total then break end
      local list = buckets[b]
      while curs[b] <= #list do
        local item = list[curs[b]]
        curs[b] = curs[b] + 1
        local k1 = item.source .. ":" .. ts(item.id)
        local k2 = item.source .. "|" .. norm_key(item.title) .. "|" .. norm_key(item.author)
        if not seen[k1] and not seen[k2] then
          seen[k1], seen[k2] = true, true
          out[#out + 1] = item
          progressed = true
          break
        end
      end
    end
  end
  return out
end

-- Public unified entry points

function M.search(ctx, src, query, page, se_email, on_stage)
  query = trim(query)
  if #query == 0 then return nil, "Enter a search query" end
  if src == "gutenberg" then
    if on_stage then on_stage("Searching Project Gutenberg...") end
    return fetch_gutenberg(ctx, "search", query, page, 12)
  elseif src == "archive" then
    if on_stage then on_stage("Searching Internet Archive...") end
    return fetch_archive(ctx, "search", query, page, 12)
  elseif src == "wikisource" then
    if on_stage then on_stage("Searching Wikisource...") end
    return fetch_wikisource(ctx, "search", query, page, 10)
  elseif src == "standard_ebooks" then
    if on_stage then on_stage("Searching Standard Ebooks...") end
    return fetch_standard_ebooks(ctx, "search", query, se_email, 12)
  end

  -- Source == "all": merged multi-source search
  local buckets, failed, okCount, total, hasNext, firstErr = {}, {}, 0, 0, false, nil
  local function run(name, fn)
    if on_stage then on_stage("Searching " .. name .. "...") end
    local r, e = fn()
    if r then
      okCount = okCount + 1
      buckets[#buckets + 1] = r.books
      total = total + (r.total or #r.books)
      if r.has_next then hasNext = true end
    else
      failed[#failed + 1] = name
      if not firstErr then firstErr = e end
    end
    if ctx.gc then ctx:gc() end
  end

  if #trim(se_email) > 0 then
    run("StdEbooks", function() return fetch_standard_ebooks(ctx, "search", query, se_email, 5) end)
  end
  run("Gutenberg", function() return fetch_gutenberg(ctx, "search", query, page, 7) end)
  run("Archive", function() return fetch_archive(ctx, "search", query, page, 6) end)
  run("Wikisource", function() return fetch_wikisource(ctx, "search", query, page, 5) end)

  if okCount == 0 then return nil, firstErr or "All book sources unreachable" end
  local warn = (#failed > 0) and ("Skipped: " .. table.concat(failed, ", ")) or ""
  return { books = merge_buckets(buckets, 18), total = total, has_next = hasNext, warning = warn }, nil
end

function M.fetch_topic(ctx, src, topic, page, se_email, on_stage)
  if type(topic) ~= "table" then return nil, "Invalid topic" end
  if src == "archive" then
    if on_stage then on_stage("Loading Archive: " .. topic.label .. "...") end
    return fetch_archive(ctx, "topic", topic.arc or topic.gut, page, 12)
  elseif src == "wikisource" then
    if on_stage then on_stage("Loading Wikisource: " .. topic.label .. "...") end
    return fetch_wikisource(ctx, "search", topic.gut, page, 10)
  elseif src == "standard_ebooks" then
    if on_stage then on_stage("Loading Standard Ebooks...") end
    return fetch_standard_ebooks(ctx, "topic", topic.gut, se_email, 12)
  end
  if on_stage then on_stage("Loading " .. topic.label .. "...") end
  return fetch_gutenberg(ctx, "topic", topic.gut, page, 12)
end

function M.fetch_chart(ctx, src, chart_id, page, se_email, on_stage)
  if chart_id == "canon" then
    return M.fetch_topic(ctx, src, { label = "Essential Canon", gut = "harvard classics", arc = "classics" }, page, se_email, on_stage)
  elseif chart_id == "short" then
    return M.fetch_topic(ctx, src, { label = "Short Reads", gut = "short stories", arc = "short stories" }, page, se_email, on_stage)
  end
  local kind = (chart_id == "recent") and "recent" or "popular"
  local eff = (src == "all" or not src) and "gutenberg" or src
  if eff == "archive" then
    if on_stage then on_stage("Loading Internet Archive...") end
    return fetch_archive(ctx, kind, "", page, 12)
  elseif eff == "wikisource" then
    if on_stage then on_stage("Loading Wikisource Featured...") end
    return fetch_wikisource(ctx, kind, "", page, 10)
  elseif eff == "standard_ebooks" then
    if on_stage then on_stage("Loading Standard Ebooks...") end
    return fetch_standard_ebooks(ctx, kind, "", se_email, 12)
  end
  if on_stage then on_stage("Loading Project Gutenberg...") end
  return fetch_gutenberg(ctx, kind, "", page, 12)
end

return M

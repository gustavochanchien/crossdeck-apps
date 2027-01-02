-- lib/mangadex.lua: Lean MangaDex API v5 client for CrossDeck Neko-Lite.
local M = {}

M.UA = "CrossDeck-NekoLite/1.0"
M.HEADERS = { ["User-Agent"] = M.UA, ["Accept"] = "application/json" }
M.IMG_HEADERS = { ["User-Agent"] = M.UA, ["Accept"] = "image/jpeg,image/png,image/webp,*/*" }

local MANGA_FILTER = {
  result = true,
  total = true,
  data = {
    {
      id = true,
      type = true,
      attributes = {
        title = true,
        altTitles = { { en = true } },
        year = true,
        status = true,
      },
    },
  },
}

local FEED_FILTER = {
  result = true,
  total = true,
  data = {
    {
      id = true,
      type = true,
      attributes = {
        volume = true,
        chapter = true,
        title = true,
        pages = true,
        externalUrl = true,
      },
    },
  },
}

local ATHOME_FILTER = {
  result = true,
  baseUrl = true,
  chapter = {
    hash = true,
    data = true,
    dataSaver = true,
  },
}

local TOTAL_FILTER = { result = true, total = true }

local function optStr(v)
  return (type(v) == "string" and #v > 0) and v or nil
end

function M.isUuid(id)
  if type(id) ~= "string" or #id ~= 36 then return false end
  return id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil
end

function M.isSafeHttps(url)
  if type(url) ~= "string" or #url < 12 or #url > 180 then return false end
  if url:sub(1, 8) ~= "https://" then return false end
  if url:find("[%z\1-\32\127-\255@?#\\]") then return false end
  local host = url:sub(9):match("^([^/]+)")
  if not host or not host:find(".", 1, true) then return false end
  if host:sub(1, 1) == "." or host:sub(-1) == "." then return false end
  return true
end

function M.isSafeHash(h)
  return type(h) == "string" and #h > 0 and #h <= 96 and h:match("^[%x%-_]+$") ~= nil
end

function M.isSafeFile(fn)
  if type(fn) ~= "string" or #fn == 0 or #fn > 128 then return false end
  if fn:sub(1, 1) == "." or fn:find("..", 1, true) then return false end
  if fn:find("[%z\1-\32\127-\255/\\%?#%%]") then return false end
  return true
end

function M.sanitizePath(raw, maxLen)
  maxLen = maxLen or 44
  local s = tostring(raw or "")
  local out, prevSp = {}, false
  for i = 1, #s do
    if #out >= maxLen then break end
    local b = s:byte(i)
    local bad = (b < 0x20 or b >= 0x7F or b == 47 or b == 92 or b == 58 or b == 42 or b == 63 or b == 34 or b == 60 or b == 62 or b == 124)
    if bad or b == 32 then
      if #out > 0 and not prevSp then
        out[#out + 1] = " "
        prevSp = true
      end
    else
      out[#out + 1] = string.char(b)
      prevSp = false
    end
  end
  local r = table.concat(out):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
  while r:find("..", 1, true) do r = r:gsub("%.%.", "_") end
  return (#r > 0) and r or "Untitled"
end

function M.chapterFilename(chNum, chId)
  local clean = tostring(chNum or ""):gsub("[^0-9%.]", ""):gsub("^%.+", ""):gsub("%.+$", "")
  if #clean == 0 then
    local sfx = tostring(chId or "00000000"):sub(1, 8)
    sfx = M.sanitizePath(sfx, 8)
    return "Ch_Oneshot_" .. sfx .. ".xtc"
  end
  local dot = clean:find(".", 1, true)
  local ip = dot and clean:sub(1, dot - 1) or clean
  local fp = dot and clean:sub(dot) or ""
  while #ip < 4 do ip = "0" .. ip end
  return "Ch_" .. ip .. fp .. ".xtc"
end

function M.seriesDir(mangaTitle)
  return "/Manga/" .. M.sanitizePath(mangaTitle, 44)
end

function M.chapterPath(mangaTitle, chNum, chId)
  return M.seriesDir(mangaTitle) .. "/" .. M.chapterFilename(chNum, chId)
end

function M.chapterLabel(ch)
  local n = optStr(ch and ch.chapter)
  return n and ("Ch. " .. n) or "Oneshot"
end

function M.ensureWifi(ctx)
  if not ctx.net then return false, "Network unavailable" end
  if ctx.net.keep_wifi then pcall(ctx.net.keep_wifi, ctx.net, 180000) end
  local st = ctx.net.status and ctx.net:status()
  if st and st.connected then return true end
  if not ctx.net.connect then return false, "No Wi-Fi connection" end
  local ok, reason = ctx.net:connect(15000)
  if ok then
    if ctx.net.keep_wifi then pcall(ctx.net.keep_wifi, ctx.net, 180000) end
    return true
  end
  if reason == "no_saved_wifi" then return false, "No saved Wi-Fi (set in Settings)" end
  if reason == "low_memory" or reason == "low_memory_wifi" then return false, "Low RAM (Wi-Fi); retry" end
  if reason == "permission_denied" then return false, "Network permission denied" end
  return false, "Wi-Fi connection timed out"
end

local function decodeBody(ctx, r)
  if type(r.json) == "table" then return r.json end
  if type(r.body) ~= "string" or #r.body == 0 then return nil, "Empty response" end
  local ok, d = pcall(ctx.json.decode, r.body)
  if not ok or type(d) ~= "table" then
    ok, d = pcall(ctx.json.decode, ctx.json, r.body)
  end
  if ok and type(d) == "table" then return d end
  return nil, "Invalid JSON"
end

local function apiGet(ctx, url, filter, maxItems)
  local okW, errW = M.ensureWifi(ctx)
  if not okW then return nil, errW end
  if ctx.gc then ctx:gc() end
  local resp
  ctx.net:request({
    url = url,
    method = "GET",
    headers = M.HEADERS,
    timeout_ms = 18000,
    json_filter = filter,
    max_items = maxItems,
  }, function(_, r) resp = r end)
  if not resp then return nil, "No response from MangaDex" end
  if resp.error == "low_memory" or resp.error == "low_memory_tls" then return nil, "Low RAM (TLS); retry" end
  if resp.error == "low_memory_body" then return nil, "Low RAM (HTTP); retry" end
  if resp.error == "low_memory_json" then return nil, "Low RAM (JSON); retry" end
  if resp.error == "low_memory_wifi" then return nil, "Low RAM (Wi-Fi); retry" end
  if resp.error == "no_network" then return nil, "No Wi-Fi connection" end
  local st = tonumber(resp.status) or 0
  if st == 429 then return nil, "Rate-limited (429). Wait & retry." end
  if not resp.ok or st < 200 or st >= 300 then
    return nil, optStr(resp.error) or ("HTTP " .. tostring(st))
  end
  if ctx.gc then ctx:gc() end
  local data, derr = decodeBody(ctx, resp)
  resp = nil
  if not data then return nil, derr or "Invalid response" end
  return data
end

local function pickTitle(attrs)
  local t = type(attrs.title) == "table" and attrs.title or nil
  if t then
    local en = optStr(t.en)
    if en then return en end
    local jaro = optStr(t["ja-ro"]) or optStr(t["en-us"])
    if jaro then return jaro end
  end
  if type(attrs.altTitles) == "table" then
    for _, alt in ipairs(attrs.altTitles) do
      if type(alt) == "table" then
        local en = optStr(alt.en)
        if en then return en end
      end
    end
  end
  if t then
    for _, v in pairs(t) do
      local s = optStr(v)
      if s then return s end
    end
  end
  return nil
end

local function parseMangaList(d, offset)
  local out = {}
  local arr = type(d.data) == "table" and d.data or {}
  for _, row in ipairs(arr) do
    if type(row) == "table" and row.type == "manga" and M.isUuid(row.id) and type(row.attributes) == "table" then
      local a = row.attributes
      local title = pickTitle(a)
      if title then
        out[#out + 1] = {
          id = row.id,
          title = title:sub(1, 120),
          year = tonumber(a.year) or 0,
          status = optStr(a.status) or "",
        }
      end
    end
  end
  return { items = out, total = tonumber(d.total) or #out, offset = offset }
end

local function urlEnc(ctx, s)
  if ctx.url and ctx.url.encode then return ctx.url:encode(tostring(s)) end
  return tostring(s):gsub("([^%w%-_%.~])", function(c) return string.format("%%%02X", c:byte()) end)
end

function M.mangaReq(ctx, kind, query, offset)
  offset = math.max(0, math.floor(tonumber(offset) or 0))
  local url
  if kind == "search" then
    local q = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
    url = "https://api.mangadex.org/manga?limit=10&offset=" .. offset
      .. "&availableTranslatedLanguage%5B%5D=en&hasAvailableChapters=true"
      .. "&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive"
      .. "&order%5Brelevance%5D=desc&title=" .. urlEnc(ctx, q)
  else
    local ord = (kind == "latest") and "order%5BlatestUploadedChapter%5D=desc" or "order%5BfollowedCount%5D=desc"
    url = "https://api.mangadex.org/manga?limit=10&offset=" .. offset
      .. "&availableTranslatedLanguage%5B%5D=en&hasAvailableChapters=true"
      .. "&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive&" .. ord
  end
  return { url = url, headers = M.HEADERS, json_filter = MANGA_FILTER, max_items = 10 }
end

function M.parseMangaList(d, offset)
  return parseMangaList(d, math.max(0, math.floor(tonumber(offset) or 0)))
end

function M.chaptersReq(mangaId, offset, order)
  if not M.isUuid(mangaId) then return nil, "Invalid manga ID" end
  offset = math.max(0, math.floor(tonumber(offset) or 0))
  local ord = (order == "asc") and "asc" or "desc"
  local url = "https://api.mangadex.org/manga/" .. mangaId
    .. "/feed?translatedLanguage%5B%5D=en&includeEmptyPages=0&includeExternalUrl=0"
    .. "&contentRating%5B%5D=safe&contentRating%5B%5D=suggestive"
    .. "&order%5Bchapter%5D=" .. ord .. "&limit=15&offset=" .. offset
  return { url = url, headers = M.HEADERS, json_filter = FEED_FILTER, max_items = 15 }
end

function M.parseChapters(d, offset)
  offset = math.max(0, math.floor(tonumber(offset) or 0))
  local out = {}
  local arr = type(d.data) == "table" and d.data or {}
  for _, row in ipairs(arr) do
    if type(row) == "table" and row.type == "chapter" and M.isUuid(row.id) and type(row.attributes) == "table" then
      local a = row.attributes
      local pages = tonumber(a.pages) or 0
      if not optStr(a.externalUrl) and pages > 0 then
        out[#out + 1] = {
          id = row.id,
          chapter = optStr(a.chapter) or "",
          volume = optStr(a.volume) or "",
          title = (optStr(a.title) or ""):sub(1, 96),
          pages = math.floor(pages),
        }
      end
    end
  end
  return { items = out, total = tonumber(d.total) or #out, offset = offset, reason = (#out == 0 and offset == 0) and "empty" or nil }
end

function M.formatWebErr(res)
  if not res then return "No response from MangaDex" end
  if res.cancelled then return "Cancelled" end
  local e = res.error
  if e == "no_saved_wifi" then return "No saved Wi-Fi (set in Settings)" end
  if e == "wifi_timeout" then return "Wi-Fi connection timed out" end
  if e == "no_network" or e == "no_wifi" then return "No Wi-Fi connection" end
  if e == "low_memory" or e == "low_memory_tls" then return "Low RAM (TLS); retry" end
  if e == "low_memory_wifi" then return "Low RAM (Wi-Fi); retry" end
  if e == "low_memory_body" then return "Low RAM (HTTP); retry" end
  if e == "low_memory_json" then return "Low RAM (JSON); retry" end
  local st = tonumber(res.status) or 0
  if st == 429 then return "Rate-limited (429). Wait & retry." end
  if not res.ok or st < 200 or st >= 300 then
    return optStr(e) or (st > 0 and ("HTTP " .. tostring(st)) or "MangaDex request failed")
  end
  return nil
end

function M.search(ctx, query, offset)
  local req = M.mangaReq(ctx, "search", query, offset)
  local d, err = apiGet(ctx, req.url, req.json_filter, req.max_items)
  if not d then return nil, err end
  return M.parseMangaList(d, offset)
end

function M.popular(ctx, offset, mode)
  local req = M.mangaReq(ctx, mode or "popular", "", offset)
  local d, err = apiGet(ctx, req.url, req.json_filter, req.max_items)
  if not d then return nil, err end
  return M.parseMangaList(d, offset)
end

function M.chapters(ctx, mangaId, offset, order)
  local req, rerr = M.chaptersReq(mangaId, offset, order)
  if not req then return nil, rerr end
  local d, err = apiGet(ctx, req.url, req.json_filter, req.max_items)
  if not d then return nil, err end
  local parsed = M.parseChapters(d, offset)
  if #parsed.items == 0 and (tonumber(offset) or 0) == 0 then
    local pUrl = "https://api.mangadex.org/manga/" .. mangaId .. "/feed?translatedLanguage%5B%5D=en&limit=1"
    local pd = apiGet(ctx, pUrl, TOTAL_FILTER, 1)
    if pd and (tonumber(pd.total) or 0) > 0 then
      parsed.reason = "external_only"
    end
  end
  return parsed
end

function M.atHome(ctx, chapterId)
  if not M.isUuid(chapterId) then return nil, "Invalid chapter ID" end
  local url = "https://api.mangadex.org/at-home/server/" .. chapterId
  local d, err = apiGet(ctx, url, ATHOME_FILTER)
  if not d then return nil, err end
  local base = optStr(d.baseUrl)
  if base then base = base:gsub("/+$", "") end
  local ch = type(d.chapter) == "table" and d.chapter or nil
  local hash = ch and optStr(ch.hash) or nil
  if not M.isSafeHttps(base) or not M.isSafeHash(hash) then
    return nil, "Invalid MangaDex page server"
  end
  local full, saver = {}, {}
  for _, fn in ipairs(type(ch.data) == "table" and ch.data or {}) do
    if M.isSafeFile(fn) then full[#full + 1] = fn end
  end
  for _, fn in ipairs(type(ch.dataSaver) == "table" and ch.dataSaver or {}) do
    if M.isSafeFile(fn) then saver[#saver + 1] = fn end
  end
  if #full == 0 and #saver == 0 then return nil, "Chapter has no pages" end
  return { baseUrl = base, hash = hash, data = full, dataSaver = saver }
end

function M.pageCount(ah, dataSaver)
  if not ah then return 0 end
  if dataSaver and #ah.dataSaver > 0 then return #ah.dataSaver end
  return (#ah.data > 0) and #ah.data or #ah.dataSaver
end

function M.pageUrl(ah, idx, dataSaver)
  if not ah then return nil end
  if dataSaver and ah.dataSaver[idx] then
    return ah.baseUrl .. "/data-saver/" .. ah.hash .. "/" .. ah.dataSaver[idx]
  end
  if ah.data[idx] then
    return ah.baseUrl .. "/data/" .. ah.hash .. "/" .. ah.data[idx]
  end
  if ah.dataSaver[idx] then
    return ah.baseUrl .. "/data-saver/" .. ah.hash .. "/" .. ah.dataSaver[idx]
  end
  return nil
end

function M.fallbackUrl(ah, idx, dataSaver)
  if not ah then return nil end
  if dataSaver then
    if #ah.dataSaver > 0 and ah.data[idx] then
      return ah.baseUrl .. "/data/" .. ah.hash .. "/" .. ah.data[idx]
    end
    return nil
  end
  if #ah.data > 0 and ah.dataSaver[idx] then
    return ah.baseUrl .. "/data-saver/" .. ah.hash .. "/" .. ah.dataSaver[idx]
  end
  return nil
end

return M

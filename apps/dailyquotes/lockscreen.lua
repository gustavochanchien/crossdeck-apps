-- Daily Quotes Lockscreen for CrossDeck
local W, H = 480, 800

local FALLBACK = {
  { "A reader lives a thousand lives before he dies.", "George R.R. Martin" },
  { "Not all those who wander are lost.", "J.R.R. Tolkien" },
  { "Simplicity is the ultimate sophistication.", "Leonardo da Vinci" },
  { "Books are a uniquely portable magic.", "Stephen King" },
}

local function wrap_lines(g, text, font_name, max_w)
  local out, line = {}, ""
  for word in tostring(text):gmatch("%S+") do
    local cand = (line == "") and word or (line .. " " .. word)
    local w = 0
    pcall(function() w = g:measure(cand, { font = font_name }) end)
    if w == 0 then w = #cand * 12 end
    if line ~= "" and w > max_w then out[#out + 1] = line; line = word else line = cand end
  end
  if line ~= "" then out[#out + 1] = line end
  return out
end

function on_load(ctx)
  pcall(function()
    local d = ctx.device:display()
    if d and d.w and d.h then W, H = d.w, d.h end
  end)
end

function on_draw(ctx, g)
  g:clear(0)
  local quote, author = FALLBACK[1][1], FALLBACK[1][2]
  local ok, raw = pcall(function() return ctx.storage:read("current.txt") end)
  if ok and type(raw) == "string" and #raw > 0 then
    local q, a = raw:match("^(.-)\n%-%-%-\n(.*)$")
    if q and #q > 0 then quote, author = q, a end
  end

  local tstr = ""
  pcall(function()
    local n = ctx.clock:now()
    if n and n.valid ~= false then tstr = string.format("%02d:%02d", n.hour or 0, n.minute or 0) end
  end)
  if #tstr > 0 then
    g:text(W // 2, 46, tstr, { font = "large", align = "center", bold = true })
  end

  g:round_rect(28, 120, W - 56, H - 220, 14, { thickness = 2 })
  local lines = wrap_lines(g, quote, "large", W - 104)
  local sy = H // 2 - (#lines * 36) // 2 - 20
  for i, ln in ipairs(lines) do
    if i <= 10 then g:text(W // 2, sy + (i - 1) * 36, ln, { font = "large", align = "center" }) end
  end
  g:line(W // 2 - 50, H - 176, W // 2 + 50, H - 176, { thickness = 2 })
  g:text(W // 2, H - 150, "— " .. author, { font = "medium", align = "center", bold = true })
  pcall(function() if ctx.lock and ctx.lock.done then ctx.lock:done() end end)
end

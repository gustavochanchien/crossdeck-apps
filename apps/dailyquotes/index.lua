-- Daily Quotes for CrossDeck (Lua XTApp)
-- Ported from CrossDeck DailyQuotesActivity: curated quotes, daily pick, custom add, favourites & lockscreen.

local W, H = 480, 800

local BUILTIN = {
  { "A reader lives a thousand lives before he dies. The man who never reads lives only one.", "George R.R. Martin" },
  { "Not all those who wander are lost.", "J.R.R. Tolkien" },
  { "The only true wisdom is in knowing you know nothing.", "Socrates" },
  { "We are what we repeatedly do. Excellence, then, is not an act, but a habit.", "Will Durant" },
  { "Happiness can be found even in the darkest of times, if one only remembers to turn on the light.", "Albus Dumbledore" },
  { "It is not down on any map; true places never are.", "Herman Melville" },
  { "So many books, so little time.", "Frank Zappa" },
  { "The impediment to action advances action. What stands in the way becomes the way.", "Marcus Aurelius" },
  { "Stay hungry, stay foolish.", "Stewart Brand" },
  { "Simplicity is the ultimate sophistication.", "Leonardo da Vinci" },
  { "There is no friend as loyal as a book.", "Ernest Hemingway" },
  { "In the middle of difficulty lies opportunity.", "Albert Einstein" },
  { "To read without reflecting is like eating without digesting.", "Edmund Burke" },
  { "Everything you can imagine is real.", "Pablo Picasso" },
  { "Waste no more time arguing about what a good man should be. Be one.", "Marcus Aurelius" },
  { "A room without books is like a body without a soul.", "Marcus Tullius Cicero" },
  { "The best time to plant a tree was 20 years ago. The second best time is now.", "Chinese Proverb" },
  { "It does not matter how slowly you go as long as you do not stop.", "Confucius" },
  { "Luck is what happens when preparation meets opportunity.", "Seneca" },
  { "Books are a uniquely portable magic.", "Stephen King" },
  { "Knowing yourself is the beginning of all wisdom.", "Aristotle" },
  { "Do what you can, with what you have, where you are.", "Theodore Roosevelt" },
  { "Reading is to the mind what exercise is to the body.", "Joseph Addison" },
  { "We suffer more often in imagination than in reality.", "Seneca" },
  { "The secret of getting ahead is getting started.", "Mark Twain" },
  { "Silence is a source of great strength.", "Lao Tzu" },
  { "One must still have chaos in oneself to be able to give birth to a dancing star.", "Friedrich Nietzsche" },
  { "Where there is love there is life.", "Mahatma Gandhi" },
  { "Well done is better than well said.", "Benjamin Franklin" },
  { "The journey of a thousand miles begins with a single step.", "Lao Tzu" },
  { "Beware the barrenness of a busy life.", "Socrates" },
  { "A mind needs books as a sword needs a whetstone, if it is to keep its edge.", "George R.R. Martin" },
  { "Make each day your masterpiece.", "John Wooden" },
  { "No man ever steps in the same river twice.", "Heraclitus" },
  { "What we think, we become.", "Buddha" },
  { "Act as if what you do makes a difference. It does.", "William James" },
  { "Outside of a dog, a book is a man's best friend. Inside of a dog it's too dark to read.", "Groucho Marx" },
  { "He who has a why to live can bear almost any how.", "Friedrich Nietzsche" },
  { "You miss 100% of the shots you don't take.", "Wayne Gretzky" },
  { "The unexamined life is not worth living.", "Socrates" },
}

local S = nil
local idx = 1
local bar_sel = 1 -- 1=Random, 2=Fav/Unfav, 3=Add, 4=Lockscreen
local show_favs_only = false

local function all_quotes()
  local out = {}
  for _, q in ipairs(BUILTIN) do out[#out + 1] = q end
  if S and type(S.custom) == "table" then
    for _, q in ipairs(S.custom) do
      if type(q) == "table" and q[1] then out[#out + 1] = q end
    end
  end
  return out
end

local function is_fav(i)
  return S and type(S.favs) == "table" and S.favs[tostring(i)] == true
end

local function day_index(ctx, total)
  local d = 1
  pcall(function()
    local now = ctx.clock:now()
    if now and now.year then d = now.year * 366 + now.month * 31 + now.day end
  end)
  return ((d - 1) % math.max(1, total)) + 1
end

local function is_lock(ctx)
  local ok, v = pcall(function() return ctx.lockscreen and ctx.lockscreen:is_default() end)
  return ok and v == true
end

local function save_quote_for_lock(ctx, q)
  pcall(function()
    ctx.storage:write("current.txt", (q[1] or "") .. "\n---\n" .. (q[2] or ""))
  end)
end

local function wrap_lines(g, text, font_name, max_w)
  local out = {}
  local line = ""
  for word in tostring(text):gmatch("%S+") do
    local cand = (line == "") and word or (line .. " " .. word)
    local w = 0
    pcall(function() w = g:measure(cand, { font = font_name }) end)
    if w == 0 then w = #cand * 12 end
    if line ~= "" and w > max_w then
      out[#out + 1] = line
      line = word
    else
      line = cand
    end
  end
  if line ~= "" then out[#out + 1] = line end
  return out
end

local function step(ctx, delta)
  local list = all_quotes()
  if #list == 0 then return end
  idx = ((idx - 1 + delta) % #list) + 1
  S.idx = idx
  save_quote_for_lock(ctx, list[idx])
  pcall(function() ctx:save_state() end)
end

local function draw_btn(g, x, y, w, h, label, focused)
  if focused then
    g:round_rect(x, y, w, h, 8, { fill = true, color = "light_gray" })
    g:round_rect(x, y, w, h, 8, { thickness = 2, color = 1 })
    g:text(x + w // 2, y + h // 2, label, { font = "small", align = "center", valign = "middle", color = 1, bold = true })
  else
    g:round_rect(x, y, w, h, 8, { thickness = 1 })
    g:text(x + w // 2, y + h // 2, label, { font = "small", align = "center", valign = "middle", bold = true })
  end
end

local function buttons(ctx)
  return {
    "Random",
    is_fav(idx) and "Unstar" or "Star",
    "Add",
    is_lock(ctx) and "Lock: On" or "Lock",
  }
end

local function run_bar(ctx, k)
  local list = all_quotes()
  if k == 1 then
    if #list > 1 then
      local nxt = math.random(#list)
      if nxt == idx then nxt = (nxt % #list) + 1 end
      idx = nxt; S.idx = idx
      save_quote_for_lock(ctx, list[idx])
      pcall(function() ctx:save_state() end)
    end
  elseif k == 2 then
    S.favs = S.favs or {}
    local key = tostring(idx)
    S.favs[key] = not S.favs[key]
    pcall(function() ctx:save_state() end)
  elseif k == 3 then
    pcall(function()
      ctx.input:text({ title = "Add Quote", text = "", max_bytes = 220 }, function(_, txt)
        if type(txt) == "string" and #txt > 2 then
          S.custom = S.custom or {}
          S.custom[#S.custom + 1] = { txt, "My Quote" }
          local all = all_quotes()
          idx = #all; S.idx = idx
          save_quote_for_lock(ctx, all[idx])
          pcall(function() ctx:save_state() end)
          ctx:invalidate()
        end
      end)
    end)
  elseif k == 4 then
    save_quote_for_lock(ctx, list[idx] or BUILTIN[1])
    if is_lock(ctx) then
      pcall(function() ctx.lockscreen:clear_default() end)
      pcall(function() ctx.dialog:toast("Lockscreen disabled") end)
    else
      pcall(function() ctx.lockscreen:set_default(3600) end)
      pcall(function() ctx.dialog:toast("Daily Quotes lockscreen enabled!") end)
    end
  end
end

function on_load(ctx)
  pcall(function()
    local d = ctx.device:display()
    if d and d.w and d.h then W, H = d.w, d.h end
  end)
  pcall(function() math.randomseed(ctx.clock:millis() + (ctx.clock:now().epoch_sec or 0)) end)
  S = ctx.state
  if type(S) ~= "table" then ctx.state = {}; S = ctx.state end
  if type(S.favs) ~= "table" then S.favs = {} end
  if type(S.custom) ~= "table" then S.custom = {} end
  local list = all_quotes()
  idx = tonumber(S.idx) or day_index(ctx, #list)
  if idx < 1 or idx > #list then idx = 1 end
  save_quote_for_lock(ctx, list[idx])
end

function on_draw(ctx, g)
  g:clear(0)
  local list = all_quotes()
  if idx < 1 or idx > #list then idx = 1 end
  local q = list[idx] or BUILTIN[1]

  g:text(24, 18, "Daily Quotes", { font = "large", bold = true })
  local tag = (is_fav(idx) and "* " or "") .. idx .. " / " .. #list
  g:text(W - 24, 24, tag, { font = "small", align = "right", bold = true })
  g:line(20, 62, W - 20, 62, { thickness = 2 })

  -- Quote Card
  local cx, cy, cw, ch = 24, 100, W - 48, H - 252
  g:round_rect(cx, cy, cw, ch, 14, { thickness = 2 })
  g:text(cx + 22, cy + 16, "\"", { font = "large", bold = true })

  local lines = wrap_lines(g, q[1], "large", cw - 48)
  local lh = 34
  local total_h = #lines * lh
  local sy = cy + (ch - total_h) // 2 - 20
  for i, ln in ipairs(lines) do
    if i <= 10 then
      g:text(W // 2, sy + (i - 1) * lh, ln, { font = "large", align = "center" })
    end
  end

  g:line(W // 2 - 50, cy + ch - 76, W // 2 + 50, cy + ch - 76, { thickness = 2 })
  g:text(W // 2, cy + ch - 52, "— " .. (q[2] or ""), { font = "medium", align = "center", bold = true })

  -- Bottom Action Bar
  local bs = buttons(ctx)
  local bar_y, bar_h = H - 104, 52
  local bw = (W - 32 - 3 * 8) // 4
  for k, lbl in ipairs(bs) do
    draw_btn(g, 16 + (k - 1) * (bw + 8), bar_y, bw, bar_h, lbl, bar_sel == k)
  end
  g:text(W // 2, H - 30, "Up/Down: prev/next  ·  Left/Right: menu  ·  OK: select", { font = "small", align = "center" })
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      return ev.phase ~= "up" and ev.phase ~= nil
    end
    if ev.phase == "up" or ev.phase == "release" then return true end
    if ev.key == "up" then step(ctx, -1)
    elseif ev.key == "down" then step(ctx, 1)
    elseif ev.key == "left" then bar_sel = ((bar_sel - 2) % 4) + 1
    elseif ev.key == "right" then bar_sel = (bar_sel % 4) + 1
    elseif ev.key == "ok" then run_bar(ctx, bar_sel) end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    local bar_y, bar_h = H - 104, 52
    if y >= bar_y and y < bar_y + bar_h then
      local bw = (W - 32 - 3 * 8) // 4
      local k = (x - 16) // (bw + 8) + 1
      if k >= 1 and k <= 4 then bar_sel = k; run_bar(ctx, k); ctx:invalidate(); return true end
    else
      step(ctx, (x < W // 2) and -1 or 1)
      ctx:invalidate()
      return true
    end
  end
  return false
end

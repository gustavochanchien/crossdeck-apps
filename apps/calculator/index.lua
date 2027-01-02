-- Calculator for CrossDeck (Lua XTApp)
-- Ported from CrossDeck CalcEngine.h: recursive-descent parser + 5x6 keypad + history.

local W, H = 480, 800

local KEYS = {
  { "sqrt(", "sin(", "cos(", "tan(", "ln(" },
  { "(",     ")",    "^",    "%",    "pi"  },
  { "7",     "8",    "9",    "/",    "DEL" },
  { "4",     "5",    "6",    "*",    "CLR" },
  { "1",     "2",    "3",    "-",    "ANS" },
  { "0",     ".",    "+",    "=",    "="   },
}
local ROWS, COLS = 6, 5
local PAD_X, PAD_Y = 16, 290
local GAP = 8
local CW = (W - 2 * PAD_X - (COLS - 1) * GAP) // COLS
local CH = 72

local S = nil
local kr, kc = 3, 1 -- focused keypad row/col
local expr = ""
local result_txt = "0"
local err_txt = nil

-- Recursive-descent expression parser (matching CrossDeck CalcEngine.h)
local function eval_expr(src, last_ans)
  local pos, len, err = 1, #src, nil
  local function skip() while pos <= len and src:sub(pos, pos):match("%s") do pos = pos + 1 end end
  local function match_ch(ch)
    skip()
    if pos <= len and src:sub(pos, pos) == ch then pos = pos + 1; return true end
    return false
  end
  local function match_word(w)
    skip()
    if src:sub(pos, pos + #w - 1) == w then pos = pos + #w; return true end
    return false
  end

  local parse_expr, parse_term, parse_power, parse_unary, parse_primary

  parse_primary = function()
    skip()
    if match_ch("(") then
      local v = parse_expr()
      if not match_ch(")") then err = "Missing )" end
      return v
    elseif match_word("sqrt(") then
      local x = parse_expr()
      if not match_ch(")") then err = "Missing )" elseif x < 0 then err = "Domain err" else return math.sqrt(x) end
      return 0
    elseif match_word("sin(") then
      local x = parse_expr()
      if not match_ch(")") then err = "Missing )" else return math.sin(math.rad(x)) end
      return 0
    elseif match_word("cos(") then
      local x = parse_expr()
      if not match_ch(")") then err = "Missing )" else return math.cos(math.rad(x)) end
      return 0
    elseif match_word("tan(") then
      local x = parse_expr()
      if not match_ch(")") then err = "Missing )" else return math.tan(math.rad(x)) end
      return 0
    elseif match_word("ln(") then
      local x = parse_expr()
      if not match_ch(")") then err = "Missing )" elseif x <= 0 then err = "Domain err" else return math.log(x) end
      return 0
    elseif match_word("ANS") then
      return last_ans or 0
    elseif match_word("pi") then
      return math.pi
    else
      local num = src:sub(pos):match("^%d+%.?%d*") or src:sub(pos):match("^%.%d+")
      if not num then err = "Syntax error"; return 0 end
      pos = pos + #num
      return tonumber(num) or 0
    end
  end

  parse_unary = function()
    if match_ch("+") then return parse_unary() end
    if match_ch("-") then return -parse_unary() end
    return parse_primary()
  end

  parse_power = function()
    local base = parse_unary()
    if not err and match_ch("^") then
      local exp = parse_power()
      return base ^ exp
    end
    return base
  end

  parse_term = function()
    local v = parse_power()
    while not err do
      if match_ch("*") then v = v * parse_power()
      elseif match_ch("/") then
        local d = parse_power()
        if d == 0 then err = "Div by 0"; return 0 end
        v = v / d
      elseif match_ch("%") then
        local d = parse_power()
        if d == 0 then err = "Div by 0"; return 0 end
        v = v % d
      else break end
    end
    return v
  end

  parse_expr = function()
    local v = parse_term()
    while not err do
      if match_ch("+") then v = v + parse_term()
      elseif match_ch("-") then v = v - parse_term()
      else break end
    end
    return v
  end

  skip()
  if pos > len then return false, 0, "Empty" end
  local v = parse_expr()
  skip()
  if err then return false, 0, err end
  if pos <= len then return false, 0, "Syntax error" end
  if v ~= v or v == math.huge or v == -math.huge then return false, 0, "Math error" end
  if math.abs(v) < 1e-12 then v = 0 end
  return true, v, string.format("%.10g", v)
end

local function press_key(ctx, k)
  err_txt = nil
  if k == "CLR" then
    expr = ""
    result_txt = "0"
  elseif k == "DEL" then
    if #expr > 0 then expr = expr:sub(1, #expr - 1) end
  elseif k == "=" then
    if #expr == 0 then return end
    local ok, val, out = eval_expr(expr, S.ans or 0)
    if ok then
      S.ans = val
      result_txt = out
      S.hist = S.hist or {}
      table.insert(S.hist, 1, expr .. " = " .. out)
      if #S.hist > 4 then table.remove(S.hist) end
      pcall(function() ctx:save_state() end)
    else
      err_txt = out
    end
  else
    if #expr < 48 then expr = expr .. k end
  end
end

function on_load(ctx)
  pcall(function()
    local d = ctx.device:display()
    if d and d.w and d.h then W, H = d.w, d.h end
  end)
  S = ctx.state
  if type(S) ~= "table" then ctx.state = {}; S = ctx.state end
  if type(S.ans) ~= "number" then S.ans = 0 end
  if type(S.hist) ~= "table" then S.hist = {} end
  result_txt = string.format("%.10g", S.ans)
end

function on_draw(ctx, g)
  g:clear(0)
  g:text(20, 14, "Calculator", { font = "large", bold = true })
  g:text(W - 20, 20, "DEG  ·  ANS=" .. string.format("%.6g", S.ans or 0), { font = "small", align = "right" })
  g:line(16, 52, W - 16, 52, { thickness = 2 })

  -- History (last 3 calculations)
  local hy = 60
  for i = 1, math.min(3, #(S.hist or {})) do
    g:text(W - 22, hy + (i - 1) * 24, S.hist[i], { font = "small", align = "right" })
  end

  -- Display box
  g:round_rect(16, 142, W - 32, 128, 10, { thickness = 2 })
  g:text(W - 28, 158, (#expr > 0) and expr or "0", { font = "medium", align = "right" })
  g:line(28, 204, W - 28, 204, { thickness = 1 })
  g:text(W - 28, 218, err_txt or result_txt, { font = "large", align = "right", bold = true })

  -- 6x5 Keypad (row 6 cols 4..5 merged into wide '=' button)
  for r = 1, ROWS do
    for c = 1, COLS do
      if r == 6 and c == 5 then
        -- covered by wide '='
      else
        local x = PAD_X + (c - 1) * (CW + GAP)
        local y = PAD_Y + (r - 1) * (CH + GAP)
        local w = (r == 6 and c == 4) and (2 * CW + GAP) or CW
        local focused = (kr == r and (kc == c or (r == 6 and c == 4 and kc == 5)))
        local lbl = KEYS[r][c]
        if focused then
          g:round_rect(x, y, w, CH, 8, { fill = true, color = "light_gray" })
          g:round_rect(x, y, w, CH, 8, { thickness = 2, color = 1 })
          g:text(x + w // 2, y + CH // 2, lbl, { font = "medium", align = "center", valign = "middle", color = 1, bold = true })
        else
          g:round_rect(x, y, w, CH, 8, { thickness = (lbl == "=") and 3 or 1 })
          g:text(x + w // 2, y + CH // 2, lbl, { font = "medium", align = "center", valign = "middle", bold = (lbl == "=") })
        end
      end
    end
  end
  g:text(W // 2, H - 24, "Arrows: move  ·  OK: press  ·  Back: exit", { font = "small", align = "center" })
end

function on_input(ctx, ev)
  if type(ev) ~= "table" then return false end
  if ev.type == "key" then
    if ev.key == "back" then
      return ev.phase ~= "up" and ev.phase ~= nil
    end
    if ev.phase == "up" or ev.phase == "release" then return true end
    if ev.key == "left" then
      if kr == 6 and kc == 5 then kc = 3 else kc = ((kc - 2) % COLS) + 1 end
    elseif ev.key == "right" then
      if kr == 6 and kc == 4 then kc = 1 else kc = (kc % COLS) + 1 end
    elseif ev.key == "up" then
      kr = ((kr - 2) % ROWS) + 1
    elseif ev.key == "down" then
      kr = (kr % ROWS) + 1
    elseif ev.key == "ok" then
      press_key(ctx, KEYS[kr][kc])
    end
    ctx:invalidate()
    return true
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.phase == "up" then
    local x, y = ev.x or 0, ev.y or 0
    if x >= PAD_X and y >= PAD_Y then
      local r = (y - PAD_Y) // (CH + GAP) + 1
      local c = (x - PAD_X) // (CW + GAP) + 1
      if r >= 1 and r <= ROWS and c >= 1 and c <= COLS then
        kr, kc = r, c
        press_key(ctx, KEYS[r][c])
        ctx:invalidate()
        return true
      end
    end
  end
  return false
end

local W, H, DAY, MAX_WAKE_S, SLACK_S = 480, 800, 86400, 3600, 120
local pending, holding = false, false

local function read(name)
  local st = ctx.storage
  if not st then return nil end
  local ok, s = pcall(st.read, st, name)
  return (ok and type(s) == 'string') and s or nil
end
local function write_s(name, s)
  local st = ctx.storage
  if st then pcall(st.write, st, name, s) end
end
local function font(n) return ctx.fonts and ctx.fonts[n] end
local function line_h(n)
  local f = font(n)
  return (f and tonumber(f.line_height)) or (n == 'large' and 30 or n == 'small' and 20 or 24)
end
local function width(f, s)
  if f then
    local ok, w = pcall(f.measure, f, s)
    if ok and type(w) == 'number' then return w end
  end
  return #s * 11
end
local function wrap(s, f, maxw)
  local out, line = {}, ''
  for word in s:gmatch('[^ \t]+') do
    local cand = line == '' and word or (line .. ' ' .. word)
    if line ~= '' and width(f, cand) > maxw then out[#out + 1] = line; line = word else line = cand end
  end
  out[#out + 1] = line
  return out
end

local DAYS = { 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday' }
local MONTHS = { 'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December' }

local function clock()
  local clk = ctx.clock
  local ok, t = clk and pcall(clk.now, clk) or false, nil
  if not ok or type(t) ~= 'table' or not tonumber(t.epoch_sec) then return nil, 0 end
  local e, off = math.floor(tonumber(t.epoch_sec)), 0
  if tonumber(t.hour) then
    local wall = tonumber(t.hour) * 3600 + (tonumber(t.minute) or 0) * 60 + (tonumber(t.second) or 0)
    off = (wall - e % DAY) % DAY
    if off > 50400 then off = off - DAY end
    off = math.floor(off / 900 + 0.5) * 900
  end
  return e, off
end
local function local_day()
  local e, off = clock()
  return e and (e + off) // DAY or nil
end
local function kv(s)
  local t = {}
  for k, v in (s or ''):gmatch('([%w_]+)=([^\n]*)') do t[k] = v end
  return t
end
local function synced_text(at)
  local e, off = clock()
  if not e or not at then return nil end
  local days = (e + off) // DAY - (at + off) // DAY
  local hm = string.format('%02d:%02d', (at + off) % DAY // 3600, (at + off) % 3600 // 60)
  if days <= 0 then return 'synced ' .. hm end
  return days == 1 and ('synced yesterday ' .. hm) or ('synced ' .. days .. ' days ago')
end

local function try_sync(key, every)
  if not ctx.net or not key:find(':', 1, true) then return end
  local e, at = clock(), tonumber(read('remote_synced.txt'))
  if not e or every <= 0 or (at and e - at < every - SLACK_S) then return end
  local R
  local env = {
    kit = { read = read, write = write_s, refresh = function() end },
    changed = function()
      if not pending or R.busy() then return end
      pending = false
      for _, l in ipairs(R.lists()) do
        if ((l.acc or l.src) .. ':' .. tostring(l.rid)) == key then
          local open = {}
          for _, it in ipairs(l.items) do if not it.done then open[#open + 1] = it.text end end
          write_s('lock.txt', l.name .. '\n' .. table.concat(open, '\n'))
        end
      end
      ctx:invalidate()
    end
  }
  local ok, mod = pcall(require, 'lib.remote')
  if not ok or type(mod) ~= 'function' then return end
  R = mod(env)
  R.load()
  if not R.configured() then return end
  local acc, rid = key:match('^(.-):(.*)$')
  pending = true
  pcall(R.sync, acc, rid)
  if not R.busy() then pending = false end
end

local function hold_if_early()
  local lk = ctx.lock
  if not (lk and lk.reason == 'timer') then return end
  local e, off = clock()
  if not e then return end
  local iv = tonumber(lk.interval_sec) or MAX_WAKE_S
  local rem = (iv - (e + off) % iv) % iv
  if rem == 0 or rem > SLACK_S then return end
  local ok, tm = pcall(ctx.after, ctx, (rem + 2) * 1000, function() holding = false; ctx:invalidate() end)
  holding = ok and tm ~= nil
end

local function today()
  local z = local_day()
  if not z then return '' end
  local wd = (z + 4) % 7 + 1
  z = z + 719468
  local era = z // 146097
  local doe = z - era * 146097
  local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
  local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
  local mp = (5 * doy + 2) // 153
  local m = mp < 10 and mp + 3 or mp - 9
  return DAYS[wd] .. ', ' .. (doy - (153 * mp + 2) // 5 + 1) .. ' ' .. MONTHS[m]
end

local function draw_inner(gg)
  gg:clear(0)
  local text = read('lock.txt') or ''
  local name, rest = text:match('^([^\n]*)\n?(.*)$')
  local fl, fm, fs = font('large'), font('medium'), font('small')
  gg:text(24, 24, today(), { font = fm })
  gg:text(24, 64, name or 'Tasks', { font = fl })
  gg:line(24, 104, W - 24, 104)
  local y, shown, items, day = 124, 0, {}, local_day()
  for line in ((rest or '') .. '\n'):gmatch('([^\n]*)\n') do
    local d, t = line:match('^(%d+)\t(.*)$')
    if d then
      if day and day >= tonumber(d) and t:match('%S') then items[#items + 1] = t end
    elseif line:match('%S') then items[#items + 1] = line end
  end
  local lh = line_h('large') + 4
  for _, it in ipairs(items) do
    local ls = wrap(it, fl, W - 96)
    local h = #ls * lh + 14
    if y + h > H - 50 then break end
    gg:rect(28, y + 4, 26, 26, { line_width = 3 })
    for j, l in ipairs(ls) do gg:text(70, y + (j - 1) * lh, l, { font = fl }) end
    y = y + h
    shown = shown + 1
  end
  if #items == 0 then gg:text(24, 140, 'Nothing to do.', { font = fl }) end
  if shown < #items then gg:text(24, H - 40, '+ ' .. (#items - shown) .. ' more', { font = fm }) end
  local key = kv(read('settings.txt')).lock or ''
  local s = key:find(':', 1, true) and synced_text(tonumber(read('remote_synced.txt')))
  if s then gg:text(W - 24 - width(fs, s), H - 32, s, { font = fs }) end
end

function on_draw(_, gg)
  if not gg then return end
  local ok, err = pcall(draw_inner, gg)
  if not ok then pcall(gg.text, gg, 10, 760, 'lock error: ' .. tostring(err):sub(1, 40)) end
  if not pending and not holding and ctx.lock then pcall(ctx.lock.done, ctx.lock) end
end

local function load_inner()
  local t = kv(read('settings.txt'))
  local key, every = t.lock or '', (tonumber(t.every) or 60) * 60
  local rem = key:find(':', 1, true) ~= nil
  try_sync(key, every)
  hold_if_early()
  local nxt = (rem and every > 0) and math.min(every, MAX_WAKE_S) or MAX_WAKE_S
  if ctx.lock then pcall(ctx.lock.set_interval, ctx.lock, nxt) end
end

function on_load() pcall(load_inner) end
function on_tick() end
function on_input() return false end

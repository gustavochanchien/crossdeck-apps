-- Lockscreen Studio thin router (~3.8 KB).
-- Keeps ONLY ONE UI module in RAM at a time (studio_home OR studio_sub OR widgets OR weather_net)
-- so ESP32-C3 stays comfortably under its ~85 KB Lua cap on every screen and during Wi-Fi ops.
local cfgMod = require("lib/cfg")

local st = {
  cfg = nil, screen = "home", sel = 1, editRow = 1,
  cityResults = {}, photoList = {}, statusLine = "", busy = false,
}
local activeUi = nil

local function netErr(pfx, err)
  if err == "no_saved_wifi" then return "No saved Wi-Fi (set in Settings)" end
  if err == "wifi_timeout" then return "Wi-Fi join timed out" end
  if err == "low_memory_wifi" then return "Low RAM (Wi-Fi); retry" end
  if err == "low_memory_body" then return "Low RAM (HTTP); retry" end
  if err == "low_memory_json" then return "Low RAM (JSON); retry" end
  if err == "low_memory_tls" then return "Low RAM (TLS); retry" end
  if err == "low_memory" then return "Low memory; retry" end
  if err == "permission_denied" then return "Network permission denied" end
  if err == "no_wifi" or err == "offline" or err == "no_network" then return "No Wi-Fi (connect in Settings)" end
  if err == "not_found" then return "City not found" end
  if err == "short" then return "Enter at least 2 letters" end
  return (err == "no_loc") and "Set location first" or (pfx .. ": " .. tostring(err))
end

local function unloadAllUi(ctx)
  st.photoList = {}
  if ctx.unload then
    ctx:unload("lib/studio_home")
    ctx:unload("lib/studio_sub")
    ctx:unload("lib/widgets")
    ctx:unload("lib/w_reading")
    ctx:unload("lib/w_sys")
    ctx:unload("lib/weather")
    ctx:unload("lib/weather_net")
  end
  activeUi = nil
  ctx:gc()
end

local function loadUiModule(ctx, modName)
  if activeUi ~= modName then
    if activeUi and ctx.unload then ctx:unload(activeUi) end
    activeUi = modName
    ctx:gc()
  end
  return require(modName)
end

local function runWeatherOp(ctx, op, arg)
  local w = require("lib/weather_net")
  local cfg = st.cfg
  if op == "ip" then
    local loc, err = w.locateByIp(ctx)
    if loc then
      cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = loc.lat, loc.lon, loc.city, "ip"
      local savedCity = loc.city
      loc = nil
      cfgMod.save(ctx, cfg)
      ctx:gc()
      local c = w.fetchForecast(ctx, cfg)
      ctx.dialog:toast(c and ("Saved " .. savedCity) or ("Saved " .. savedCity .. " (sync pending)"))
    else
      ctx.dialog:toast(netErr("IP error", err))
    end
  elseif op == "city" then
    local list, err = w.searchCity(ctx, arg)
    if list and #list > 0 then
      st.cityResults = list; st.screen = "city_pick"; st.sel = 1
    else
      ctx.dialog:toast(netErr("Lookup error", err))
    end
  elseif op == "now" then
    local c, err = w.fetchForecast(ctx, cfg)
    ctx.dialog:toast(c and ("Updated " .. #c.days .. "-day forecast") or netErr("Sync error", err))
  elseif op == "pick" and arg then
    cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = arg.lat, arg.lon, arg.city, "city"
    local savedCity = arg.city
    cfgMod.save(ctx, cfg)
    ctx:gc()
    local c = w.fetchForecast(ctx, cfg)
    ctx.dialog:toast(c and ("Saved " .. savedCity) or ("Saved " .. savedCity .. " (sync pending)"))
    st.screen = "weather"; st.sel = 1
  end
end

local function startNetOp(ctx, msg, op, arg)
  if st.busy then return end
  st.busy, st.statusLine = true, msg
  ctx:invalidate()
  local function exec()
    unloadAllUi(ctx)
    local ok, err = pcall(runWeatherOp, ctx, op, arg)
    if ctx.unload then
      ctx:unload("lib/weather_net")
      ctx:unload("lib/weather")
    end
    ctx:gc()
    st.busy, st.statusLine = false, ""
    if not ok then
      local es = tostring(err)
      ctx.dialog:toast(es:find("memory", 1, true) and "Low Lua RAM; retry" or ("Error: " .. es))
    end
    ctx:invalidate()
  end
  if ctx.after then ctx:after(40, exec) else exec() end
end

function on_load(ctx)
  st.cfg = cfgMod.load(ctx)
  cfgMod.recordBattery(ctx)
end

function on_draw(ctx, g)
  if not st.cfg then st.cfg = cfgMod.load(ctx) end
  if st.busy then
    local sw, sh = g:size()
    g:clear("white")
    local bw, bh = math.min(sw - 32, 360), 96
    local bx, by = math.floor((sw - bw) / 2), math.floor((sh - bh) / 2)
    g:round_rect(bx, by, bw, bh, 10, { fill = true, color = "light_gray" })
    g:round_rect(bx, by, bw, bh, 10, { thickness = 2, color = "black" })
    g:text(bx + 18, by + 20, "Weather Setup", { font = "large", bold = true, color = "black" })
    g:text(bx + 18, by + 56, st.statusLine, { font = "small", color = "black" })
    return
  end
  if st.screen == "preview" then
    unloadAllUi(ctx)
    require("lib/widgets").render(ctx, g, st.cfg, true)
    return
  end
  local mod = loadUiModule(ctx, (st.screen == "home") and "lib/studio_home" or "lib/studio_sub")
  mod.draw(ctx, g, st)
end

function on_input(ctx, ev)
  if not ev then return false end
  if st.screen == "preview" then
    if (ev.type == "key" and (ev.phase == "up" or ev.phase == "down" or not ev.phase)) or ev.gesture == "tap" then
      st.screen = "home"
      unloadAllUi(ctx)
      ctx:invalidate()
    end
    return true
  end
  if st.busy then return true end
  if st.screen == "home" then
    return loadUiModule(ctx, "lib/studio_home").input(ctx, ev, st)
  end
  return loadUiModule(ctx, "lib/studio_sub").input(ctx, ev, st, startNetOp)
end

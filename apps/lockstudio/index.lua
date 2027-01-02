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
  if ctx.web and ctx.web.fetch then
    local cfg = st.cfg
    local w = require("lib/weather_net")
    local url, tag, keepWifi, savedCity = nil, nil, false, nil
    if op == "ip" then
      tag, url, keepWifi = "ip1", "http://ip-api.com/json/?fields=status,lat,lon,city,region,countryCode", true
    elseif op == "city" then
      local q = tostring(arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
      if #q < 2 then ctx.dialog:toast(netErr("Lookup error", "short")); return end
      local enc = ctx.url and ctx.url:encode(q) or q:gsub(" ", "%%20")
      tag, url = "city", "http://geocoding-api.open-meteo.com/v1/search?name=" .. enc .. "&count=3&language=en&format=json"
    elseif op == "pick" and arg then
      cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = arg.lat, arg.lon, arg.city, "city"
      cfgMod.save(ctx, cfg)
      savedCity = arg.city
      st.screen, st.sel = "weather", 1
      tag, url = "forecast", w.forecastUrl(cfg)
    elseif op == "now" then
      local u, uerr = w.forecastUrl(cfg)
      if not u then ctx.dialog:toast(netErr("Sync error", uerr)); return end
      tag, url = "forecast", u
    end
    if ctx.unload then ctx:unload("lib/weather_net") end
    if not url then return end
    ctx.state._w = { screen = st.screen, sel = st.sel, q = (op == "city") and arg or nil, savedCity = savedCity }
    local ok, err = ctx.web:fetch({
      tag = tag, url = url, parse_json = true, timeout_ms = 12000, label = msg or "Syncing weather...", keep_wifi = keepWifi,
    })
    if not ok then ctx.state._w = nil; ctx.dialog:toast(netErr("Error", err)) end
    return
  end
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
  local w = ctx.state and ctx.state._w
  if type(w) == "table" and type(w.screen) == "string" then
    st.screen, st.sel = w.screen, tonumber(w.sel) or 1
  end
end

function on_web_result(ctx, res)
  if not st.cfg then st.cfg = cfgMod.load(ctx) end
  local meta = (ctx.state and ctx.state._w) or {}
  ctx.state._w = nil
  local cfg = st.cfg
  if res.cancelled then
    ctx.dialog:toast("Cancelled")
    ctx:invalidate()
    return
  end
  local w = require("lib/weather_net")
  local d = type(res.json) == "table" and res.json or nil
  local tag = res.tag
  if tag == "ip1" or tag == "ip2" then
    local loc = (res.ok and d) and ((tag == "ip1") and w.parseIpPrimary(d) or w.parseIpFallback(d)) or nil
    if loc then
      cfg.weather_lat, cfg.weather_lon, cfg.weather_city, cfg.weather_loc_mode = loc.lat, loc.lon, loc.city, "ip"
      cfgMod.save(ctx, cfg)
      local fUrl = w.forecastUrl(cfg)
      if ctx.unload then ctx:unload("lib/weather_net") end
      if fUrl then
        ctx.state._w = { screen = "weather", sel = meta.sel or 1, savedCity = loc.city }
        local ok = ctx.web:fetch({
          tag = "forecast", url = fUrl, parse_json = true, timeout_ms = 12000,
          label = "Syncing " .. loc.city .. "...", keep_wifi = false,
        })
        if ok then return end
        ctx.state._w = nil
      end
      ctx.dialog:toast("Saved " .. loc.city .. " (sync pending)")
    elseif tag == "ip1" and res.error ~= "no_saved_wifi" and res.error ~= "wifi_timeout" and res.error ~= "permission_denied" then
      if ctx.unload then ctx:unload("lib/weather_net") end
      ctx.state._w = { screen = meta.screen or "weather", sel = meta.sel or 1 }
      local ok = ctx.web:fetch({
        tag = "ip2", url = "http://ipwho.is/", parse_json = true, timeout_ms = 12000,
        label = "Detecting location (fallback)...", keep_wifi = true,
      })
      if ok then return end
      ctx.state._w = nil
      ctx.dialog:toast(netErr("IP error", res.error or "ip_fail"))
    else
      if ctx.unload then ctx:unload("lib/weather_net") end
      ctx.dialog:toast(netErr("IP error", res.error or "ip_fail"))
    end
  elseif tag == "city" then
    local list = (res.ok and d) and w.parseCityResults(d, meta.q or "") or {}
    if ctx.unload then ctx:unload("lib/weather_net") end
    if #list > 0 then
      st.cityResults, st.screen, st.sel = list, "city_pick", 1
    else
      ctx.dialog:toast(netErr("Lookup error", res.ok and "not_found" or (res.error or "http_" .. tostring(res.status or 0))))
    end
  elseif tag == "forecast" then
    local c = (res.ok and d) and w.saveForecastData(ctx, cfg, d) or nil
    if ctx.unload then ctx:unload("lib/weather_net") end
    if meta.savedCity then
      ctx.dialog:toast(c and ("Saved " .. meta.savedCity) or ("Saved " .. meta.savedCity .. " (sync pending)"))
    else
      ctx.dialog:toast(c and ("Updated " .. #c.days .. "-day forecast") or netErr("Sync error", res.error or "bad_json"))
    end
  else
    if ctx.unload then ctx:unload("lib/weather_net") end
  end
  ctx:gc()
  ctx:invalidate()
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

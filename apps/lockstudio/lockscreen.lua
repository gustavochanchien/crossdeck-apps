-- Lockscreen Studio deep-sleep entrypoint (low RAM, battery-gated midnight sync).
local cfgMod = require("lib/cfg")
local cfg = nil

function on_load(ctx)
  cfg = cfgMod.load(ctx)
  cfgMod.recordBattery(ctx)
  if cfgMod.hasWidget(cfg, "weather") then
    local w = require("lib/weather_net")
    w.maybeAutoRefresh(ctx, cfg, true)
    w = nil
    if ctx.unload then ctx:unload("lib/weather_net") end
  end
  if ctx.lock and ctx.lock.set_interval then
    local iv = tonumber(cfg.wake_interval_sec) or 3600
    if iv < 60 then iv = 3600 end
    ctx.lock:set_interval(iv)
  end
  ctx:gc()
end

function on_draw(ctx, g)
  if not cfg then cfg = cfgMod.load(ctx) end
  local widgets = require("lib/widgets")
  widgets.render(ctx, g, cfg, false)
  if ctx.lock and ctx.lock.done then ctx.lock:done() end
end

-- QR Wallet Lockscreen for CrossDeck
local W, H = 480, 800

function on_load(ctx)
  pcall(function()
    local d = ctx.device:display()
    if d and d.w and d.h then W, H = d.w, d.h end
  end)
end

function on_draw(ctx, g)
  g:clear(0)
  local title, payload = "CrossDeck", "https://github.com/gustavochanchien/crossdeck-apps"
  local ok, raw = pcall(function() return ctx.storage:read("lock_qr.txt") end)
  if ok and type(raw) == "string" and #raw > 0 then
    local t, p = raw:match("^([^\n]*)\n(.*)$")
    if t and #t > 0 then title = t end
    if p and #p > 0 then payload = p end
  end
  g:text(W // 2, 54, title, { font = "large", align = "center", bold = true })
  local qsz = 320
  local okq, im = pcall(function() return ctx.qr:encode(payload, { size = qsz }) end)
  if okq and im then
    g:image(im, (W - qsz) // 2, 130)
    pcall(function() im:release() end)
  else
    g:rect((W - qsz) // 2, 130, qsz, qsz, { thickness = 2 })
  end
  g:text(W // 2, 480, payload:sub(1, 46), { font = "small", align = "center" })
  pcall(function() if ctx.lock and ctx.lock.done then ctx.lock:done() end end)
end

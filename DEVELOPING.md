# Developing Lua XTApps for CrossDeck v1.2

CrossDeck v1.2 runs **Lua 5.4.7** apps directly from the microSD card via its clean-room `XtAppHost` runtime. Apps require no firmware reflash, support both physical buttons (Xteink X3/X4) and touchscreens (X4 Pro / S3), and can optionally provide live lockscreens.

---

## 1. Directory Layout

On the device's microSD card, CrossDeck scans **`/xtapps/<app_id>/`** (and hidden `/.xtapps/<app_id>/`).

```text
/xtapps/my_app/
├── manifest.json     # Required: metadata, entry point, permissions, lockscreen config
├── index.lua         # Required: main interactive app (auto-cached as .luac on SD)
├── favicon.ico       # Recommended: 32x32 icon for Apps Hub & Store
├── lockscreen.lua    # Optional: live sleep-screen script
├── lib/              # Optional: helper modules loaded via require("lib.helper")
├── data/             # Optional: read-only bundled assets (ctx.package / ctx.data)
└── files/            # Created automatically: sandboxed writable storage (ctx.storage)
```

> **App ID rules:** lowercase alphanumeric plus `-`, `_`, `.` (max 48 chars, no leading/trailing `.`).

---

## 2. Starter Templates

### `manifest.json`

```json
{
  "app_id": "my_app",
  "display_name": "My App",
  "version": "1.0.0",
  "author": "Your Name",
  "description": "Short one-line summary shown in the Hub and Store.",
  "entry": "index.lua",
  "api": "2.9",
  "permissions": [],
  "lockscreen": {
    "enabled": true,
    "entry": "lockscreen.lua",
    "interval_sec": 3600
  }
}
```

- **`permissions`** (optional array):
  - `"net"` — enables `ctx.net` (Wi-Fi status, connect, HTTPS/HTTP requests).
  - `"reader"` — enables `ctx.reader` (reading stats, streaks, current book, library).
- **`lockscreen`** (omit if your app does not provide a sleep screen):
  - `enabled`: `true` to enable `ctx.lockscreen` / `ctx.lock`.
  - `entry`: relative Lua filename (default `"lockscreen.lua"`).
  - `interval_sec`: preferred RTC wake refresh interval in seconds (`60`–`86400`; `3600` = hourly).

### `index.lua` (Keypress + Touch Ready)

```lua
local W, H = 480, 800
local items = { "Option A", "Option B", "Set as Lockscreen" }
local sel = 1
local status = "Ready"

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W, H = d.w, d.h end
  local raw = ctx.storage:read("state.json")
  if raw then
    local ok, tbl = pcall(function() return ctx.json:decode(raw) end)
    if ok and type(tbl) == "table" and tbl.sel then sel = tbl.sel end
  end
end

function on_draw(ctx, g)
  g:clear(0) -- 0 = white paper, 1 = black ink
  g:text(24, 24, "My App", { font = "large", bold = true })
  g:line(24, 62, W - 24, 62, { thickness = 2 })

  for i, label in ipairs(items) do
    local y = 88 + (i - 1) * 58
    local active = (i == sel)
    g:round_rect(24, y, W - 48, 48, 8, { fill = active, thickness = active and 2 or 1 })
    g:text(40, y + 12, label, { font = "medium", color = active and 0 or 1, bold = active })
  end

  g:text(24, H - 72, status, { font = "small" })
  g:text(24, H - 40, "Up/Down: Move  |  OK: Select  |  Back: Exit", { font = "small" })
end

local function activate(ctx)
  if sel == 3 and ctx.lockscreen then
    ctx.lockscreen:set_default(3600)
    status = "Enabled as default lockscreen!"
  else
    status = "Selected: " .. items[sel]
  end
  ctx:invalidate()
end

function on_input(ctx, ev)
  if ev.type == "key" then
    if ev.phase == "down" then
      if ev.key == "up" then
        sel = (sel > 1) and (sel - 1) or #items
        ctx:invalidate()
      elseif ev.key == "down" then
        sel = (sel < #items) and (sel + 1) or 1
        ctx:invalidate()
      elseif ev.key == "ok" then
        activate(ctx)
      end
    elseif ev.phase == "up" and ev.key == "back" then
      -- Always handle Back on phase == "up" so hold-Back emergency exit works cleanly.
      ctx:quit()
    end
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.gesture == "tap" then
    for i = 1, #items do
      local y = 88 + (i - 1) * 58
      if ev.y >= y and ev.y <= y + 48 then
        sel = i
        activate(ctx)
        break
      end
    end
  end
end

function on_leave(ctx)
  ctx.storage:write("state.json", ctx.json:encode({ sel = sel }))
end
```

### `lockscreen.lua`

```lua
local W, H = 480, 800

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W, H = d.w, d.h end
end

function on_draw(ctx, g)
  g:clear(0)
  local now = ctx.clock:now()
  local clock_str = (now and now.valid) and string.format("%02d:%02d", now.hour, now.minute) or "--:--"
  local bat = ctx.device:battery()

  g:text(W // 2, H // 2 - 48, clock_str, { font = "large", align = "center", bold = true })
  g:text(W // 2, H // 2 + 12, string.format("Battery %d%%", bat.percent or 0), { font = "medium", align = "center" })

  -- Always signal completion so sleep entry finishes promptly.
  if ctx.lock and ctx.lock.done then ctx.lock:done() end
end
```

---

## 3. Lifecycle & Input Events

| Hook | When Called |
| :--- | :--- |
| `on_load(ctx)` | Once at startup after the script loads. |
| `on_draw(ctx, g)` | Whenever the app is dirty (`ctx:invalidate()`), on initial start, or on lockscreen wake. |
| `on_input(ctx, ev)` | On every hardware button event or touch/pointer gesture. |
| `on_leave(ctx)` | Clean shutdown before closing the Lua VM (persist state here). |

### Input Event (`ev`) Fields
- `ev.type`: `"key"`, `"pointer"`, or `"touch"`
- `ev.phase`: `"down"`, `"move"`, `"hold"`, `"up"`
- `ev.key` (for `"key"`): `"up"`, `"down"`, `"left"`, `"right"`, `"ok"`, `"back"`
- `ev.gesture`: `"tap"`, `"long"`, `"swipe_left"`, `"swipe_right"`, `"swipe_up"`, `"swipe_down"`
- `ev.x`, `ev.y`, `ev.down_x`, `ev.down_y`, `ev.time_ms`, `ev.duration_ms`

---

## 4. Canvas (`g`) Quick Reference

Colors default to black ink (`1` / `true` / `"black"`). Pass `0` / `false` / `"white"` for white paper.

| Method | Signature / Options |
| :--- | :--- |
| `g:size()` | Returns `w, h`. |
| `g:clear(color)` | Clears screen (`0` = white, `1` = black). |
| `g:rect(x, y, w, h, opts)` | `opts`: `{ fill, thickness, color }`. |
| `g:round_rect(x, y, w, h, r, opts)` | Rounded rectangle; `opts`: `{ fill, thickness, color }`. |
| `g:line(x1, y1, x2, y2, opts)` | `opts`: `{ thickness, color }`. |
| `g:polyline(pts, opts)` | Flat `{x1,y1,...}` or nested `{{x1,y1},...}`; `opts`: `{ thickness, color }`. |
| `g:polygon(pts, opts)` | `opts`: `{ fill, thickness, color }`. |
| `g:circle(cx, cy, r, opts)` | `opts`: `{ fill, thickness, color }`. |
| `g:arc(cx, cy, r, a0, a1, opts)` | Angles in degrees; `opts`: `{ thickness, color }`. |
| `g:pattern_rect(x, y, w, h, pat, opts)` | Alias `g:fill_pattern(...)` — dithered/hatched e-ink fill pattern. |
| `g:text(x, y, str, opts)` | `opts`: `{ font = "small"|"medium"|"large", color, bold, align = "left"|"center"|"right", max_w }`. |
| `g:text_box(x, y, w, h, str, opts)` | Word-wrapped text box; returns drawn height in pixels. |
| `g:measure(str, opts)` | Alias `g:measure_text(...)` — returns `width, line_height`. |
| `g:image(img, x, y, opts)` | Draws an image userdata (e.g. from `ctx.qr:encode()`); `opts`: `{ w, h }`. |
| `g:image_file(path, x, y, w, h)` | Draws a BMP/PNG/JPG from allowed photo/sleep folders. |
| `g:moon(cx, cy, r, phase)` | Draws a crisp dithered moon phase (`0.0`–`1.0`). |

---

## 5. `ctx` API Quick Reference

All `ctx.*` subtables are **lazily allocated** via `__index` so unused APIs consume zero Lua SRAM. Both colon (`ctx.storage:read("a")`) and dot (`ctx.storage.read("a")`) calls are supported.

| Namespace | Methods & Fields |
| :--- | :--- |
| **Top-level `ctx`** | `ctx:invalidate()` (`request_refresh`), `ctx:after(ms, fn)`, `ctx:set_tick(ms)`, `ctx:defer_full_refresh()`, `ctx:quit()`, `ctx:gc()`, `ctx:unload(mod_name)`, `ctx:save_state(tbl)`, `ctx:log(msg)` |
| **`ctx.storage`** *(alias `ctx.files`)* | `read(name)`, `write(name, data)`, `exists(name)`, `size(name)`, `remove(name)`, `list()`, `usage()` — strictly sandboxed to `<app_dir>/files/` (plain filenames, no `..`). |
| **`ctx.package`** *(alias `ctx.data`)* | `exists(name)`, `size(name)`, `read(name)`, `read_text(name)`, `open_text(name)` (returns streaming line reader with `:read_line()`, `:seek()`, `:close()`) — read-only `<app_dir>/data/`. |
| **`ctx.clock`** | `now()` → `{ valid, year, month, day, weekday, hour, minute, second, epoch_sec, local_sec, hour12 }`, `millis()` |
| **`ctx.device`** | `display()` → `{ w, h, width, height, gray_levels }`, `battery()` → `{ percent, charging, voltage_mv, temperature_c }`, `shake()`, `accel()` → `{ x, y, z }`, `has_imu`, `firmware`, `model`, `id_for_app` |
| **`ctx.sys`** | `battery()`, `clock()`, `epoch_sec()`, `local_sec()`, `millis()`, `uptime_ms()`, `status()` → `{ bt_on, wifi_connected, wifi_ssid }` |
| **`ctx.fonts`** | `small`, `medium`, `large`, `size(px)` (each has `.line_height`, `.ascent`, `.name`, `:measure(str)`) |
| **`ctx.display` / `ctx.screen`** | `ctx.display:full_refresh()`, `ctx.screen:set_orientation(deg)` |
| **`ctx.input`** | `pointer`, `keyboard_h`, `text(opts, cb)` (opens on-device keyboard and invokes `cb(str_or_nil)`) |
| **`ctx.dialog`** | `confirm(opts, cb)`, `toast(msg)` |
| **`ctx.net`** *(needs `"net"`)* | `status()` → `{ connected, ssid, rssi, ip, saved }`, `connect(ssid?)`, `keep_wifi(ms)`, `request(opts, cb)` → `{ ok, status, body, headers, error }` |
| **`ctx.reader`** *(needs `"reader"`)* | `summary()` → `{ streak_days, longest_streak, total_sec, today_sec, week_sec, month_sec, year_sec, books, pages, words, avg_wpm, pages_per_hour, active_days, goal_min, sessions }`, `current()`, `books()` |
| **`ctx.lockscreen`** *(needs `lockscreen.enabled`)* | `set_default(interval_sec?)`, `clear_default()`, `is_default()` |
| **`ctx.lock`** *(in `lockscreen.lua`)* | `reason`, `net`, `set_interval(sec)`, `done()` |
| **`ctx.system`** | `set_as_lockscreen_app(interval_sec?)`, `can_open(id)`, `open(id)`, `list_photos()`, `read_notes()` |
| **`ctx.json`** | `encode(val)`, `decode(str)`, `null` |
| **`ctx.qr`** | `encode(text)` → image userdata (draw with `g:image(qr, x, y, { w = ..., h = ... })`) |
| **`ctx.base64` / `ctx.hex` / `ctx.url` / `ctx.hash` / `ctx.random`** | `base64.encode/decode`, `hex.encode/decode`, `url.encode/decode`, `hash.sha256/sha1`, `random.uuid()` |
| **`ctx.ai`** | `list_models()`, `search(query, max_hits?)`, `generate({ model, prompt, k_loops, max_tokens, use_vault })` |
| **`ctx.perf`** | `info()` → `{ heap_used, heap_peak, heap_limit }` |

---

## 6. ESP32-C3 / X3 Performance & Memory Tips

- **Default Lua heap budget:** ~112 KB (plus an 8 KB system reserve guard on non-PSRAM ESP32-C3). Check `ctx.perf:info()` while developing.
- **Keep `index.lua` lean:** Move infrequently used sub-screens or parsers into `lib/*.lua`, load on demand with `require("lib.settings")`, and reclaim them afterward with `ctx:unload("lib.settings"); ctx:gc()`.
- **Stream large datasets:** Use `ctx.package:open_text("puzzles.txt")` instead of `read()` so large puzzle/quote packs use a tiny 512-byte buffer rather than loading whole files into Lua RAM.
- **Bytecode caching:** CrossDeck automatically caches compiled `.luac` bytecode beside `.lua` on SD and strips debug line info immediately — avoid giant literal tables inside `index.lua` that inflate parse memory.
- **Watchdog limits:** Each callback has a default 3 s / 2M-instruction watchdog. Break heavy work across `ctx:after(10, fn)` ticks.

---

## 7. `favicon.ico` Guidelines

CrossDeck renders each app's `favicon.ico` in the **Installed** tab and **Store**:
- Use **32×32 pixels** (standard ICO container wrapping a 32×32 PNG or 32-bit RGBA BMP).
- Design for **1-bit monochrome e-ink**: bold black silhouettes on a transparent or solid white background, avoiding thin 1 px gray details.
- If omitted, CrossDeck renders a clean circular monogram fallback.

---

## 8. Local Testing & Sideloading

### Run CrossDeck's Native `XtAppRuntimeTest` Harness
From a checkout of the `CrossDeck` repository:

```bash
cmake -S test -B build-test
cmake --build build-test --target XtAppRuntimeTest -j
./build-test/xtapp_runtime/XtAppRuntimeTest
```

You can also run your app interactively in the SDL2 desktop simulator:

```bash
pio run -e simulator-X3 -t run_simulator
```

### Sideload to Hardware
Copy your folder to `/xtapps/<app_id>/` on the microSD card (via card reader, USB-C Web Studio, or Wi-Fi Web Portal), then open **Apps** on your reader.

---

## 9. Submitting to the CrossDeck Store

1. Open a PR to [`gustavochanchien/crossdeck-apps`](https://github.com/gustavochanchien/crossdeck-apps) adding `apps/<app_id>/` and updating `catalog.json` (MIT-licensed).
2. Register the package metadata and file list in CrossDeck's `src/apps/UnifiedStore.cpp` (or ask maintainers to add it for the next firmware release).
3. Verify all 6 X3 hardware keys (`up`, `down`, `left`, `right`, `ok`, `back`) and check `ctx.perf:info()` peak heap stays cleanly within budget.

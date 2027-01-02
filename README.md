# CrossDeck Apps

<p>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-4E7A64.svg?style=flat-square" alt="License: MIT" /></a>
  <a href="https://github.com/gustavochanchien/CrossDeck"><img src="https://img.shields.io/badge/Firmware-CrossDeck%20v1.2-111317.svg?style=flat-square" alt="CrossDeck Firmware" /></a>
  <a href="https://gustavochanchien.github.io/crossdeck-apps/"><img src="https://img.shields.io/badge/Download%20Page-App%20Catalog%20%26%20ZIPs-4E7A64.svg?style=flat-square" alt="CrossDeck Apps Download Page" /></a>
  <a href="./DEVELOPING.md"><img src="https://img.shields.io/badge/Docs-Developer%20Guide-525866.svg?style=flat-square" alt="Developer Guide" /></a>
</p>

Official MIT-licensed Lua 5.4 **XTApp** catalog for [**CrossDeck v1.2**](https://github.com/gustavochanchien/CrossDeck) e-reader firmware (Xteink X3, X4, X4 Pro, and compatible ESP32 e-ink devices).

Every app in this repository is **keypress-native** (full D-pad + OK + Back navigation on button-only devices like the Xteink X3/X4, plus full touch support on touchscreen models) and fits cleanly inside ESP32-C3 SRAM budgets.

👉 **[Browse & 1-Click Download Any App (Web Catalog)](https://gustavochanchien.github.io/crossdeck-apps/)**

---

## App Catalog

| App | ID | Tag | Category | Lockscreen | Controls (X3 / X4 Keypress) |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **Lockscreen Studio** | `lockstudio` | CrossDeck | Lockscreen | Yes | Up/Down move, OK select, Back return/exit |
| **Magic 8-Ball** | `magic8ball` | CrossDeck | Games | — | Shake or OK/Right/Down to ask, Left/Up reset |
| **Battleship** | `battleship` | CrossDeck | Games | — | Arrows aim 8×8 radar, OK fire, Down for action bar |
| **Tic-Tac-Toe** | `tictactoe` | CrossDeck | Games | — | Arrows move 3×3 grid, OK place X/O, Down for mode/new bar |
| **Mastermind** | `mastermind` | CrossDeck | Games | — | Left/Right pick slot, Up/Down cycle A–F, OK submit guess |
| **Chess vs AI** | `chessplay` | CrossDeck | Games | — | Arrows move board cursor, OK select/move, Back deselect |
| **Calculator** | `calculator` | CrossDeck | Tools | — | Arrows navigate scientific keypad, OK press key |
| **Daily Quotes** | `dailyquotes` | CrossDeck | Lockscreen | Yes | Up/Down browse quotes, Left/Right toolbar, OK activate |
| **QR Wallet** | `qrwallet` | CrossDeck | Lockscreen | Yes | Up/Down select card, OK view QR, Left/Right toolbar |
| **Checklists** | `cd_tasks` | CrossDeck | Lockscreen | Yes | Up/Down select, OK toggle/add, Right actions, Left/Right lists |
| **Quick Notes** | `cd_notes` | CrossDeck | Lockscreen | Yes | Up/Down browse, OK open/QR share/edit, Left/Right actions |
| **SkyCast Weather** | `cd_weather` | CrossDeck | Lockscreen | Yes | Left/Right action bar, OK activate, Up/Down forecast/setup |
| **TypoClock** | `cd_clocks` | CrossDeck | Lockscreen | Yes | Left/Right style/bar, OK toggle Dark/12h/Lockscreen |
| **Sudoku Zen** | `cd_sudoku` | CrossDeck | Games | — | Arrows move 9×9 grid, OK inline digit picker, Down action bar |
| **2048 Crisp** | `cd_2048` | CrossDeck | Games | — | Arrows slide tiles directly, OK Undo/New Game overlay |
| **Minesweeper Pro** | `cd_mines` | CrossDeck | Games | — | Arrows move grid, OK reveal/chord, Hold OK or Down for Flag |
| **FreeBooks** | `freebooks` | CrossDeck | Reading | — | Up/Down browse, Left/Right switch source/pages, OK download & Read Now |
| **Neko-Lite** | `neko_lite` | CrossDeck | Reading | — | Up/Down browse, OK stream/download HD `.xtc`, Right/Left page turns |
| **StripDeck Comics** | `cd_comics` | CrossDeck | Lockscreen | Yes | Left/Right prev/next, OK Alt-Text sheet, Down pill bar, Back menu |
| **Tactics Chess** | `cd_chess` | CrossDeck | Games | — | Arrows move board cursor, OK select/move piece, Back hint/pack menu |
| **GridBox Puzzles** | `cd_puzzles` | CrossDeck | Games | — | Arrows move/slide, OK toggle/hint, Left/Right switch mode & grid size |
| **Word Clock** | `wordclock` | `X3 PORT` | Lockscreen | Yes | Left/Right focus button, Up/Down cycle language, OK activate |
| **Literary Clock** | `litclock` | `X3 PORT` | Lockscreen | Yes | Up/Down cycle quotes, Left/Right focus button, OK activate |
| **Weather** | `weather` | `X3 PORT` | Lockscreen | Yes | Left/Right focus toolbar, Up/Down pick city, OK activate |
| **Notes** | `notes` | `X3 PORT` | Lockscreen | Yes | Left/Right toolbar, Down to canvas reticle, OK add text/QR |
| **Tasks** | `tasks` | `X3 PORT` | Lockscreen | Yes | Up/Down select row, OK open/tick, Right row menu, Down to toolbar |
| **xkcd** | `xkcd` | `X3 PORT` | Lockscreen | Yes | Left/Right prev/next (or pan zoomed), Up star, Down/OK toolbar |
| **Sudoku** | `sudoku` | `X3 PORT` | Games | — | Arrows move grid, OK pick digit (1–9), Down/Back switch zones |
| **Chess Puzzles** | `chess` | `X3 PORT` | Games | — | Arrows move cursor, OK select/move piece, Down at bottom for menu |
| **2048** | `game2048` | `X3 PORT` | Games | — | Arrows slide tiles in all 4 directions, OK new game confirm |
| **Minesweeper** | `minesweeper` | `X3 PORT` | Games | — | Arrows move cursor, OK open/flag, Down at bottom for toolbar |
| **Lights Out** | `lightsout` | `X3 PORT` | Games | — | Arrows move 5×5 cursor, OK toggle light, Down at bottom for toolbar |
| **Slide Puzzle** | `slidepuzzle` | `X3 PORT` | Games | — | Arrows slide tiles directly, OK opens New/Size/Stats/Settings bar |
| **PocketAI** | `pocketai` | `X3 PORT` | Tools | — | Up/Down browse prompts & vault results, OK generate/select, Back return |

*(All 33 curated apps above are built into CrossDeck's on-device Store; `pocketai` is additionally available in `catalog.json` and via manual SD / Web Studio sideloading alongside optional `.ttb2` models in `/.crossink/ai/`.)*

---

## How to Install on Your Device

### Method 1 — On-Device Store *(1-Click Wi-Fi, Recommended)*
1. On your CrossDeck device, open **Apps → Store**.
2. Filter to **CrossDeck Apps** (or **Lockscreens** / **Featured**) and select any app.
3. Press **OK** to download and install directly to `/xtapps/<app_id>/` on your microSD card.

### Method 2 — Offline SD Sideload or USB-C Web Studio
1. Visit the **[CrossDeck Apps Download Page](https://gustavochanchien.github.io/crossdeck-apps/)** to download any single app as a ready-to-extract `.zip` (or download the full repository ZIP).
2. Copy the app folder onto your microSD card at **`/xtapps/<app_id>/`** *(CrossDeck also scans hidden `/.xtapps/<app_id>/`)* using:
   - A microSD card reader, **or**
   - **[CrossDeck Web Studio](https://gustavochanchien.github.io/CrossDeck/)** over USB-C (**File Transfer → USB Transfer**), **or**
   - The on-device Wi-Fi Web Portal.
3. Open **Apps** on your device — CrossDeck automatically discovers the new folder and compiles a `.luac` bytecode cache on first launch.

---

## How to Make Your Own CrossDeck App

Every XTApp is a plain folder under `apps/<app_id>/`:

```text
apps/my_app/
├── manifest.json     # Required: app_id, display_name, entry, api, permissions
├── index.lua         # Required: Lua 5.4 entry script
├── favicon.ico       # Recommended: 32x32 icon for Apps Hub & Store
├── lockscreen.lua    # Optional: live sleep-screen script
├── lib/              # Optional: lazy-loaded Lua helper modules
└── data/             # Optional: read-only bundled assets (ctx.package / ctx.data)
```

### Minimal Starter (`manifest.json` + `index.lua`)

```json
{
  "app_id": "hello_counter",
  "display_name": "Hello Counter",
  "version": "1.0.0",
  "author": "Your Name",
  "description": "Minimal keypress + touch counter example.",
  "entry": "index.lua",
  "api": "2.9",
  "permissions": []
}
```

```lua
local W, H = 480, 800
local count = 0

function on_load(ctx)
  local d = ctx.device:display()
  if d and d.w and d.h then W, H = d.w, d.h end
  local saved = ctx.storage:read("count.txt")
  if saved then count = tonumber(saved) or 0 end
end

function on_draw(ctx, g)
  g:clear(0)
  g:text(W // 2, H // 2 - 40, "Count: " .. tostring(count), { font = "large", align = "center", bold = true })
  g:text(W // 2, H - 48, "OK: +1  |  Left: -1  |  Back: Exit", { font = "small", align = "center" })
end

function on_input(ctx, ev)
  if ev.type == "key" then
    if ev.phase == "down" and (ev.key == "ok" or ev.key == "right" or ev.key == "up") then
      count = count + 1
      ctx:invalidate()
    elseif ev.phase == "down" and (ev.key == "left" or ev.key == "down") then
      count = count - 1
      ctx:invalidate()
    elseif ev.phase == "up" and ev.key == "back" then
      ctx:quit()
    end
  elseif (ev.type == "pointer" or ev.type == "touch") and ev.gesture == "tap" then
    count = count + 1
    ctx:invalidate()
  end
end

function on_leave(ctx)
  ctx.storage:write("count.txt", tostring(count))
end
```

### Lifecycle Hooks & Key `ctx.*` APIs
- **Lifecycle:** `on_load(ctx)` · `on_draw(ctx, g)` · `on_input(ctx, ev)` · `on_leave(ctx)`
- **Core APIs:** `ctx.storage` (sandboxed persistent files), `ctx.package`/`ctx.data` (read-only `data/` assets), `ctx.net` (`"net"` permission), `ctx.clock`, `ctx.device` (battery, display, IMU `shake`/`accel`), `ctx.input` (on-screen text input), `ctx.dialog` (`confirm`, `toast`), `ctx.lockscreen` & `ctx.lock`, `ctx.qr`, `ctx.reader` (`"reader"` permission), `ctx.system`, `ctx.json`, `ctx.ai`, `ctx:unload()`, `ctx:gc()`, `ctx:invalidate()`, `ctx:quit()`.
- **Full API Reference & Lockscreen Examples:** Read **[`DEVELOPING.md`](./DEVELOPING.md)**.

### ESP32-C3 / X3 Best Practices
- **Respect 400 KB SRAM:** Keep `index.lua` compact; split heavy screens into `lib/*.lua`, load with `require("lib.foo")`, and free them when leaving a screen with `ctx:unload("lib.foo")` + `ctx:gc()`.
- **Avoid unused `ctx.*` lookups:** CrossDeck lazily allocates `ctx` subtables on first access — only touch the APIs you actually use.
- **Test button-only X3 controls first:** Handle `ev.type == "key"` for `up`, `down`, `left`, `right`, `ok`, and `back`. Always exit or go back on **`ev.phase == "up"`** for `back` so hold-Back emergency exit and short-press Back never collide.
- **Test locally on desktop:** Run CrossDeck's native C++ host harness (`XtAppRuntimeTest`) before flashing:
  ```bash
  cmake -S test -B build-test
  cmake --build build-test --target XtAppRuntimeTest -j
  ./build-test/xtapp_runtime/XtAppRuntimeTest
  ```

---

## How to Get Your App into the CrossDeck Store

1. **Submit your app to `crossdeck-apps`:** Open a Pull Request adding:
   - Your folder under `apps/<app_id>/` (`manifest.json`, `index.lua`, 32×32 `favicon.ico`, and any optional `lockscreen.lua` / `lib/` / `data/`).
   - A matching entry in [`catalog.json`](./catalog.json) listing every file in `files`.
   - Confirmation that your submission is MIT-licensed (and credits any third-party datasets/assets in `NOTICE.md`).
2. **Register in CrossDeck's On-Device Store:** Add your curated `CuratedXtAppSpec` and file list in CrossDeck's [`src/apps/UnifiedStore.cpp`](https://github.com/gustavochanchien/CrossDeck/blob/main/src/apps/UnifiedStore.cpp) (or note in your PR that you'd like maintainers to register it in the next firmware release).
3. **Verification Checklist:**
   - Verified full keypress navigation (`up`/`down`/`left`/`right`/`ok`/`back`) with no dead ends.
   - Checked peak Lua heap (`ctx.perf:info()`) stays comfortably under the ESP32-C3 budget.
   - Included a crisp 32×32 `favicon.ico` that reads cleanly in 1-bit monochrome.

---

## Credits & Licensing

CrossDeck-original apps (`lockstudio`, `magic8ball`, `battleship`, `tictactoe`, `mastermind`, `chessplay`, `calculator`, `dailyquotes`, `qrwallet`, `freebooks`, `neko_lite`, `cd_tasks`, `cd_notes`, `cd_weather`, `cd_clocks`, `cd_sudoku`, `cd_2048`, `cd_mines`, `cd_comics`, `cd_chess`, `cd_puzzles`, `pocketai`) and keypress adaptations are released under the **MIT License**.

Keypress-native `X3 PORT` apps (`wordclock`, `litclock`, `weather`, `notes`, `tasks`, `xkcd`, `sudoku`, `chess`, `game2048`, `minesweeper`, `lightsout`, and `slidepuzzle`) are adapted from [omer-faruq-xteink/touch-licorice-apps](https://github.com/omer-faruq-xteink/touch-licorice-apps) under the MIT License. See [`LICENSE`](./LICENSE) and [`NOTICE.md`](./NOTICE.md) for full copyright notices and dataset credits.

# CrossDeck Apps

Official Lua XTApp catalog for [CrossDeck](https://github.com/gustavochanchien/CrossDeck) e-reader firmware (Xteink X3 / X4 / X4 Pro / compatible devices).

All apps here are **keypress-native** (full D-pad + OK + Back navigation on button-only devices like X3/X4, plus full touch support on X4 Pro) and 1-click installable directly on-device via **Apps → Store → CrossDeck Apps** (or via Web Studio).

## Apps

| App | ID | Tag | Category | Lockscreen | Controls |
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

## Structure

Each app lives under `apps/<app_id>/` with:
- `manifest.json` — XTApp metadata (`app_id`, `display_name`, `version`, `entry`, `api`, `permissions`, optional `lockscreen`)
- `favicon.ico` — 32×32 monochrome/RGBA icon rendered in CrossDeck's Installed & Store views
- `index.lua` — Lua 5.4 script targeting the CrossDeck / Licorice XTApp runtime
- Optional `lockscreen.lua`, `lib/`, and `data/` assets

## Credits & Licensing

CrossDeck-original apps (`lockstudio`, `magic8ball`, `battleship`, `tictactoe`, `mastermind`, `chessplay`, `calculator`, `dailyquotes`, `qrwallet`) and keypress adaptations are MIT-licensed.
Keypress ports of `wordclock`, `litclock`, `weather`, `notes`, `tasks`, `xkcd`, `sudoku`, `chess`, `game2048`, `minesweeper`, `lightsout`, and `slidepuzzle` are adapted from [omer-faruq-xteink/touch-licorice-apps](https://github.com/omer-faruq-xteink/touch-licorice-apps) under the MIT License. See [`LICENSE`](LICENSE) and [`NOTICE.md`](NOTICE.md) for full third-party credits.

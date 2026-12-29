# CrossDeck Apps

Official Lua XTApp catalog for [CrossDeck](https://github.com/gustavochanchien/CrossDeck) e-reader firmware (Xteink X3 / X4 / compatible devices).

All apps here are 1-click installable directly on-device via **Apps → Store → CrossDeck Apps** (or via Web Studio).

## Apps

| App | ID | Category | Description |
| :--- | :--- | :--- | :--- |
| **Lockscreen Studio** | `lockstudio` | Lockscreen | Custom 3-row / split-column lockscreen builder: Weather (IP locate or city lookup, multi-day offline cache, midnight battery-gated refresh), Reading Stats (book bar, multi-book %, today/week/month/year, WPM), Charge Graph, Wi-Fi Networks, QR Code, HD Moon Cycle, Photo Card & Notes Card. |
| **Magic 8-Ball** | `magic8ball` | Games | Classic 20-answer Magic 8-Ball with physical shake-to-ask (`ctx.device:shake()`) and tap/button support. |

## Structure

Each app lives under `apps/<app_id>/` with:
- `manifest.json` — XTApp metadata (`app_id`, `display_name`, `version`, `entry`, `api`, `permissions`, optional `lockscreen`)
- `index.lua` — Lua 5.4 script targeting the CrossDeck / Licorice XTApp runtime
- Optional `lockscreen.lua` and `data/` assets

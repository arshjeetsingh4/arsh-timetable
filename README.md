# Arsh's Timetable

December 7–31, 2026 timetable with ticks that stay in sync between the iPhone app, its widgets, and Claude.

- **Server (Vercel + Neon):** `app/` — `/api/ticks`, `/api/plan`, and a Claude connector at `/api/mcp/<APP_TOKEN>`.
- **iPhone app + widgets:** `ios/` — SwiftUI app with a 24-hour dial, home-screen and lock-screen widgets that flip at every time block and let you tick from the widget.
- **Plan:** `shared/plan.json` — one file used by the server, the app and the widgets.

## Settings

| Where | Name | Value |
|---|---|---|
| Vercel → Environment Variables | `APP_TOKEN` | your private app key |
| GitHub → Settings → Secrets → Actions | `TT_API_TOKEN` | the same app key |
| GitHub → Settings → Secrets → Actions | `TT_API_BASE` | your Vercel address, e.g. `https://arsh-timetable.vercel.app` |

Neon is added from the Vercel project's **Storage** tab; it sets `DATABASE_URL` by itself. The `ticks` table is created on first use.

## Install on iPhone

Run **Actions → Build iPhone app** (or push to `main`). Download `Timetable.ipa` from the newest release, open it on the iPhone and share it to AltStore or SideStore. With a free Apple ID the app must be refreshed every 7 days.

## Claude

Add a custom connector in Claude with the URL `https://<your-app>.vercel.app/api/mcp/<APP_TOKEN>`. Tools: `get_day`, `get_progress`, `set_tick`.

Reference for the sideloading setup: [ryanbr/noop](https://github.com/ryanbr/noop) (used as a pattern only; no code copied).

# arsh-timetable

Arsh's December 2026 timetable (Dec 5–31) with ticks that stay in sync between the iPhone app, its widgets and Claude.

## Folders

| Folder | What it is |
|---|---|
| `app/` | Sync server (Next.js on Vercel): `/api/ticks`, `/api/plan`, and the Claude connector at `/api/mcp/<APP_TOKEN>` |
| `lib/` | Server helpers: database, plan, key check |
| `shared/plan.json` | The timetable itself, one file used by the server, the app and the widgets |
| `ios/` | iPhone app (SwiftUI) and widgets (WidgetKit); `project.yml` builds the Xcode project with XcodeGen |
| `.github/workflows/ios-build.yml` | Checks that the iPhone app still compiles on every change |

## Hosting

| Service | Name |
|---|---|
| Vercel project | `arsh-timetable` — https://arsh-timetable.vercel.app |
| Database (Neon, via Vercel) | `arsh-timetable-db` — connected with the `DATABASE` prefix (`DATABASE_URL`) |
| Server key | Vercel environment variable `APP_TOKEN` (never stored in this repo) |

## Claude

Custom connector named **Timetable**: `https://arsh-timetable.vercel.app/api/mcp/<APP_TOKEN>`. Tools: `get_day`, `get_progress`, `set_tick`.

## iPhone (next step: Xcode)

1. Install Xcode from the Mac App Store, then `brew install xcodegen`.
2. In `ios/`, run `xcodegen generate` and open `Timetable.xcodeproj`.
3. Pick your Apple ID team under Signing for both targets, plug in the iPhone, press Run.
4. On first open, paste the app key.

# Leeg

> Run your rec league without a spreadsheet.

Leeg is a league manager for amateur sport: create a league, invite players with a join code, record results, and get standings and brackets that update themselves. It was built for tennis first — real scoring rules, real tiebreaks, real bracket seeding — and designed so other sports slot in without rewriting the app.

Two clients, **one database**:

| Client | Stack | Where |
|---|---|---|
| **Web** | React 18 · Vite · TypeScript · Supabase · Three.js | [`web/`](web/) |
| **iOS** | SwiftUI · Swift Package (`LeagueCore`) · Supabase Swift | [`ios/`](ios/) |

They're interchangeable: same tables, same row-level security, same scoring logic, same design language. Sign in on either and you see the same league.

## What it does

- **Leagues with a join code** — create one, share the code, players join themselves. Codes can be regenerated when they leak.
- **Seasons** — a league runs across seasons; results, standings and brackets are scoped to one.
- **Players** — roster with per-player detail pages and head-to-head history.
- **Matches** — record a result in a couple of taps; tennis results validate against actual scoring (sets, games, tiebreaks) instead of accepting free text.
- **Standings** — computed from results, ordered by the league's own rules.
- **Brackets** — seeded from standings, advanced as results come in.
- **Sport-agnostic core** — `sports.ts` / `Sports.swift` declare each sport's format fields and scoring rules; the UI adapts through flags like `usesTeams` and `scoringRules.allow_draws` rather than branching per sport.

## Quick start — web

```bash
cd web
npm install
cp .env.example .env         # add your Supabase URL + publishable key
npm run dev                  # → http://localhost:5173
```

```bash
npm run build                # typecheck + production bundle
```

Deploy is one command from the repo root:

```bash
./deploy.sh                  # rebuilds web/ and ships web/dist to Netlify
```

`netlify.toml` sets the build base to `web`, so the CLI deploy and a dashboard deploy produce identical output. Run `npx netlify-cli login` once first.

## Quick start — iOS

The `.xcodeproj` is generated, not committed. No Homebrew, no sudo:

```bash
cd ios && ./scripts/bootstrap.sh
```

Or by hand, which is what CI does:

```bash
xcodegen generate
xcodebuild -project LeagueMvp.xcodeproj -scheme LeagueMvp \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Logic tests only — runs anywhere with Swift, including Linux CI:

```bash
swift test --package-path ios/LeagueCore
```

The iOS app reads **the same `web/.env`** as the web app (`ios/scripts/generate-config.sh` runs as a pre-build phase and writes `SupabaseConfig.generated.swift`). One file, one source of truth, no copy-pasted keys between clients. If `web/.env` is missing — a fresh clone, CI — it writes harmless placeholders and the app shows an in-app setup screen instead of crashing.

Full iOS detail, including the screen-by-screen mapping to the web app: [`ios/README.md`](ios/README.md).

## Database

Supabase provides auth, Postgres, row-level security and the RPCs the league flow depends on (`join_league`, `regenerate_join_code`), plus the `standings` view. Both clients hit the same project, so a result entered on a phone appears on the web immediately.

To stand up your own project, run these in the Supabase SQL editor, in order:

| File | What it creates |
|---|---|
| `schema.sql` | Tables, RLS policies, the `standings` view and the core RPCs |
| `migration_join_codes.sql` | Join-code generation and regeneration |
| `migration_brackets.sql` | Bracket tables and advancement |

There is no service-role key anywhere in the repo — the clients use the publishable key, and RLS decides what a signed-in user can read and write.

## Project structure

```
web/
  src/lib/sports.ts      sport definitions — format fields, scoring rules, labels
  src/lib/tennis.ts      tennis scoring + validation
  src/lib/bracket.ts     seeding and advancement
  src/lib/supabase.ts    the single client, configured from .env
  src/components/        AuthScreen, LeaguesView, LeagueView, panels/*, PlayerDetail
ios/
  LeagueCore/            dependency-free Swift package mirroring the TS logic, with tests
  LeagueMvp/             SwiftUI app — RootView, AuthView, LeaguesListView, LeagueView, Panels/*
  project.yml            XcodeGen spec (the .xcodeproj is generated and gitignored)
  scripts/               bootstrap, config generation, icon generation
deploy.sh                one-command web deploy
.github/workflows/ios.yml  headless iOS build + logic tests
```

The TypeScript and Swift layers are deliberate mirrors: change a scoring rule in `web/src/lib/tennis.ts` and `ios/LeagueCore/Sources/LeagueCore/Tennis.swift` together, and the tests on both sides will tell you if they've drifted.

## Notes

- Both clients were built to the same visual system — warm paper, heavy display type, an animated ASCII background (`Canvas` on iOS, Three.js on web).
- The iOS client uses system dialogs where the web uses `window.confirm`, a custom grid instead of `<table>`, and renders the ASCII background at 30 fps rather than on `requestAnimationFrame` — the mobile-appropriate versions of the same decisions.
- Tennis, pickleball and soccer each declare their own scoring rules and format fields, so the same screens serve all three — the differences are data in `sports.ts` and `Sports.swift`, not branches in the views.

## License

Personal project. The Jersey M54 typeface ships under its own license in `web/public/fonts/`.

# Leeg — Web

A mobile-first web client for the league management schema in `../schema.sql`.
It talks to an **existing** Supabase project (Supabase Auth + PostgREST) and
builds no database objects of its own.

## Setup

1. Copy `.env.example` to `.env`:

   ```bash
   cp .env.example .env
   ```

2. Fill in your Supabase project values (dashboard → **Project Settings → API**):

   ```
   VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
   VITE_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

3. Install and run:

   ```bash
   npm install
   npm run dev
   ```

   Open the URL Vite prints (default `http://localhost:5173`).

## Core flow

Sign up / sign in → create a league (pick a sport) → create a season → add
players → create matches (optionally scheduled with a date/time and location)
→ enter results → view auto-calculated standings. Tap a player in the roster
or standings for their record and match history. Team leagues can generate a
single-elimination **bracket** seeded from a season's standings.

## Brackets

Bracket generation uses two new tables (`brackets`, `bracket_matches`) that
are **not** in the base schema. If you're updating an existing database, run
`../migration_brackets.sql` in the Supabase SQL Editor once. Bracket matches
live in their own tables — never in `matches` — so playoffs don't touch
regular-season standings. Bracket result entry is knockout style (no draws).

## Adding a sport later

Sports are declared in `src/lib/sports.ts`. Add an entry and set `enabled:
true` — the league picker, match form, result form, and standings all adapt via
the `usesTeams` and `scoringRules.allow_draws` flags. Team-based sports also
need a teams-management screen, which is intentionally left out while tennis
is the only enabled sport.

## Deploying

The site lives on Netlify (`../netlify.toml` at the repo root). Deploy in one
command — from this `web/` folder:

```bash
npm run deploy
```

or from the repo root:

```bash
./deploy.sh
```

This rebuilds (`tsc --noEmit && vite build`) and ships `dist/` to
`simplyleeg.netlify.app` — no more dragging the folder into the dashboard.
One-time setup (from the **repo root**, not `web/` — the CLI resolves
`netlify.toml` relative to your current directory):
`npx --yes netlify-cli login`. To point the script at a different site, export
`NETLIFY_SITE_ID`.

## Notes

- The app only uses the publishable (client-side) key, so Row Level Security is
  enforced. Non-owners get read-only views (management forms are hidden).
- Standings come from the `standings` view in the database; the app re-sorts
  them client-side by points → wins → score difference → points for → name.

## Look & feel

- **Font:** the app's main text uses the self-hosted **Jersey M54** display
  font (`public/fonts/`). It is free for **personal** use only — check the
  included license (`Jersey M54 - license.rtf`) before shipping commercially.
- **Direction:** the UI uses a dark tennis-club palette, acid-lime score
  accents, ruled editorial layouts, and sharp responsive controls instead of
  a stack of rounded glass cards.
- **Background:** a full-screen interactive ASCII field
  (`src/components/AsciiBackground.tsx`) renders behind all content on a
  lightweight canvas. The character grid carries a slow data-wave animation
  and brightens with a soft ripple around the cursor, pauses when the tab is
  hidden, and respects reduced-motion preferences.

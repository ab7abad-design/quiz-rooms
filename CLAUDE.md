# Quiz Rooms — project rules

Online multiplayer quiz-rooms app for Saudi/Gulf players. Flutter app (Android, iPhone, web preview) + Supabase backend + browser admin dashboard.

- Spec (source of truth): https://claude.ai/artifact/Pe1yHuvfwcYuiSbo4deFfq
- Step-by-step command checklist: https://claude.ai/artifact/DZPx39TMRPJFVSJBRRCnag

## How we work

- The owner writes in Arabic; reply in Arabic.
- Work one step at a time, only when the owner sends that step's command (e.g. «ابدأ بقاعدة البيانات»). Never start or skip ahead on your own.
- «التالي» = commit the step and push to GitHub, then move on. «عدّل ...» = change the current step. «أين وصلنا؟» = status summary. «توقف» = stop.
- Read the step's section of the spec before writing code.

## Architecture rules (non-negotiable)

- **Portability:** screens and game code never import Supabase. They talk only to `app/lib/backend/backend.dart` (`Backend`). Supabase-specific code lives only under `app/lib/backend/`.
- **Game logic** (lottery, scoring, timers) lives in `packages/game_core`, pure Dart, no backend or Flutter imports.
- **Server address** comes from `app/config/*.json` via `--dart-define-from-file`, never hard-coded.
- **Server-side truth:** answers, scores and time are validated on the server, never trusted from the client.
- **Everything configurable from the admin dashboard**; no magic numbers or user-facing text hard-coded in the app.
- **Ads:** only opt-in rewarded ads (temporary gold perks); no banners or interstitials. Rewards are granted only after server-side verification (AdMob SSV), and the ad provider sits behind its own interface.
- **Moderators:** roles and permissions are data; every permission is enforced in the database (RLS), not only in the dashboard UI; every moderator action is logged.
- **Database changes** are migration files under `supabase/migrations/`, committed to git, applied with the Supabase CLI. The Supabase MCP is read-only.

## Secrets

- Never commit `app/config/dev.json`, keys, keystores, or `.env` files (see `.gitignore`).
- Only the Supabase **publishable** key may be in the app. Never use or print the secret/service_role key.

## Commands

```
cd app
flutter analyze
flutter test
flutter run -d chrome --dart-define-from-file=config/dev.json

# admin dashboard (port 3000: the email sign-in link returns there)
cd admin && flutter test && flutter run -d chrome --web-port 3000 --dart-define-from-file=config/dev.json

# database (from repo root; no Docker on this machine)
supabase db push --remote --dry-run   # then without --dry-run, with --yes
bash supabase/tests/run-remote.sh     # pgTAP tests, always rolled back
supabase db advisors --remote
```

Phone: TECNO CM7 over USB. First Android builds are slow (machine has 7.8 GB RAM; gradle heap capped at 3 GB in `app/android/gradle.properties`).

## Environment notes

- Windows, Arabic locale. Gradle runs with an English JVM locale to avoid Arabic-digit bugs.
- GitHub over HTTPS is unreliable on this network; git uses SSH via `ssh.github.com:443` (see `~/.ssh/config`).
- Supabase project: `exnxaspjmevqltaferbb` (eu-west-1, free plan: 500 MB DB, 200 concurrent realtime connections).

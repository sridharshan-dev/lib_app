# lib_app: Tend and Mend Foundation Library Management App

Offline-first Android library app (Tamil and English) for rural schools. Flutter app in `app/`, Supabase SQL in `supabase/`. `web/` (Next.js) and `.github/workflows/` are planned but do not exist yet.

## Start here
- Current status and next steps: [README.md](README.md), sections "Current Development Progress" and "Next Progression". If a checklist elsewhere disagrees, check the code.
- Before changing stack, auth, local DB, backups or messaging: [decisions.md](decisions.md). These decisions are locked.
- Before touching enums, tables, JWT claims or sync payloads: [docs/api_contract.md](docs/api_contract.md).
- Task sheets: [p1.md](p1.md) (mobile), [p2.md](p2.md) (backend, web). Acceptance tests: [final_mvp_verification_lookout_list.md](final_mvp_verification_lookout_list.md).

## Rules
- Strictly stick to the functionality mentioned in the project documents, whichever phase it belongs to. Before suggesting or building a feature, find it in the docs; if it is not there, it is not needed now.
- Stick with the plan every time: the phases are listed in `p1.md` and `p2.md`. Say which phase a piece of work belongs to when suggesting it.
- At the end of every meaningful task, update `README.md`: add a dated progress row prefixed `[P1]`, `[P2]` or `[Shared]` with key files changed, and refresh "Next Progression".
- Do not change enums, table schemas, JWT claims or sync payloads without updating `docs/api_contract.md` and bumping its version.
- Before starting a task, run `git fetch` and check `git log HEAD..origin/main`. If the other developer has pushed, pull (`git pull --rebase`) and tell the user what changed. On a conflict, abort the rebase and report it; never force-push.
- Ownership: P1 owns `app/` and `docs/teacher_quick_guide_ta.md`. P2 owns `supabase/`, `web/`, `.github/workflows/` and `docs/setup_and_admin_guide.md`. The API contract and `decisions.md` are shared.

## Commands (run from `app/`)
```
flutter pub get
flutter analyze
flutter test
dart run build_runner build                 # after editing lib/data/local/collections.dart
flutter build apk --release --split-per-abi # each APK must stay under 30 MB
```

Backend tests, from `supabase/tests/` (no Docker or Supabase account needed):
```
npm install
npm test
```

ISBN lookup uses Open Library only (decided 2026-12-27). Google Books support is built in but off; to turn it on, put `{"GOOGLE_BOOKS_API_KEY": "..."}` in the git-ignored `app/dart_defines.json` and build with `--dart-define-from-file=dart_defines.json`. Never commit or print the key.

Pinned toolchain: Flutter 3.50.4, Dart 3.14.4, AGP 9.3.1, Kotlin 2.4.20, NDK 28.2.13676358, `isar_community` ^3.4.1 (not the original `isar`).

## Code layout (`app/lib/`)
- `core/`: enums, QR format, localization, PDF labels, PIN and field encryption, theme
- `data/local/`: Isar collections and repositories. `collections.g.dart` is generated; never edit it by hand.
- `data/remote/`: online ISBN lookup
- `data/sync/`: mock sync service; the real endpoints are pending from P2
- `presentation/`: Riverpod providers and screens

Backend: business logic lives in Postgres functions (`supabase/migrations/`), and `supabase/functions/` only forwards the caller's token to them. Add a new numbered migration; do not edit one that has been deployed.

## Invariants
- Local first: daily actions write to Isar, then queue for sync. Mutations keep `syncAfter` = now + 5s so Undo works before anything syncs.
- Double-issue conflicts: the earliest `client_timestamp` wins; the later loan becomes `conflict_flagged`.
- IDs are client-generated UUIDv4. Timestamps are UTC; due dates, overdue days and holidays use `Asia/Kolkata`.
- Soft delete only (`is_deleted`, `deleted_at`).
- Never store child photos. Parent phones are encrypted locally and visible only to admins and that class's teacher.
- User-facing text needs both Tamil and English, via `AppStrings`. Tamil SMS templates stay at or under 70 characters.
- Never commit secrets; `.env.example` holds placeholders only.

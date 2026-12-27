# lib_app — Tend and Mend Foundation Library Management App

Offline-first Android library management app (Tamil & English) for rural schools, built with **Flutter 3.50.4 + `isar_community` (v3 fork)**, **Supabase (PostgreSQL, `ap-south-1`)**, **Firebase Auth (Phone OTP)**, **MSG91 SMS** (pilot; WhatsApp in Phase 2), and **Next.js on Vercel** (public donor/impact pages in Phase 2/3).

---

## Key Project Docs
- **Decisions:** [decisions.md](decisions.md)
- **Two-Person Split:** [work_split.md](work_split.md) · **[p1.md](p1.md)** (Mobile / Offline / UX) · **[p2.md](p2.md)** (Backend / Cloud / Web)
- **API & Sync Contract (`v1.0.0`):** [docs/api_contract.md](docs/api_contract.md)
- **Schema & RLS:** [0001_initial_schema.sql](supabase/migrations/0001_initial_schema.sql) · [0002_rls_and_audit.sql](supabase/migrations/0002_rls_and_audit.sql) · [seed.sql](supabase/seed.sql)
- **Fixtures & Templates:** [sync_push_sample.json](docs/mocks/sync_push_sample.json) · [sync_pull_sample.json](docs/mocks/sync_pull_sample.json) · [students_import_template.csv](docs/templates/students_import_template.csv) · [.env.example](.env.example)
- **Full Checklists & UAT:** [complete_development_checklist.md](complete_development_checklist.md) · [final_mvp_verification_lookout_list.md](final_mvp_verification_lookout_list.md) · [tech_stack_architecture_recommendation.md](tech_stack_architecture_recommendation.md)

---

## Mandatory Rule for AI-Assisted Coding
> **Anyone using AI-assisted coding in this repository MUST update this `README.md` at the end of every meaningful task, commit, or coding session.**

When updating `README.md`, always:
1. **Prefix every entry with `[P1]` or `[P2]`** (or `[Shared]` when touching contracts/docs used by both).
2. **Update Current Development Progress** with the date (`YYYY-MM-DD`), concise status of what was completed, and key files changed.
3. **Update Next Progression** so the next developer or AI agent immediately knows the next concrete steps for **`P1`** and **`P2`**.
4. **Protect the parallel-dev contract:** Do not change enums, table schemas, JWT claims, or sync payloads without updating [docs/api_contract.md](docs/api_contract.md) and bumping its version.
5. **Respect locked decisions:** Check [decisions.md](decisions.md) before changing stack choices, auth flow, local DB, backup strategy, or messaging providers.

---

## Current Development Progress

| Date | Owner | Status | Summary & Key Files |
| :--- | :--- | :--- | :--- |
| 2026-12-25 | **[Shared]** | Done | Locked all 11 architecture & product decisions and synced existing docs ([decisions.md](decisions.md), [complete_development_checklist.md](complete_development_checklist.md), [tech_stack_architecture_recommendation.md](tech_stack_architecture_recommendation.md), [final_mvp_verification_lookout_list.md](final_mvp_verification_lookout_list.md)). |
| 2026-12-25 | **[Shared]** | Done | Created 2-person work split and individual task sheets ([work_split.md](work_split.md), [p1.md](p1.md), [p2.md](p2.md)). |
| 2026-12-25 | **[Shared]** | Done | Completed Day-1 parallel-development contract & DB foundation: [docs/api_contract.md](docs/api_contract.md) (`v1.0.0`), [0001_initial_schema.sql](supabase/migrations/0001_initial_schema.sql) (20 tables), [0002_rls_and_audit.sql](supabase/migrations/0002_rls_and_audit.sql), [seed.sql](supabase/seed.sql), JSON mock fixtures, CSV import template, and [.env.example](.env.example). |
| 2026-12-25 | **[P1]** | Done | Updated local DB decision to **`isar_community ^3.4.1`** for Flutter `3.50.4` / Dart `3.14.4` / AGP `9.3.1` compatibility ([decisions.md](decisions.md), [tech_stack_architecture_recommendation.md](tech_stack_architecture_recommendation.md), [p1.md](p1.md)). |
| 2026-12-25 | **[P1]** | Done | Scaffolded Android-only Flutter app (`app/`, `minSdk 26`, `CAMERA`/`INTERNET` permissions), added P1 dependencies (`flutter_riverpod`, `isar_community`, `mobile_scanner`, `qr_flutter`, `pdf`, `printing`, `flutter_secure_storage`, `crypto`, `uuid`, `connectivity_plus`, `intl`), bundled `NotoSansTamil.ttf`, built canonical enums, `QrFormat`, `PinService`, `AppStrings` (`ta`/`en`), Material 3 `AppTheme`, 15 `isar_community` collections + `collections.g.dart`, `LocalSyncRepository` (with persisted 5s `syncAfter` undo), `LanguagePickerScreen`, and 5-tab `AppShell`. `flutter analyze`: **0 issues**; `flutter test`: **5/5 passing**. |
| 2026-12-25 | **[P1]** | Done | Installed Android `NDK 28.2.13676358` (via `android sdk install ndk/28.2.13676358`) and built baseline split-per-ABI release APKs with zero patches (`AGP 9.3.1`, `Kotlin 2.4.20`, `CMake 3.22.1`, `isar_community 3.4.1`, bundled ML Kit verified inside APK): **`armeabi-v7a` 19.24 MB**, **`arm64-v8a` 23.40 MB**, **`x86_64` 25.65 MB** — all well under the **< 30 MB (`N2`)** target. |
| 2026-12-26 | **[Shared]** | Done | Verified alignment with [Library_Management_App_Development_Checklist.docx](Library_Management_App_Development_Checklist.docx) (`F1–F20`, `N1–N12`) and added phase-by-phase cost & tooling guardrails (Pilot, Scale, Impact; excluding unnecessary paid add-ons) to [p1.md](p1.md) and [p2.md](p2.md). |
| 2026-12-26 | **[Shared]** | Done | Synced all docs & seed SQL for 100% consistency: locked **Meta Cloud API (direct)**, **Resend Free (`F19`)**, **GitHub for Nonprofits**, one-time DLT/QR printing costs, **₹5,300–₹14,700** 20-school estimate, `isar_community`, **`F9` confirm/reject Lost prompt**, **`F17` pledge receipt sync**, and trimmed draft Tamil SMS templates in [seed.sql](supabase/seed.sql) to **≤ 70 chars** (67 / 63 chars). |
| 2026-12-26 | **[P1]** | Done | Wired `IsarService` + `LocalSyncRepository` + `LocalLibraryQueries` + `SampleSeedData` into Riverpod (`database_providers.dart`), connected live `connectivity_plus` sync badge & pending count, connected reactive `Home` (summary tiles + overdue list with IST calc & inactive badge), `Books`, and `Students` tabs (no photos per `N7`). `flutter analyze`: **0 issues**; `flutter test`: **8/8 passing**. |
| 2026-12-26 | **[P1]** | Done | Built offline-first Books & QR slice (`F1–F3`): `CatalogRepository` (book/copy CRUD, unique `TM-<CODE>-<6-DIGIT>` sequence, soft-deletes, queued 5s `syncAfter` mutations), `QrLabelPdfBuilder` (printable 3×8 A4 QR sticker PDF), `BooksScreen`, `BookDetailScreen`, `BookFormScreen`, and live `ScanScreen` (`mobile_scanner`, torch/pause, `TM1:` uncatalogued Admin vs. Volunteer handling, ISBN notice, manual search fallback). `flutter analyze`: **0 issues**; `flutter test`: **11/11 passing**. |
| 2026-12-26 | **[P1]** | Done | Built Students & School Settings slice (`F11, F12, N7`): `StudentsCsvParser` (exact template headers, Indian phone normalization, duplicate upsert dedupe, rejects `photo` columns), `StudentRepository`, `SettingsRepository`, `StudentsScreen` (class filter, Add/Edit + active toggle, offline CSV paste import, zero child photos), and `SchoolSettingsScreen` (loan days, borrowing limit, validated 1/7/30-day cadence, Saturday skip switch, holidays CRUD, editable Tamil SMS templates with live >70-char Unicode warning). `flutter analyze`: **0 issues**; `flutter test`: **14/14 passing**. |
| 2026-12-26 | **[P1]** | Done | Built Lending, Class Mode & Returns slice (`F4–F6, F9`): `LendingRepository` (IST due-date calc, active-only issue guard, borrowing-limit block returning held books, return condition tracking, auto Wish List creation on `damaged`, persisted 5s `syncAfter` `UndoTicket` + full reversal), `IssueBookScreen`, `ReturnBookScreen`, `ClassLendingScreen` (Skip/Finish loop + 5s Undo), and wired all flows into `ScanScreen`. `flutter analyze`: **0 issues**; `flutter test`: **16/16 passing**. |
| 2026-12-26 | **[P1]** | Done | Built Lost/Wish List & Conflict Notifications slice (`F9, F10, Q3`): `WishListRepository` (priority/status sorting, soft-delete, queued mutations), `WishListScreen` (filter chips, Add/Edit, Mark Pledged/Received), `NotificationsScreen` (double-issue `conflict_flagged` review & `Keep Earlier Loan` action), AppBar bell badge, and wired `F9` **Confirm Lost / Keep Overdue** actions on 30+ day overdue cards in `Home`. `flutter analyze`: **0 issues**; `flutter test`: **17/17 passing**. |
| 2026-12-26 | **[P1]** | Done | Built shared-phone offline security slice (`N6, N7`): added pure-Dart `encrypt` (`AES-256-GCM`), `FieldCryptoService` (per-class keys in `flutter_secure_storage`, `enc1:` envelope, RBAC `canViewParentPhone`), `LocalSessionService` (cached offline user profiles), `PinLockScreen` (4-digit setup/confirm/unlock/switch + 5-attempt lockout), and wired encryption into `StudentRepository`, `LocalSyncRepository` (outside write txn), `StudentsScreen`, and `AppShell`. `flutter analyze`: **0 issues**; `flutter test`: **21/21 passing**. Full Phase 1 release APKs verified **< 30 MB (`N2`)**: **`armeabi-v7a` 22.87 MB**, **`arm64-v8a` 26.53 MB**, **`x86_64` 28.84 MB**. |
| 2026-12-27 | **[Shared]** | Done | Added [CLAUDE.md](CLAUDE.md) (project rules, commands, layout, and invariants for Claude Code) for the move from Antigravity, including a rule to pull the other developer's pushes before each task. Release APK build re-verified: **`armeabi-v7a` 22.87 MB**, **`arm64-v8a` 26.53 MB**, **`x86_64` 28.84 MB**. No app code changed. |
| 2026-12-27 | **[P1]** | Done (device test pending) | Built ISBN pre-fill (`F13`): `Isbn` (check-digit validation, ISBN-10 → 13), `IsbnLookupService` (Open Library; Google Books only when built with `--dart-define=GOOGLE_BOOKS_API_KEY=...`, since its keyless quota is 0/day), `IsbnScannerScreen`, and wiring in `BookFormScreen` / `ScanScreen`. An ISBN already in the catalogue opens that book, including offline. Added `http` as a direct dependency. `flutter analyze`: **0 issues**; `flutter test`: **30/30 passing**. Release APKs: **`armeabi-v7a` 23.24 MB**, **`arm64-v8a` 26.84 MB**, **`x86_64` 29.21 MB**. |
| 2026-12-27 | **[P1]** | Done (device test pending) | Fixed four pre-pilot gaps: PIN required at every launch (`sessionUnlockedProvider`, `N6`), School Settings hidden from teachers, language choice remembered (`LanguagePreference`, `N4`), and QR camera scanning in Class Lending (`F5`, `ScanDebouncer`). `ScanScreen` now releases its camera for every screen opened on top and takes it back once that screen has closed. Also fixed Undo after Skip returning to the wrong student and a duplicate hero tag on the Books/Students buttons. `flutter analyze`: **0 issues**; `flutter test`: **34/34 passing**. APK sizes unchanged (`arm64-v8a` **26.84 MB**). |
| 2026-12-27 | **[P1]** | Done (device test pending) | Built `F14` 3-face review on return: optional `loved` / `okay` / `not_for_me` face plus optional teacher comment in `ReturnBookScreen`, saved to `LoanReviewEntity` and queued as a `loan_review` mutation with the 5s hold; Undo removes both. Payload mirrors the `loan_reviews` table; no contract change. Also fixed the due-date row overflowing on narrow screens. New [loan_review_test.dart](app/test/loan_review_test.dart) runs against a real Isar database. `flutter analyze`: **0 issues**; `flutter test`: **38/38 passing**. |
| — | **[P2]** | Not Started | Live Supabase (`ap-south-1`), Firebase Auth, MSG91/DLT, and GitHub Actions workflows not configured yet. |

---

## Next Progression

### P1 (Mobile App, Offline Engine & UX — `app/`)
1. **P1:** Share debug/release SHA-1/SHA-256 fingerprints + pinned toolchain (`Flutter 3.50.4`, `Dart 3.14.4`, `AGP 9.3.1`, `Kotlin 2.4.20`, `NDK 28.2.13676358`) with **P2**, and wait for `google-services.json` + staging Supabase URL/anon key.
2. **P1:** Wire **Firebase Auth Phone OTP** login UI + HTTP sync worker (`sync-push` / `sync-pull` / `resolve-loan-conflict` / `export-school-data`) per [api_contract.md](docs/api_contract.md) once P2 deploys Edge Functions.
3. **P1:** Test the `F14` review on a real phone. Next documented item that can start without P2: `F16` donation intake UI (app side). Test `F13` ISBN scanning and `F5` Class Lending scanning on a real phone (camera handover between screens). Known gap until OTP login: a profile with no PIN yet can be claimed by whoever sets its PIN first. ISBN lookup stays on Open Library only (decided 2026-12-27); titles it lacks, such as `9789382665540`, are typed in by hand. Google Books can be turned on later with an API key (see [CLAUDE.md](CLAUDE.md)). Watch APK headroom (`arm64-v8a` is **26.84 MB** vs. 30 MB target): enable R8 shrinking or trim `pointycastle` when adding Firebase Auth.
4. **P1:** Run real **Android 8+ / 2 GB RAM** device UAT (Tamil ligatures, 30-student airplane-mode drill, < 15s benchmark, QR scan speed).

### P2 (Backend, Security, Messaging, CI/CD & Web — `supabase/`, `web/`, `.github/workflows/`)
1. **P2:** Set up Tend & Mend–owned accounts (`N11`): GitHub branch protection, Supabase (`ap-south-1`), Firebase Auth (Phone OTP), Vercel, Google Play Console, and **MSG91 + DLT registration** (start early).
2. **P2:** Apply [0001_initial_schema.sql](supabase/migrations/0001_initial_schema.sql), [0002_rls_and_audit.sql](supabase/migrations/0002_rls_and_audit.sql), and [seed.sql](supabase/seed.sql) to staging Supabase; configure Firebase third-party JWT verification.
3. **P2:** Send `google-services.json` + staging Supabase URL/anon key to **P1**.
4. **P2:** Build `sync-push` / `sync-pull` / `resolve-loan-conflict` Edge Functions per [docs/api_contract.md](docs/api_contract.md) (pure `client_timestamp` conflict logic).
5. **P2:** Add daily encrypted GitHub Actions `pg_dump` backup workflow (keeps Supabase Free Tier warm + satisfies `N9`).

### Shared / Client Inputs Needed Before Pilot
- **Shared:** Review full referenced spec (`Q1–Q12`) and submit proposal to Nivetha Sakthivel.
- **Client → P2:** Final Tamil/English SMS wording (for MSG91 DLT approval), Tend & Mend account access, and Phase 2 donation payment link.

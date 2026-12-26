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
| — | **[P2]** | Not Started | Live Supabase (`ap-south-1`), Firebase Auth, MSG91/DLT, and GitHub Actions workflows not configured yet. |

---

## Next Progression

### P1 (Mobile App, Offline Engine & UX — `app/`)
1. **P1:** Build Issue, Class Lending loop (Skip/Finish), Return + condition log, borrowing-limit block showing held books, and **5s persisted Undo banner** (`F4–F6`).
2. **P1:** Wire `F9` **confirm Lost / reject (keep overdue)** prompt + Wish List UI (`F10`), and add online ISBN pre-fill (`F13`).
3. **P1:** Replace `parentPhoneEnc` placeholder with class-scoped AES encryption key in `flutter_secure_storage`, build offline 4-digit PIN switch UI (`N6, N7`), and share debug/release SHA-1/SHA-256 + pinned versions (`Flutter 3.50.4`, `Dart 3.14.4`, `AGP 9.3.1`, `Kotlin 2.4.20`, `NDK 28.2.13676358`) with **P2**.
4. **P1:** Re-run release `--split-per-abi` APK build check to confirm size stays well under **30 MB (`N2`)**.

### P2 (Backend, Security, Messaging, CI/CD & Web — `supabase/`, `web/`, `.github/workflows/`)
1. **P2:** Set up Tend & Mend–owned accounts (`N11`): GitHub branch protection, Supabase (`ap-south-1`), Firebase Auth (Phone OTP), Vercel, Google Play Console, and **MSG91 + DLT registration** (start early).
2. **P2:** Apply [0001_initial_schema.sql](supabase/migrations/0001_initial_schema.sql), [0002_rls_and_audit.sql](supabase/migrations/0002_rls_and_audit.sql), and [seed.sql](supabase/seed.sql) to staging Supabase; configure Firebase third-party JWT verification.
3. **P2:** Send `google-services.json` + staging Supabase URL/anon key to **P1**.
4. **P2:** Build `sync-push` / `sync-pull` / `resolve-loan-conflict` Edge Functions per [docs/api_contract.md](docs/api_contract.md) (pure `client_timestamp` conflict logic).
5. **P2:** Add daily encrypted GitHub Actions `pg_dump` backup workflow (keeps Supabase Free Tier warm + satisfies `N9`).

### Shared / Client Inputs Needed Before Pilot
- **Shared:** Review full referenced spec (`Q1–Q12`) and submit proposal to Nivetha Sakthivel.
- **Client → P2:** Final Tamil/English SMS wording (for MSG91 DLT approval), Tend & Mend account access, and Phase 2 donation payment link.

# lib_app — Tend and Mend Foundation Library Management App

Offline-first Android library management app (Tamil & English) for rural schools, built with **Flutter + Isar v3**, **Supabase (PostgreSQL, `ap-south-1`)**, **Firebase Auth (Phone OTP)**, **MSG91 SMS** (pilot; WhatsApp in Phase 2), and **Next.js on Vercel** (public donor/impact pages in Phase 2/3).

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
| — | **[P1]** | Not Started | `app/` Flutter + Isar v3 scaffold not created yet. |
| — | **[P2]** | Not Started | Live Supabase (`ap-south-1`), Firebase Auth, MSG91/DLT, and GitHub Actions workflows not configured yet. |

---

## Next Progression

### P1 (Mobile App, Offline Engine & UX — `app/`)
1. **P1:** Scaffold Flutter project in `app/` and pin compatible Flutter, Dart, Gradle, AGP, and Kotlin versions for **`isar` v3**.
2. **P1:** Bundle `Noto Sans Tamil` + English fonts (subset weights), configure Riverpod, Tamil/English localization, and 5-tab navigation shell.
3. **P1:** Measure baseline release APK size (`--split-per-ABI`) with `isar` + `mobile_scanner` (bundled ML Kit) + `pdf` to verify headroom under ~30 MB (`N2`).
4. **P1:** Build Isar v3 collections matching [0001_initial_schema.sql](supabase/migrations/0001_initial_schema.sql) and test against [sync_pull_sample.json](docs/mocks/sync_pull_sample.json) / [sync_push_sample.json](docs/mocks/sync_push_sample.json).
5. **P1:** Send debug/release SHA-1 & SHA-256 fingerprints + pinned Flutter/Gradle versions to **P2**.

### P2 (Backend, Security, Messaging, CI/CD & Web — `supabase/`, `web/`, `.github/workflows/`)
1. **P2:** Set up Tend & Mend–owned accounts (`N11`): GitHub branch protection, Supabase (`ap-south-1`), Firebase Auth (Phone OTP), Vercel, Google Play Console, and **MSG91 + DLT registration** (start early).
2. **P2:** Apply [0001_initial_schema.sql](supabase/migrations/0001_initial_schema.sql), [0002_rls_and_audit.sql](supabase/migrations/0002_rls_and_audit.sql), and [seed.sql](supabase/seed.sql) to staging Supabase; configure Firebase third-party JWT verification.
3. **P2:** Send `google-services.json` + staging Supabase URL/anon key to **P1**.
4. **P2:** Build `sync-push` / `sync-pull` / `resolve-loan-conflict` Edge Functions per [docs/api_contract.md](docs/api_contract.md) (pure `client_timestamp` conflict logic).
5. **P2:** Add daily encrypted GitHub Actions `pg_dump` backup workflow (keeps Supabase Free Tier warm + satisfies `N9`).

### Shared / Client Inputs Needed Before Pilot
- **Shared:** Review full referenced spec (`Q1–Q12`) and submit proposal to Nivetha Sakthivel.
- **Client → P2:** Final Tamil/English SMS wording (for MSG91 DLT approval), Tend & Mend account access, and Phase 2 donation payment link.

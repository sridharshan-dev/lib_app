# Two-Person Work Split
**Project:** Tend and Mend Foundation — Library Management App  
**Individual Task Sheets:** [p1.md](p1.md) (Mobile / Offline / UX) · [p2.md](p2.md) (Backend / Cloud / Web)  
**References:** [decisions.md](decisions.md) · [complete_development_checklist.md](complete_development_checklist.md) · [final_mvp_verification_lookout_list.md](final_mvp_verification_lookout_list.md)

---

## Ownership Overview (Low-Conflict Split)

| Owner | Primary Focus | Repo Ownership |
| :--- | :--- | :--- |
| **Person A** | **Mobile App, Offline Engine & UX** *(Flutter `3.50.4`, `isar_community`, Riverpod, Tamil UI, QR/PDF on-device)* | `app/`, `docs/teacher_quick_guide_ta.md` |
| **Person B** | **Backend, Security, Messaging, CI/CD & Web** *(Supabase, Firebase Auth JWT, MSG91, GitHub Actions, Next.js on Vercel)* | `supabase/`, `web/`, `.github/workflows/`, `docs/setup_and_admin_guide.md` |
| **Shared** | API/sync contract, Phase 0 client kickoff, bi-weekly APK review, UAT & Play Store release | `docs/api_contract.md`, `decisions.md` |

> **Why this split works:** Minimal merge conflicts (separate top-level folders), deep ownership of the hardest subsystems (offline Isar + Tamil UI vs. RLS + Firebase JWT + sync RPC + MSG91 + Next.js), and balanced workload across Phases 1–3.

---

## Day-1 Shared Contract (Freeze Before Parallel Coding)
Both people finish this together in the first 1–2 days so no one blocks the other:
- [ ] **Sync & RPC Contract:** Exact JSON payloads for push/pull sync, `idempotency_key`, UTC `client_timestamp`, `CONFLICT_FLAGGED` response shape, and error codes.
- [ ] **Data Model Alignment:** Postgres table/column names mapped 1:1 to `isar_community` collections (including `deleted_at`, `is_deleted`, minimal student fields, `Reminder` uniqueness key, and `school_settings`).
- [ ] **Firebase → Supabase JWT Claims:** Agree claim structure (`role`, `school_ids`, `assigned_class_ids`) used by both Supabase RLS and Flutter UI/local encryption scoping.
- [ ] **CSV/Excel Formats:** Column templates for student bulk import (`F11`) and full data export (`N9`).

---

## Phase 0: Discovery, Accounts & Foundation

### Person A (Mobile Foundation)
- [ ] Scaffold Flutter app and pin compatible Flutter, Dart, Gradle, AGP, and Kotlin versions for `isar` v3.
- [ ] Configure `Noto Sans Tamil` + English fonts and verify Tamil ligature rendering on an Android 8+ emulator/device (`N2, N4`).
- [ ] Set up localization scaffolding (Tamil / English, `N4`), Riverpod, and theme with large icon-paired touch targets (`N5`).
- [ ] Measure baseline release APK size (`--split-per-ABI`) with `isar` + `mobile_scanner` (bundled ML Kit) + `pdf` to verify headroom under ~30 MB (`N2`).

### Person B (Cloud, Auth & Repo Foundation)
- [ ] Configure GitHub repo branch protection, PR checks, and initial Supabase (`ap-south-1`) + Firebase project configs.
- [ ] Design & apply initial Postgres schema migrations:
  - [ ] Soft-delete columns (`deleted_at`, `is_deleted`) on all core tables (`N9`)
  - [ ] `audit_logs` table recording actor, timestamp, entity, and before/after diffs (`N8`)
  - [ ] Minimal `students` fields (`first_name`, `class`, `roll_number`, `gender`, `parent_phone`, `is_active` — **no child photos**, `N7`)
  - [ ] `reminders` table with unique constraint preventing duplicate loan/type/day sends (`F8`)
  - [ ] `school_settings` (loan period, borrowing limit, editable 1/7/30-day cadence, Saturday flag, holiday calendar, English/Tamil templates)
- [ ] Configure Firebase Auth (Phone OTP) → Supabase third-party JWT verification & baseline RLS policies (`N6, N8`).
- [ ] Start **MSG91** account setup, DLT Entity/Sender ID registration, and Tamil/English Unicode template submissions (takes lead time!).

### Shared
- [ ] Review full spec (`Q1–Q12`), finalize proposal & payment milestones for Nivetha Sakthivel.
- [ ] Ensure all accounts are created under **Tend and Mend Foundation’s name (`N11`)**: GitHub, Supabase, Firebase, Google Play Console, Vercel, MSG91.

---

## Phase 1: Pilot MVP (1 School, Feb–Apr 2027)

### Person A (Mobile App & Offline Engine)
- [ ] **Startup, Auth & Navigation:**
  - [ ] First-launch language picker (Tamil / English, switchable in App Settings) (`N4`).
  - [ ] Phone OTP login UI wired to Firebase Auth + school picker (shown when 2+ schools).
  - [ ] **Shared-phone 4-digit PIN (`N6, N7`):** per-user salted/hashed PIN in `flutter_secure_storage` + encrypted local parent-phone fields scoped by role/class.
  - [ ] Persistent 5-tab bar: `Home`, `Scan` (center), `Books`, `Students`, `More` (`N5`).
- [ ] **Catalogue, QR & Students (`F1–F3`, `F11–F13`):**
  - [ ] Book list/detail/add/edit screens & copy management (`F1`).
  - [ ] Unique copy ID generation + on-device A4 QR sticker sheet PDF export (`qr_flutter` + `pdf`/`printing`, `F2`).
  - [ ] Camera QR scanner (`mobile_scanner`, bundled ML Kit) + manual copy ID/title search fallback (`F3`).
  - [ ] Uncatalogued QR edge case (Admin: `"Add this book"`; Volunteer: ask admin).
  - [ ] ISBN barcode lookup via Google Books / Open Library API with offline manual fallback (`F13`).
  - [ ] Student CRUD UI + Excel/CSV bulk import screen (`F11`).
  - [ ] School settings UI (`F12`) & hide inactive students from Issue picker while keeping open loans on Overdue list.
- [ ] **Lending, Class Mode & Returns (`F4–F6`):**
  - [ ] Issue flow with borrowing limit check + currently held books modal (`F4`).
  - [ ] Class lending loop with **Skip** & **Finish** buttons (`F5`).
  - [ ] Return flow with condition logging (`F6`).
  - [ ] **5-second Undo (`F6`):** persisted Isar `sync_after` (+5s) hold that survives backgrounding.
- [ ] **Offline-First Engine & UI (`N1`):**
  - [ ] `isar_community` local-first repository layer for all daily actions.
  - [ ] Background sync worker (`connectivity_plus` / WorkManager) sending idempotent payloads.
  - [ ] Persistent sync status indicator (Online / Offline / Syncing / Pending count).
  - [ ] Admin notification UI for `CONFLICT_FLAGGED` double-issue loans + resolution action.
  - [ ] Home screen Today's tiles + daily overdue list (`F7`), Wish List UI (`F10`), and Lost/Damaged prompts (`F9`).

### Person B (Backend, Sync, Reminders & CI/CD)
- [ ] **Auth & Server-Side RBAC (`N8`):**
  - [ ] Complete RLS policies for Super Admin, School Admin/Headmaster (cannot log donations), and Teacher/Volunteer (parent phones restricted to admins & that class's teacher).
  - [ ] Audit-log Postgres triggers recording actor, timestamp, entity, and before/after diffs (`N8`).
  - [ ] Firebase custom-claims / user-management Edge Functions (Users screen backend, school/class assignments).
- [ ] **Sync API & Conflict Engine (`N1`, `Q3`):**
  - [ ] Idempotent push/pull sync RPCs / Edge Functions handling soft deletes (`deleted_at`) & `idempotency_key`.
  - [ ] Pure `client_timestamp` double-issue conflict logic: earliest loan wins; later loan persisted as `CONFLICT_FLAGGED` + admin notification record.
  - [ ] Server-side validation for borrowing limits, inactive student edge cases, and role guards.
- [ ] **Overdue Reminders & Wish List Loop (`F8–F10`, `F12`):**
  - [ ] Daily **8:00 AM** `pg_cron` + Edge Function skipping **Sundays + configured holidays** (Saturdays configurable per school).
  - [ ] **MSG91 SMS** dispatch using editable English/Tamil DB templates & 1/7/30-day cadence (`F8`).
  - [ ] Enforce 1 message per loan/type/day via `reminders` table constraint.
  - [ ] 30-day overdue flagging → Lost prompt + auto-create Wish List item on **Lost** or **Damaged** (`F9, F10`).
- [ ] **Backups, Export & CI/CD (`N9`, `Q9`):**
  - [ ] Daily encrypted **GitHub Actions `pg_dump`** backup workflow (keeps Supabase Free Tier warm + satisfies `N9`) + documented restore test.
  - [ ] Automated **bi-weekly Android APK build** workflow via GitHub Actions (`Q9`) + APK size check gate (< ~30 MB).
  - [ ] One-click full data **Excel/CSV export** Edge Function (`N9`) + UI trigger spec for Person A.
  - [ ] Seed data scripts + mock staging data (500+ books, 30+ students, aged 30-day overdue loans) for UAT.

### Pilot Balance Check
*Phase 1 Flutter UI/offline scope is slightly larger than backend core.* **Rebalance rule:** Person B owns **all** CI/CD, signing, staging test data, Excel/CSV export generation, and backend API tests — and picks up non-offline Settings/Users/Wish List screens in Flutter if Person A is bottlenecked on Isar sync or class lending.

---

## Phase 2: Scale (2+ Schools, May–Aug 2027)

### Person A (Mobile App)
- [ ] **F14 (Must):** 3-face emoji review on return + optional teacher comment (Isar offline + sync).
- [ ] **F15 (Must):** Multi-school switcher UI + local Isar school-scope cache clearing/partitioning + Super Admin combined view UI.
- [ ] **F16 (Must):** Donation intake UI (donor, books received, suitability flag, bulk add to stock with new QR codes, `"Donated by"` credit).
- [ ] **F17 (Admin side in app):** In-app admin confirmation flow for incoming donor pledges.

### Person B (Backend, Messaging & Public Web)
- [ ] **F15 (Backend):** Strict multi-school RLS scoping verification + cross-school Super Admin aggregate views/RPCs.
- [ ] **F16 (Backend):** Donation schema, RLS (block School Admins), audit logging, and bulk copy creation RPC.
- [ ] **WhatsApp Business API (`F8` expansion):** Add **Meta Cloud API (direct, ₹0 platform fee)** + Meta Tamil Utility templates alongside MSG91 SMS fallback.
- [ ] **F17 (Public Web):** Build **Next.js on Vercel** public donor web page (no login) reading live public wish list view + `"Adopt a book"` pledge form linking to Tend and Mend's payment link (zero student PII exposed).

---

## Phase 3: Impact & Reporting (Sep–Oct 2027)

### Person A (Mobile App & Final Polish)
- [ ] **F18 (Must):** Impact dashboard UI in app (books issued, active readers, top books, girls/boys split; filterable by school & month).
- [ ] Performance tuning, final Tamil copy polish, Play Store screenshots/assets, and release build verification.

### Person B (Analytics, Reports & Public Impact)
- [ ] **F18 (Backend):** Optimized SQL views/RPCs for impact metrics (per school & monthly aggregations).
- [ ] **F19 (Must):** Automated monthly PDF report generator per school (Edge Function + `pg_cron` + automated email delivery via **Resend Free tier: 3,000 emails/mo = ₹0**).
- [ ] **F20 (Should):** Public impact page in **Next.js on Vercel** with shareable link (non-PII aggregate metrics).

---

## Shared UAT & Deliverables Split

From [final_mvp_verification_lookout_list.md](final_mvp_verification_lookout_list.md) — **cross-test each other's work**:

| UAT Area | Primary Tester | Driver/Fixer |
| :--- | :--- | :--- |
| Low-end Android 8+ / 2 GB RAM & < 30 MB APK (`N2`) | Person B | Person A |
| Airplane mode 30-student drill & < 15s benchmark (`N1, N3`) | Person B | Person A |
| Double-issue conflict test (Phone A vs. Phone B) | Both | A + B |
| 5s undo + app backgrounding (`F6`) & QR fallback (`F3`) | Person B | Person A |
| Tamil font inspection & 3-tap usability (`N4, N5`) | Person B | Person A |
| Sunday / Saturday / Holiday skip & duplicate SMS block (`F8, F12`) | Person A | Person B |
| 30-day Lost → Wish List loop (`F9, F10`) | Person A | A + B |
| RBAC parent-phone leak test (UI + direct API) & Admin donation block (`N7, N8`) | Person A | Person B |
| Shared-phone offline PIN switch & encrypted field check (`N6, N7`) | Person B | Person A |
| Soft delete, CSV/Excel export & encrypted `pg_dump` restore test (`N9`) | Person A | Person B |

### End-of-Phase Deliverables
- **Person A:** Release APK / Play Store bundle, one-page Tamil quick guide for teachers, mobile demo video recording.
- **Person B:** GitHub repo/handover hygiene, setup & admin guide, code/RLS/backup documentation (`N12`), completed test report.
- **Shared:** Play Store submission under Tend and Mend’s account (`N11`) & pilot handover walkthrough.

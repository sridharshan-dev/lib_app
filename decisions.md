# Locked Architecture & Product Decisions
**Project:** Tend and Mend Foundation — Library Management App  
**Last Updated:** 2026-12-26  
**Source Checklist:** [Library_Management_App_Development_Checklist.docx](Library_Management_App_Development_Checklist.docx) (`F1–F20`, `N1–N12`)

All technical and MVP product decisions are finalized below and reflected across the project checklists, architecture spec, and task sheets.

---

## Decision Log

| # | Area | Decision | Key Implementation Notes |
| :- | :--- | :--- | :--- |
| 1 | **Build Approach (Q1)** | Custom MVP (Flutter + Supabase) | Over no-code (AppSheet) for offline sync, <30 MB APK, Tamil fonts, and zero per-user licensing fees. |
| 2 | **Authentication & RLS (N6, N8)** | **Firebase Auth (Phone OTP) + Supabase third-party JWT** | Configure Supabase to verify Firebase JWTs and map role/school claims so RLS enforces access server-side. |
| 3 | **Local Offline Database (N1)** | **`isar_community` (v3 fork, `^3.4.1`)** | Updated 2026-12-25 from unmaintained original `isar` v3 to `isar_community` for Flutter `3.50.4` / Dart `3.14.4` / AGP `9.3.1` compatibility. |
| 4 | **Pilot Hosting & Backups (N7, N9)** | **Supabase Free Tier (`ap-south-1`) + scheduled GitHub Actions `pg_dump`** | ₹0/mo pilot hosting; scheduled job keeps the free-tier project warm and produces encrypted daily backups. Revisit Pro tier around 3–5+ schools. |
| 5 | **Offline Conflict Resolution (Q3)** | **Pure `client_timestamp`** | Earliest `client_timestamp` wins automatically; later loan is stored as `CONFLICT_FLAGGED` for School Admin review. |
| 6 | **5-Second Undo Queue (F6)** | **Persisted in `isar_community` with `sync_after` (+5s)** | Sync worker ignores records until `sync_after` passes, so undo survives app backgrounding and never sends orphaned writes. |
| 7 | **Reminder Channel & Providers (Q4, F8)** | **SMS-only via MSG91 for Phase 1 pilot; Meta Cloud API (direct) in Phase 2** | DLT Entity/Sender ID + Unicode templates required (~₹5,000–₹5,900 one-time if NGO has no Entity ID). Keep Tamil SMS **≤ 70 chars** (1 UCS-2 credit). Avoid paid WhatsApp BSPs (Interakt/Gupshup). |
| 8 | **Reminder Cadence & Holidays (F8, F12)** | **1 / 7 / 30-day defaults, editable per school** | English + Tamil templates stored in DB (default `ta`). Default non-school days: **Sundays + configured holidays** (Saturdays configurable per school). At 30 days (`F9`), admin can **confirm Lost** (adds Wish List item) or **reject** (keeps loan on overdue list). |
| 9 | **QR Scanner Bundling (N2)** | **Bundled ML Kit model (`mobile_scanner`)** | Works on devices without Google Play Services. Baseline split-per-ABI release APKs verified **19.24–25.65 MB** (< 30 MB target). A4 QR sticker printing ~₹200–₹500/school. |
| 10 | **Shared-Phone Offline Security (N6, N7)** | **Per-user salted/hashed PIN + encrypted local fields scoped by role/class** | PINs stored via `flutter_secure_storage`; switching users offline never exposes another class's parent phone numbers. |
| 11 | **Public Donor & Impact Web (F17, F20)** | **Next.js on Vercel (Free hobby tier)** | Reads public wish list & impact views from Supabase with no student PII exposed; uses existing donation link (no payment gateway fee). Marking pledged books `received` updates both `wish_list_items` and linked `donor_pledges`. |
| 12 | **Phase 3 Report Emails & GitHub Tier (`F19, N10, N11`)** | **Resend Free tier (3,000 emails/mo = ₹0) + GitHub for Nonprofits** | Keeps recurring infra lean (`₹0` email & Team repo costs). Avoid paid email add-ons for `F19`. |

---

## Key Technical Watch-Outs to Handle During Build
- **Pinned toolchain for `isar_community`:** Locked `Flutter 3.50.4`, `Dart 3.14.4`, `AGP 9.3.1`, `Kotlin 2.4.20`, `NDK 28.2.13676358`, `CMake 3.22.1`, and `isar_community ^3.4.1`.
- **APK size check early:** Baseline verified on 2026-12-25 (`armeabi-v7a` **19.24 MB**, `arm64-v8a` **23.40 MB**, `x86_64` **25.65 MB**); re-check after adding Firebase Auth & Supabase client.
- **Clock skew awareness:** Since conflict resolution uses pure `client_timestamp`, test how the School Admin conflict banner presents loans when timestamps are close or clearly skewed.
- **GitHub Actions backup security:** Encrypt `pg_dump` output (e.g., GPG/age) before uploading to backup storage/artifacts, and set retention + restore test steps before pilot launch.

---

## Remaining External / Non-Code Inputs (From Client)
These are not architecture blockers for schema design or scaffolding, but must be gathered before pilot launch:
- Full referenced spec (`Q5–Q6`, `Q8`, `Q10–Q12`, UI screens, and exact final DLT-approved Tamil/English SMS wording).
- Tend and Mend Foundation accounts (`N11`): GitHub org (apply for GitHub for Nonprofits), Supabase project (`ap-south-1`), Firebase project, Google Play Console, Vercel, Resend, and MSG91 + DLT Entity/Sender ID registration.
- Pilot school data: initial book list, student roster format (Excel/CSV), holiday calendar, and existing payment link for Phase 2 donations.

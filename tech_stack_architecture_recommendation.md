# Tech Stack & Architecture Specification
**Project:** Tend and Mend Foundation — Rural School Library App  
**Context:** Offline-first, Android 8+ (2 GB RAM, <30 MB APK), Tamil & English UI, low running cost, India data residency, easy nonprofit handover.

---

## 1. Core Recommendation: Custom Build vs. No-Code Pilot (Q1)
* **Recommendation:** Go straight to a **custom lightweight MVP** (built with Flutter + Firebase/Supabase) rather than a no-code tool like AppSheet.
* **Why:**
  * **Offline Reliability (N1):** No-code tools struggle with deterministic local-first writes, custom conflict resolution (two phones issuing the same book offline), and 5-second local undo queues.
  * **Hardware & Size Limits (N2):** Low-cost Android 8+ phones with 2 GB RAM need a compiled, lean APK (<30 MB).
  * **Per-User Pricing (N10):** No-code platforms typically charge per user/month, which quickly becomes unsustainable across 5–20 rural schools.
  * **Tamil Typography (N4):** Custom rendering ensures crisp Tamil glyphs without broken ligatures on older Android WebViews.

---

## 2. Application Stack (Q2)

| Layer | Technology | Rationale |
| :--- | :--- | :--- |
| **Mobile App** | **Flutter (Dart)** | Compiles natively to ARM, smooth performance on Android 8+ / 2 GB RAM, small release APK (target < 30 MB with tree-shaking & split-per-ABI), `mobile_scanner` with **bundled ML Kit model** (works without Play Services), and reliable Tamil font bundling (`Noto Sans Tamil`). |
| **Local Offline DB** | **Isar (`isar_community` v3 fork)** | Fast NoSQL object store on-device, maintained for Flutter 3.50+ / Dart 3.14+ / AGP 8+ namespace support. Every scan, issue, return, and condition log is written locally first before queuing for sync. Zero waiting on mobile networks. |
| **State Management** | **Riverpod** | Predictable, testable, and lightweight; simplifies reactive sync-status badges and offline queue listeners. |
| **Backend & Database** | **Supabase (PostgreSQL)** *(Hosted in Mumbai `ap-south-1`)* | Open-source, easy GitHub handover, India data residency (**N7**), strict Row-Level Security (RLS) for server-side role enforcement (**N8**), and **Free Tier + scheduled GitHub Actions `pg_dump` backup** for the pilot (keeps project warm & satisfies **N9** at ₹0/mo). |
| **Authentication** | **Firebase Auth (Phone OTP)** + Supabase third-party JWT + local encrypted **4-digit PIN** | Reliable SMS OTP delivery in India; Supabase configured to verify Firebase JWTs for RLS. Per-user salted/hashed PINs stored via `flutter_secure_storage` with **encrypted local fields scoped by role/class** for shared school phones (**N6, N7**). |
| **Scheduled Jobs & Email** | **Supabase Edge Functions + pg_cron + Resend Free** | Runs the daily 8:00 AM overdue check (skips Sundays + school-configured holidays; Saturdays configurable; editable 1/7/30-day cadence & English/Tamil DB templates) and monthly PDF report generation (`F19`, emailed via **Resend Free: 3,000 emails/mo = ₹0** or Google Workspace for Nonprofits). |
| **QR & PDF Generation** | **`qr_flutter` + `pdf` / `printing` packages** | Generates unique copy IDs and A4 sticker sheet PDFs (`F2`) directly on-device or via cloud function for offline/low-bandwidth printing. |
| **ISBN Pre-fill (`F13`)** | **Google Books API / Open Library API** | Free tier barcode lookup when online; graceful manual fallback when offline. |
| **Public Donor Web (`F17`, `F20`)** | **Next.js** hosted on **Vercel** *(Free hobby tier)* | Full-stack React flexibility; reads public wish list & impact views from Supabase without exposing private student data. |
| **CI/CD & Ownership** | **GitHub + GitHub Actions** *(GitHub for Nonprofits)* | All source code, cloud configs, daily pilot DB backups, and Play Store builds under Tend and Mend’s accounts (**N11**). Automated APK builds every 2 weeks (Q9). |

---

## 3. Offline Sync & Conflict Resolution Strategy (Q3)
1. **Local-First Writes:** Every action (Issue, Return, Condition Log, Emoji Review) is immediately persisted to local **`isar_community`** with a `sync_status` (`PENDING`, `SYNCED`, `CONFLICT`), a UUID `idempotency_key`, a UTC `client_timestamp`, and a `sync_after` timestamp.
2. **5-Second Undo (`F6`):** The mutation is persisted immediately in Isar with `sync_after = now + 5s`. Sync skips records until `sync_after` passes, so undo survives app backgrounding and never creates orphaned server records.
3. **Background Sync:** Triggered automatically when connectivity returns via `connectivity_plus` / Android WorkManager, with a visible sync badge in the app header.
4. **Conflict Resolution (Double-Issue Offline):**
   * Server validates `copy_id` status using **pure `client_timestamp`**.
   * **Winner:** Earlier `client_timestamp` is committed as the active loan automatically.
   * **Loser:** Later loan is stored with status `CONFLICT_FLAGGED` and surfaced in the School Admin’s notifications to resolve manually. No silent overwrites or duplicate loans.

---

## 4. WhatsApp & SMS Providers (Q4)
* **Pilot (Phase 1):** **SMS-only via MSG91**.
* **Phase 2:** Add **WhatsApp Business API** alongside SMS fallback.

| Channel | Phase | Recommended Provider | Approx. Cost (India) | Template Approval Process |
| :--- | :--- | :--- | :--- | :--- |
| **SMS (Pilot Primary)** | **Phase 1** | **MSG91** | ~₹0.15–₹0.25 per SMS | Register **DLT Entity & Sender ID** (~₹5,000–₹5,900 one-time if NGO has no Entity ID) + approve Tamil (**≤ 70 chars** for 1 UCS-2 credit) & English Unicode templates. |
| **WhatsApp Business API** | **Phase 2** | **Meta Cloud API (Direct)** *(avoid paid BSPs)* | **₹0 platform fee**; ~₹0.12–₹0.35 per utility message | Submit Tamil templates under **Utility** category in Meta Business Manager (e.g., 1-day and 7-day overdue notices with placeholders for student name, book title, due date). Approval typically takes 24–48 hours. |

* **Safety Control:** Every dispatched message is logged in the `Reminder` table with `date`, `loan_id`, and `reminder_type` so a parent never receives the same message twice in one day.
* **Schedule Defaults (`F8`, `F12`):** Daily at **8:00 AM** skipping **Sundays + school-configured holidays** (Saturdays configurable per school). Default **1/7/30-day** intervals and **English + Tamil templates** are stored in the DB and editable per school.

---

## 5. Estimated Monthly Running Costs (N10, Q7)
*(Assumes nonprofit/free tiers where applicable, ~200–300 students per school; pilot backups via GitHub Actions `pg_dump`)*

| Scale | Hosting (Supabase + Vercel) | WhatsApp / SMS Reminders | Auth (OTP) | Total Estimated / Month |
| :--- | :--- | :--- | :--- | :--- |
| **1 School (Pilot)** | ₹0 (Free tier + GH Actions backup) | ₹150 – ₹400 *(SMS-only)* | ₹0 (Free tier) | **₹150 – ₹400** |
| **5 Schools** | ₹0 – ₹2,100 (Free or Pro) | ₹750 – ₹2,000 | ₹0 – ₹100 | **₹750 – ₹4,200** *(2–5 schools from ₹300/mo on Free tier)* |
| **20 Schools** | ₹2,100 – ₹4,500 (Supabase Pro) + ₹0 – ₹1,700 (Vercel) + ₹0 (Resend Free) | ₹3,000 – ₹8,000 | ₹200 – ₹500 | **₹5,300 – ₹14,700** |

* **One-Time Setup:** Google Play Console (\$25 / ~₹2,100), TRAI DLT Entity + templates (~₹5,000–₹5,900 if not already registered), MSG91 initial wallet (₹1,000–₹2,000), and A4 QR sticker printing (~₹200–₹500 / school).
* **Excluded:** No-code per-user licenses, paid WhatsApp BSP subscriptions (Interakt/Gupshup), payment gateway fees (`F17` uses existing donation link), and paid email services for `F19`.
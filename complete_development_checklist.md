# Complete Development Checklist
**Project:** Tend and Mend Foundation — Library Management App  
**Coverage:** Phase 0 through Phase 3, all Functional (`F1–F20`), Non-Functional (`N1–N12`), User Flows, Edge Cases, and Deliverables.

---

## Phase 0: Discovery, Accounts & Foundation
- [ ] Review full spec (UI screens, development map, role matrix, data model, test checklist).
- [ ] Submit proposal to Nivetha Sakthivel answering Q1–Q12 with cost/timeline table and payment milestones.
- [ ] Set up accounts under **Tend and Mend Foundation’s name (`N11`)**:
  - [ ] GitHub Repository
  - [ ] Cloud/Database project (India region, `ap-south-1`, per `N7`)
  - [ ] Google Play Console account
  - [ ] DLT-registered SMS provider account (**MSG91**, Phase 1 pilot)
  - [ ] WhatsApp Business API account *(deferred to Phase 2)*
- [ ] Design database schema with:
  - [ ] Soft-delete columns (`deleted_at`, `is_deleted`) on all core tables (`N9`)
  - [ ] Audit log table recording actor, timestamp, entity, and before/after diffs (`N8`)
  - [ ] Strict minimal student fields: `first_name`, `class`, `roll_number`, `gender`, `parent_phone`, `is_active` — **NO child photos (`N7`)**
  - [ ] `Reminder` table to enforce max 1 message per loan/type/day
- [ ] Bundle Tamil & English fonts (`Noto Sans Tamil`) and verify ligature rendering on Android 8+ (`N2, N4`).

---

## Phase 1: Pilot MVP (Target: 1 School, Feb–Apr 2027)

### 1.1 Startup, Auth & Navigation
- [ ] **First-launch language picker:** Tamil / English (`N4`), switchable anytime in App Settings.
- [ ] **Authentication (`N6`):**
  - [ ] Phone OTP login
  - [ ] 4-digit PIN setup & unlock for shared school phones (per-user salted/hashed PIN in `flutter_secure_storage` + encrypted local fields scoped by role/class)
- [ ] **School picker:** Shown only if user is assigned to 2+ schools.
- [ ] **Persistent Bottom Tab Bar (5 tabs):**
  - [ ] `Home` (Today's tiles, Overdue list, Send reminder, Notifications)
  - [ ] `Scan` (Center tab — QR camera, Issue book, Return book, Class lending, Success + undo)
  - [ ] `Books` (Book list, Book detail, Add/edit book, Print QR labels, Wish list)
  - [ ] `Students` (Class list, Student list, Student profile, Import Excel)
  - [ ] `More` (Donations, Reports, School settings, Users, App settings)
- [ ] **Server-Side Role-Based Access Control (`N8`):**
  - [ ] Super admin (all schools, catalogue, donations, wish list, reports)
  - [ ] School admin / Headmaster (own school, catalogue, students, lending, reminders, reports; **cannot log donations**)
  - [ ] Teacher / Volunteer (issue/return, condition log, reviews; **parent phones visible only to admins and that class's teacher**)

### 1.2 Catalogue, QR & Scanning (`F1–F3`, `F13`)
- [ ] **F1 (Must):** Catalogue of titles & individual copies: `title`, `author`, `language`, `reading_level`, `category`, `ISBN`, `cover_photo`, `shelf`, `condition`, `status`.
- [ ] **F2 (Must):** Generate unique copy IDs and export printable QR labels as A4 sticker sheet PDFs.
- [ ] **F3 (Must):** Camera QR scanner to open copy details directly; manual search by copy ID or title as fallback when QR is unreadable.
- [ ] **F13 (Should):** ISBN barcode scan to pre-fill book details (when online).
- [ ] **Edge Case — Uncatalogued Book:** When scanning a QR not in the catalogue, show `"Add this book"` for admins; show message to ask the admin for volunteers.

### 1.3 Students & School Settings (`F11–F12`)
- [ ] **F11 (Must):** Student records — add manually and bulk import from Excel/CSV.
- [ ] **F12 (Must):** School settings — loan period (days), borrowing limit (books per student), reminder timing (1, 7, 30 days), and school holiday calendar.
- [ ] **Edge Case — Inactive Student:** Hide students who left the school from the Issue picker, while keeping their open loans visible on the overdue list.

### 1.4 Lending, Class Mode & Returns (`F4–F6`)
- [ ] **F4 (Must) Issue flow:** Scan copy → if `on shelf`, pick class → pick student → check borrowing limit (if at limit, **stop and show books currently held**) → save loan & auto-set due date from school's loan period.
- [ ] **F5 (Must) Class lending mode:** Scan books in sequence in a loop against the class list, advancing to the next student after each scan, with **Skip** and **Finish** buttons.
- [ ] **F6 (Must) Return flow:** Scan copy → if `with a child`, record condition → close loan.
- [ ] **Undo (`F6` & Edge Case):** 5-second undo banner/button after issue or return that persists a `sync_after` (+5s) hold in Isar (survives backgrounding) and reverses the local write **before** it syncs.

### 1.5 Offline-First Engine & Sync (`N1`)
- [ ] Write every daily action (issue, return, condition log, review, student lookup) to local **`isar_community`** first.
- [ ] Automatic background sync when connectivity is detected.
- [ ] Visible sync status indicator (Online / Offline / Syncing / Pending count).
- [ ] Idempotent sync payload + conflict handling: if two phones issue the same copy offline, compare pure `client_timestamp` — keep the earlier loan and flag the later loan (`CONFLICT_FLAGGED`) to the school admin.

### 1.6 Overdue Tracking, Reminders & Wish List (`F7–F10`)
- [ ] **F7 (Must):** Daily overdue list per class teacher on the Home screen.
- [ ] **F8 (Must):** Scheduled server job running daily at **8:00 AM** on **school days only** (default skips Sundays + holidays from `F12`; Saturdays configurable per school):
  - [ ] Due today: appears on teacher's list.
  - [ ] 1 day late: send 1st Tamil reminder to parent via **SMS (MSG91)** *(WhatsApp Business API added in Phase 2)*.
  - [ ] 7 days late: send 2nd reminder and flag the child.
  - [ ] Editable English + Tamil message templates and editable 1/7/30-day intervals per school stored in DB.
  - [ ] Log every sent message in `Reminder` table so no parent gets the same message twice in one day.
- [ ] **F9 (Must):** At 30 days late, prompt school admin to **confirm Lost** or **reject** (keeping unconfirmed loans on the overdue list). Marking **Lost** or **Damaged** automatically creates a Wish List item.
- [ ] **F10 (Must):** Wish list — add, edit, prioritize, and mark items as `pledged` or `received`.

### 1.7 Non-Functional Requirements (`N2–N9`)
- [ ] **N2:** Tested smooth on Android 8+ phones with 2 GB RAM; APK size < ~30 MB (uses **bundled ML Kit** via `mobile_scanner` so scanning works without Play Services; monitor size with split-per-ABI).
- [ ] **N3:** Single issue or return takes < 15 seconds; class of 30 completed in one library period.
- [ ] **N4:** Full Tamil & English localization, switchable anytime; clean font rendering on low-end phones.
- [ ] **N5:** Large touch targets, icons with every label, max 3 taps for main tasks.
- [ ] **N7:** India data hosting where possible; minimal student fields; no child photos; restricted parent phone access.
- [ ] **N8:** Server-side RBAC, TLS encryption in transit, audit log of edits/deletions.
- [ ] **N9:** Soft deletes only, daily automated backups (via scheduled **GitHub Actions `pg_dump`** on Supabase Free Tier for pilot), one-click export of all data to Excel/CSV at any time.

### 1.8 Pilot Delivery Cadence
- [ ] Ship working test build (APK) every **2 weeks** for teachers to test (`Q9`).

---

## Phase 2: Scale (Target: 2+ Schools, May–Aug 2027)
- [ ] **F14 (Must):** 3-face emoji review on return + optional teacher comment (works offline and syncs).
- [ ] **F15 (Must):** Multi-school support:
  - [ ] School switcher for users in 2+ schools.
  - [ ] Strict data scoping per school (enforced by server RLS).
  - [ ] Combined Super Admin view across all schools.
- [ ] **F16 (Must):** Donation intake: log donor, books received, suitability flag, bulk add to stock (with new QR codes), and `"Donated by"` credit on each copy.
- [ ] **F17 (Must):** Public donor web page (**Next.js on Vercel**, separate, no login) reading live wish list data with an `"Adopt a book"` pledge form linking to Tend and Mend's existing payment link, plus admin confirmation flow.
- [ ] **WhatsApp Business API reminders (`F8` expansion):** Add **Meta Cloud API (direct, ₹0 platform fee)** alongside MSG91 SMS fallback.

---

## Phase 3: Impact & Reporting (Target: Sep–Oct 2027)
- [ ] **F18 (Must):** Dashboard showing books issued, active readers, top books, and girls/boys split, filterable by school and month.
- [ ] **F19 (Must):** Automated monthly PDF report per school, emailed automatically via **Resend Free tier (3,000 emails/mo = ₹0)**.
- [ ] **F20 (Should):** Public impact page with a shareable link.

---

## Deliverables Checklist (End of Every Phase)
- [ ] Working Android app (APK for testing, then Play Store release under Tend and Mend's account).
- [ ] Full source code pushed to Tend and Mend's GitHub repository.
- [ ] Setup guide, code documentation (`N12`), Admin guide, and **one-page Tamil quick guide** for teachers.
- [ ] Short demo video of the main flows.
- [ ] Completed test report covering the checklist in the full spec.
# API, Sync & Data Contract (P1 ↔ P2)
**Project:** Tend and Mend Foundation — Library Management App  
**Contract Version:** `v1.2.0` (2026-12-29)  
**Purpose:** Single source of truth allowing **P1 (`app/`)** and **P2 (`supabase/`, `web/`)** to build Phase 1 independently in parallel.  
**Companion Files:**
- Schema DDL: [0001_initial_schema.sql](../supabase/migrations/0001_initial_schema.sql)
- RLS & Audit Triggers: [0002_rls_and_audit.sql](../supabase/migrations/0002_rls_and_audit.sql)
- Sync & Conflict Engine: [0003_sync_engine.sql](../supabase/migrations/0003_sync_engine.sql)
- Overdue Reminders: [0004_overdue_reminders.sql](../supabase/migrations/0004_overdue_reminders.sql)
- Seed Data: [seed.sql](../supabase/seed.sql)
- Mock Fixtures: [sync_push_sample.json](mocks/sync_push_sample.json) · [sync_pull_sample.json](mocks/sync_pull_sample.json)
- Student CSV Template: [students_import_template.csv](templates/students_import_template.csv)
- Env Variables: [.env.example](../.env.example)

**Changes in `v1.2.0`:** the daily overdue job is defined (6.8), including how the app recognises a flagged child. No enum, table, claim or sync payload changed.

**Changes in `v1.1.0`:** `sync-push` also accepts `class`, `school_settings` and `reminder_template` (section 5 already listed them as Push); retry, ordering and cursor rules written down (6.1, 6.2); `resolve-loan-conflict` response defined (6.3); `SERVER_ERROR` added (6.7). Schema: one active loan per copy is enforced by a unique index, and a soft-deleted student no longer blocks its roll number.

---

## 1. Conventions
- **Primary Keys:** UUIDv4 generated **client-side** (allows offline `isar_community` creates to sync with zero ID remapping).
- **Timestamps:** ISO-8601 UTC (`2027-02-15T04:30:00.000Z`). Business date calculations (overdue days, 8:00 AM reminders, `sent_date`, holidays) always use **`Asia/Kolkata` (IST)**.
- **Soft Deletes (`N9`):** Never hard-delete core rows. Set `is_deleted = true`, `deleted_at = now()`. Sync pulls **include** soft-deleted rows so devices remove/tombstone them locally.
- **Delta Sync Cursor:** Every synced table carries a server-assigned monotonic `sync_version` (`BIGINT`, set by Postgres trigger on every `INSERT`/`UPDATE`). Clients pull changes where `sync_version > last_sync_version`.
- **Breaking Changes:** Require bumping contract version and notifying the other developer before merging.

---

## 2. Canonical Enums (Use Exact Strings in Postgres, Dart & JSON)

| Enum | Values |
| :--- | :--- |
| `app_role` | `super_admin`, `school_admin`, `teacher` *(volunteers use `teacher` with assigned class IDs)* |
| `language_code` | `ta`, `en` |
| `gender` | `girl`, `boy`, `other` |
| `copy_status` | `on_shelf`, `borrowed`, `lost`, `damaged`, `retired` |
| `book_condition` | `new`, `good`, `fair`, `poor`, `damaged` |
| `loan_status` | `active`, `returned`, `lost`, `conflict_flagged`, `conflict_resolved` |
| `reminder_type` | `overdue_day_1`, `overdue_day_7`, `overdue_day_30` |
| `reminder_channel` | `sms`, `whatsapp` |
| `reminder_status` | `queued`, `sent`, `failed`, `skipped_duplicate`, `skipped_holiday` |
| `wish_list_status` | `open`, `pledged`, `received`, `cancelled` |
| `wish_list_priority` | `high`, `medium`, `low` |
| `pledge_status` | `pending`, `confirmed`, `cancelled` |
| `emoji_rating` | `loved`, `okay`, `not_for_me` *(3-face review, `F14`)* |
| `notification_type` | `loan_conflict`, `overdue_lost_prompt`, `donor_pledge`, `system` |
| `sync_status` *(client-only)* | `pending`, `synced`, `conflict`, `failed` |

---

## 3. Firebase Auth → Supabase Third-Party JWT Claims
**IMPORTANT:** Supabase requires top-level JWT claim `"role": "authenticated"` to run RLS policies as the Postgres `authenticated` role. Never overwrite `"role"` with app roles.

Set these **Firebase Custom Claims** (by P2's `manage_user_claims` Edge Function):
```json
{
  "role": "authenticated",
  "app_user_id": "11111111-1111-4111-8111-111111111111",
  "app_role": "teacher",
  "school_ids": ["aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"],
  "assigned_class_ids": ["c0000003-0000-4000-8000-000000000003"]
}
```
- **Client header:** Pass Firebase ID token as `Authorization: Bearer <firebase_id_token>` on every Supabase RPC / REST / Edge Function call.
- **Unassigned / deactivated users:** `users.is_active = false` blocks all RLS access even if a cached Firebase token has not expired yet.
- **Parent phone access (`N7, N8`):** Enforced both in RLS and column exposure: `students` rows with `parent_phone` are readable only by `super_admin`, `school_admin` (own school), and `teacher` assigned to that `class_id`. Other teachers read via the `students_public_directory` view (which omits `parent_phone`).

---

## 4. QR Code, Copy ID & Cover Photo Formats

### Copy ID & QR Payload (`F2, F3`)
- **School Code (`schools.code`):** Uppercase alphanumeric, 2–6 chars (e.g., `TM01`, `PILOT`).
- **Human-readable Copy ID (`book_copies.copy_code`):** `TM-<SCHOOL_CODE>-<6-DIGIT-NUM>` (e.g., `TM-TM01-000142`).
- **QR Payload String:** `TM1:<copy_code>` (e.g., `TM1:TM-TM01-000142`).
  - Prefix `TM1:` lets the scanner distinguish app QR codes from arbitrary barcodes/URLs.
  - If payload starts with `TM1:` and `copy_code` is not found locally/remotely → uncatalogued QR flow (`"Add this book"` for admins; `"Ask admin"` for teachers/volunteers).
  - If barcode is EAN-13 / ISBN → route to `F13` ISBN lookup (when online).
  - Manual search (`F3`) strips `TM1:` prefix if pasted, matches `copy_code` (case-insensitive) or `books.title`.

### Cover Photos (`F1`)
- **Supabase Storage bucket:** `book-covers` (public read, authenticated admin write).
- **Path format:** `<school_id>/<book_id>.jpg`
- **Client constraint:** Resize max width 480 px, JPEG/WebP quality 75, max **200 KB**.
- **Fallback:** `books.cover_photo_url` may store a Google Books / Open Library HTTPS URL when online or remain `null` (rendered with a category placeholder icon).

---

## 5. 1:1 Table ↔ Isar Collection Summary
Full column definitions live in [0001_initial_schema.sql](../supabase/migrations/0001_initial_schema.sql).

| Table / Collection | Sync Direction | Offline Write Allowed | Notes |
| :--- | :--- | :--- | :--- |
| `schools` | Pull | No | Scoped by `school_ids` |
| `school_settings` | Pull / Push (admin) | Admin online-preferred | Loan period, borrowing limit, 1/7/30-day cadence, `skip_saturdays` |
| `school_holidays` | Pull / Push (admin) | Yes | Local IST `holiday_date` |
| `reminder_templates` | Pull / Push (admin) | Admin online-preferred | `en` + `ta` SMS/WhatsApp templates |
| `users` | Pull (own school) | No | Role & phone metadata (no secrets) |
| `user_school_assignments` | Pull | No | Maps user ↔ school ↔ role |
| `classes` | Pull / Push (admin) | Yes | `teacher_user_ids` assignment stored in `class_teachers` |
| `class_teachers` | Pull / Push (admin) | No | Authoritative class assignment for parent-phone RBAC |
| `students` | Pull / Push (admin) | Yes | **NO child photos.** `parent_phone` encrypted locally on shared devices |
| `books` | Pull / Push (admin) | Yes | Title-level metadata |
| `book_copies` | Pull / Push | Condition/status via loans | Unique `copy_code` per school |
| `loans` | Pull / Push | **Yes (primary)** | Idempotent via `idempotency_key`; conflict resolved by pure `client_timestamp` |
| `loan_reviews` | Pull / Push | **Yes (Phase 2, `F14`)** | 3-face emoji + optional comment |
| `reminders` | Pull (read-only) | No (server cron only) | Unique `(loan_id, reminder_type, sent_date)` |
| `wish_list_items` | Pull / Push (admin) | Yes | Auto-created server-side on Lost/Damaged |
| `donations` | Pull / Push (super_admin) | No (Phase 2, `F16`) | Blocked for `school_admin` |
| `donor_pledges` | Pull / Push (admin confirm) | No (Phase 2, `F17`) | Created from public web page |
| `admin_notifications` | Pull / Push (mark read) | Mark read only | `loan_conflict`, `overdue_lost_prompt`, `donor_pledge` |
| `audit_logs` | Server-only | No | Populated by Postgres triggers |

---

## 6. Sync & RPC Endpoints (Supabase Edge Functions / Postgres RPCs)

All authenticated endpoints require `Authorization: Bearer <firebase_id_token>` and `Content-Type: application/json`.

### 6.1 `POST /functions/v1/sync-push`
Pushes queued offline mutations **after** their local Isar `sync_after` (+5s undo hold) has passed.
- **Request:** See [sync_push_sample.json](mocks/sync_push_sample.json).
  - Top-level: `school_id`, `device_id`, `mutations[]` (max 100 per batch, ordered by `client_timestamp ASC`).
  - Each mutation: `idempotency_key` (UUID), `entity` (`loan` | `loan_return` | `book` | `book_copy` | `student` | `wish_list_item` | `school_holiday` | `loan_review` | `notification_read` | `class` | `school_settings` | `reminder_template`), `op` (`upsert` | `soft_delete`), `client_timestamp` (UTC ISO-8601), `payload`.
- **Conflict Rule (`Q3` — pure `client_timestamp`):**
  - If two offline phones issue the same `copy_id` (both `op: "upsert"`, `entity: "loan"`, `status: "active"`):
    - Compare stored `issued_at_client` vs. incoming `client_timestamp`.
    - **Earlier `client_timestamp` wins** (`status = 'active'`, `book_copies.status = 'borrowed'`).
    - **Later loan** is saved with `status = 'conflict_flagged'` and `conflict_with_loan_id = <winner_id>`, plus an `admin_notifications` row (`type = 'loan_conflict'`).
    - If the **incoming** loan is earlier than the previously committed loan, the server swaps them (incoming becomes `active`, previous becomes `conflict_flagged`) and returns both IDs in `conflicts[]` (`{ "winning_loan_id", "losing_loan_id" }`).
    - On an exact tie the loan already stored stays active.
    - If the winning loan is then returned, and a flagged loan was issued at or after that return, it was not a real double issue: the flagged loan becomes `active` and its notification is resolved.
- **Processing rules:**
  - Mutations are applied in `client_timestamp` order. When timestamps are equal, parents go first (`class`, `book`, `book_copy`, `student`, `loan`, `loan_return`, then the rest), so match results by `idempotency_key`, not by position.
  - Each mutation succeeds or fails on its own. `rejected` ones are not remembered, so the same key can be sent again.
  - Resending an applied key returns `duplicate`. Resending a `conflict_flagged` key returns `conflict_flagged` again, so a phone that lost the first response still learns of it.
  - Keys missing from a `payload` keep their stored value.
  - `client_timestamp` must be ISO-8601 with a time zone. For a new loan it is stored as `issued_at_client`.
  - **Teachers** may push `loan` (issue only), `loan_return` and `loan_review`, plus the `wish_list_item` created by their own damaged return. Everything else is `FORBIDDEN_ROLE`.
  - The server creates the Wish List item for a lost or damaged copy. If the phone also sends one for that copy, the phone's item replaces it, so only one remains.
  - A copy with an active loan stays `borrowed`, even if a `book_copy` push says `on_shelf`.
- **Response (`200 OK`):**
  ```json
  {
    "server_time": "2027-02-15T04:31:05.120Z",
    "conflicts": [],
    "results": [
      { "idempotency_key": "...", "status": "applied", "server_version": 1042 },
      { "idempotency_key": "...", "status": "duplicate", "server_version": 1042 },
      {
        "idempotency_key": "...",
        "status": "conflict_flagged",
        "server_version": 1043,
        "conflict_with_loan_id": "...",
        "error_code": "DOUBLE_ISSUE_CONFLICT"
      },
      {
        "idempotency_key": "...",
        "status": "rejected",
        "error_code": "BORROW_LIMIT_EXCEEDED",
        "message": "Student already holds 2 books."
      }
    ]
  }
  ```

### 6.2 `POST /functions/v1/sync-pull`
Fetches incremental changes for a single school since the client's last `sync_version`.
- **Request:**
  ```json
  {
    "school_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "since_version": 0,
    "limit": 500
  }
  ```
- **Response (`200 OK`):** See [sync_pull_sample.json](mocks/sync_pull_sample.json).
  - Returns `server_time`, `next_version`, `has_more`, and `changes` object keyed by table name (including soft-deleted rows where `is_deleted: true`).
  - `students` rows automatically omit `parent_phone` for teachers not assigned to that `class_id`.
  - `users` never includes `firebase_uid`; teachers receive only their own `users` and `user_school_assignments` rows.
  - `limit` is 1–1000 (default 500). A page can run slightly over so rows sharing a version stay together. Keep pulling from `next_version` while `has_more` is true.
  - **Cursor is per user, per school.** What a user may see depends on their role and classes, so restart from `since_version: 0` when another user signs in on the phone, or when the user's role or class assignments change.

### 6.3 `POST /functions/v1/resolve-loan-conflict` *(Admin only)*
Resolves a `conflict_flagged` double-issue loan.
- **Request:** `{ "winning_loan_id": "...", "losing_loan_id": "...", "resolution_note": "..." }`
- **Behavior:** Marks chosen loan `active`, other loan `conflict_resolved` (soft note preserved), updates `book_copies.status`, marks `admin_notifications` resolved, logs to `audit_logs`. A winner that was already returned or lost keeps that status. Safe to repeat.
- **Response:** `{ "server_time": "...", "loans": [{ "id": "...", "status": "active", "server_version": 1050 }] }` (both loans).

### 6.4 `POST /functions/v1/export-school-data` *(Admin only, `N9`)*
Streams/returns a signed temporary URL to a ZIP/CSV bundle containing all school tables (excluding deleted secrets).
- **Request:** `{ "school_id": "...", "format": "csv" | "xlsx", "include_deleted": false }`
- **Response:** `{ "download_url": "...", "expires_at": "..." }`

### 6.5 `POST /functions/v1/manage-user-claims` *(Super Admin / School Admin)*
Creates/updates user role, school assignments, and class assignments, then refreshes Firebase custom claims.
- **Guard:** `school_admin` may only manage `teacher` roles inside their own `school_id`; cannot assign `super_admin`.

### 6.6 Public Views & Pledge Endpoint (Phase 2/3, `web/` — No Auth)
- `GET` Supabase REST `public_wish_list` view — returns only `id`, `school_name`, `title`, `author`, `language`, `reading_level`, `priority`, `status`, `qty_needed`. **Zero student PII.**
- `GET` Supabase REST `public_impact_summary` view — returns aggregate monthly counts (`school_name`, `month`, `books_issued`, `active_readers`, `girls_count`, `boys_count`, `top_books`). **Zero student PII.**
- `POST /functions/v1/submit-donor-pledge` — inserts into `donor_pledges` (`status = 'pending'`) with rate limiting and creates `admin_notifications` (`donor_pledge`).
- **Admin pledge confirmation / receipt (`F17`):** When an admin marks a pledged book as `received`, update `wish_list_items.status = 'received'` and ensure any linked `donor_pledges` rows are marked `confirmed`.
- **30-day Lost prompt (`F9`):** Admins can either **confirm Lost** (marks `loans.status = 'lost'`, `book_copies.status = 'lost'`, creates `wish_list_items` entry) or **reject / dismiss** (marks `admin_notifications.is_read = true` / `resolved_at`, keeping the loan `active` on the overdue list).

### 6.7 Standard Error Codes
| Code | HTTP / Result | Meaning |
| :--- | :--- | :--- |
| `UNAUTHENTICATED` | `401` | Missing/invalid/expired Firebase JWT |
| `FORBIDDEN_ROLE` | `403` | Role not allowed (e.g., `school_admin` logging donation) |
| `FORBIDDEN_SCHOOL` | `403` | User not assigned to `school_id` |
| `DOUBLE_ISSUE_CONFLICT` | `conflict_flagged` | Earlier loan holds copy; saved for admin review |
| `BORROW_LIMIT_EXCEEDED` | `rejected` | Student at `school_settings.borrowing_limit` |
| `STUDENT_INACTIVE` | `rejected` | Cannot issue new loan to inactive student |
| `COPY_NOT_FOUND` | `rejected` | Uncatalogued `copy_id` |
| `COPY_UNAVAILABLE` | `rejected` | Copy is `lost`, `damaged`, or `retired` |
| `VALIDATION_ERROR` | `400` / `rejected` | Missing required field or invalid enum |
| `SERVER_ERROR` | `500` | Unexpected failure; keep the queue and retry later |

Whole-request failures return `{ "error_code": "...", "message": "..." }` with the HTTP status above.

### 6.8 Daily Overdue Job (`F8, F9, F12` — server only)
Runs at **8:00 AM IST** through `pg_cron`, on school days only: never on Sundays or `school_holidays`, and not on Saturdays when `skip_saturdays` is on. Days late = today (IST) − `due_date`, for `active` loans.

| Days late (defaults, editable per school) | What happens |
| :--- | :--- |
| `reminder_day_1` (1) up to `reminder_day_2` | One SMS to the parent; `reminders` row `overdue_day_1` |
| `reminder_day_2` (7) up to `lost_prompt_days` | One SMS to the parent; `reminders` row `overdue_day_7`, which **flags the child** |
| `lost_prompt_days` (30) onwards | No SMS. One `overdue_lost_prompt` in `admin_notifications` (`ref_entity = 'loan'`, `ref_id` = loan id); not raised again after the admin answers |

- A reminder that falls on a non-school day goes out on the next school day. Each type is sent once per loan.
- **Flagged child:** a student with an `active` loan that has an `overdue_day_7` row in `reminders`, whatever that row's `status`. Phones already receive these rows through `sync-pull`. The flag ends when the book is returned.
- `status`: `queued` → `sent` or `failed` (reason in `error_detail`). A `failed` one is tried again on the next school day while it is still in its range. Skipped days leave no row, so `skipped_holiday` and `skipped_duplicate` are not used.
- Text comes from the active `sms` template in the school's `default_language`, with `{{student_name}}`, `{{book_title}}` and `{{due_date}}` (`DD-MM-YYYY`) filled in. In Tamil messages a long book title is shortened to stay within 70 characters.
- `POST /functions/v1/send-reminders` sends the queued rows. Only `pg_cron` calls it, with the header `x-cron-secret`; the app never does.

---

## 7. Shared-Phone Local Security Rules (`N6, N7`)
1. **PIN Storage:** 4-digit PIN is hashed with a per-user random 16-byte salt (SHA-256 or PBKDF2/Argon2) and stored in `flutter_secure_storage` keyed by `app_user_id`. Never store plaintext PINs.
2. **Local Field Encryption:** In `isar_community`, `students.parent_phone_enc` is encrypted using a per-class AES-256 key stored inside `flutter_secure_storage` (or cleared/unreadable unless the active PIN-unlocked user holds that `class_id` or admin role).
3. **Cache Policy on User Switch:** UI queries always filter by the active unlocked user's `app_role`, `school_ids`, and `assigned_class_ids`. When switching out of a class teacher session, clear decrypted in-memory state immediately.
4. **Lockout:** After 5 wrong PIN attempts, require online Phone OTP re-login for that user.

---

## 8. Student Bulk Import CSV Format (`F11`)
File template: [students_import_template.csv](templates/students_import_template.csv)  
Required UTF-8 CSV headers:
`class_name,section,roll_number,first_name,gender,parent_phone,is_active`
- `gender`: `girl` | `boy` | `other` (case-insensitive)
- `parent_phone`: E.164 (`+919876543210`) or 10-digit Indian mobile (client normalizes to `+91XXXXXXXXXX`)
- `is_active`: `true` | `false` (default `true`)
- Duplicate key within a school: `(class_name, section, roll_number)` updates existing row rather than duplicating.
- **No photo column allowed (`N7`).**

---

## 9. Day-1 Handshake Exchange (Quick One-Time Swap)
| Item | From → To | Purpose |
| :--- | :--- | :--- |
| `google-services.json` + Firebase project ID | P2 → P1 | Android Phone OTP auth |
| Debug & Release SHA-1 / SHA-256 fingerprints | P1 → P2 | Firebase Phone OTP allowlist |
| Pinned Flutter/Dart/Gradle/AGP/Kotlin versions | P1 → P2 | GitHub Actions bi-weekly APK build |
| Supabase staging URL + anon key + test JWTs | P2 → P1 | Integration testing against `ap-south-1` |
| Approved DLT Sender ID & final Tamil/English SMS text | Client → P2 | Live MSG91 SMS sending (`F8`) |
| Payment link URL (for Phase 2 `F17`) | Client → P2 | Public donor web page |

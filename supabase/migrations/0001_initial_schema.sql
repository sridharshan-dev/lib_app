-- =============================================================================
-- 0001_initial_schema.sql
-- Tend and Mend Foundation — Library Management App
-- Contract Version: v1.0.0 (2026-12-25)
-- Notes:
--   - UUIDv4 PKs support offline client-side generation (Isar v3).
--   - All core tables carry soft-delete columns (is_deleted, deleted_at).
--   - Monotonic sync_version supports incremental delta pulls.
--   - NO child photos stored on students table (N7).
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- -----------------------------------------------------------------------------
-- Enums (match docs/api_contract.md v1.0.0 exactly)
-- -----------------------------------------------------------------------------
CREATE TYPE app_role AS ENUM ('super_admin', 'school_admin', 'teacher');
CREATE TYPE language_code AS ENUM ('ta', 'en');
CREATE TYPE gender AS ENUM ('girl', 'boy', 'other');
CREATE TYPE copy_status AS ENUM ('on_shelf', 'borrowed', 'lost', 'damaged', 'retired');
CREATE TYPE book_condition AS ENUM ('new', 'good', 'fair', 'poor', 'damaged');
CREATE TYPE loan_status AS ENUM ('active', 'returned', 'lost', 'conflict_flagged', 'conflict_resolved');
CREATE TYPE reminder_type AS ENUM ('overdue_day_1', 'overdue_day_7', 'overdue_day_30');
CREATE TYPE reminder_channel AS ENUM ('sms', 'whatsapp');
CREATE TYPE reminder_status AS ENUM ('queued', 'sent', 'failed', 'skipped_duplicate', 'skipped_holiday');
CREATE TYPE wish_list_status AS ENUM ('open', 'pledged', 'received', 'cancelled');
CREATE TYPE wish_list_priority AS ENUM ('high', 'medium', 'low');
CREATE TYPE pledge_status AS ENUM ('pending', 'confirmed', 'cancelled');
CREATE TYPE emoji_rating AS ENUM ('loved', 'okay', 'not_for_me');
CREATE TYPE notification_type AS ENUM ('loan_conflict', 'overdue_lost_prompt', 'donor_pledge', 'system');

-- -----------------------------------------------------------------------------
-- Sync Version Sequence & Row Metadata Trigger
-- -----------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS global_sync_version_seq START 1;

CREATE OR REPLACE FUNCTION set_row_metadata()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.created_at := COALESCE(NEW.created_at, now());
  END IF;
  NEW.updated_at := now();
  NEW.sync_version := nextval('global_sync_version_seq');
  IF NEW.is_deleted = TRUE AND NEW.deleted_at IS NULL THEN
    NEW.deleted_at := now();
  ELSIF NEW.is_deleted = FALSE THEN
    NEW.deleted_at := NULL;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- -----------------------------------------------------------------------------
-- Schools, Settings, Holidays & Reminder Templates
-- -----------------------------------------------------------------------------
CREATE TABLE schools (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code         TEXT NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9]{2,6}$'),
  name         TEXT NOT NULL,
  district     TEXT,
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE school_settings (
  school_id         UUID PRIMARY KEY REFERENCES schools(id),
  loan_period_days  INTEGER NOT NULL DEFAULT 7 CHECK (loan_period_days BETWEEN 1 AND 60),
  borrowing_limit   INTEGER NOT NULL DEFAULT 2 CHECK (borrowing_limit BETWEEN 1 AND 10),
  reminder_day_1    INTEGER NOT NULL DEFAULT 1 CHECK (reminder_day_1 >= 1),
  reminder_day_2    INTEGER NOT NULL DEFAULT 7 CHECK (reminder_day_2 > reminder_day_1),
  lost_prompt_days  INTEGER NOT NULL DEFAULT 30 CHECK (lost_prompt_days > reminder_day_2),
  skip_saturdays    BOOLEAN NOT NULL DEFAULT FALSE,
  default_language  language_code NOT NULL DEFAULT 'ta',
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted        BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at        TIMESTAMPTZ,
  sync_version      BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE school_holidays (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  holiday_date DATE NOT NULL,
  label        TEXT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq'),
  UNIQUE (school_id, holiday_date)
);

CREATE TABLE reminder_templates (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id        UUID NOT NULL REFERENCES schools(id),
  reminder_type    reminder_type NOT NULL,
  channel          reminder_channel NOT NULL DEFAULT 'sms',
  language         language_code NOT NULL,
  body_template    TEXT NOT NULL,
  dlt_template_id  TEXT,
  is_active        BOOLEAN NOT NULL DEFAULT TRUE,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted       BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at       TIMESTAMPTZ,
  sync_version     BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq'),
  UNIQUE (school_id, reminder_type, channel, language)
);

-- -----------------------------------------------------------------------------
-- Users, Assignments & Classes
-- -----------------------------------------------------------------------------
CREATE TABLE users (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  firebase_uid TEXT NOT NULL UNIQUE,
  full_name    TEXT NOT NULL,
  phone        TEXT NOT NULL UNIQUE CHECK (phone ~ '^\+91[0-9]{10}$'),
  global_role  app_role NOT NULL DEFAULT 'teacher',
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE user_school_assignments (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID NOT NULL REFERENCES users(id),
  school_id    UUID NOT NULL REFERENCES schools(id),
  role         app_role NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq'),
  UNIQUE (user_id, school_id)
);

CREATE TABLE classes (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  name         TEXT NOT NULL,
  section      TEXT NOT NULL DEFAULT 'A',
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq'),
  UNIQUE (school_id, name, section)
);

CREATE TABLE class_teachers (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  class_id     UUID NOT NULL REFERENCES classes(id),
  user_id      UUID NOT NULL REFERENCES users(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq'),
  UNIQUE (class_id, user_id)
);

-- -----------------------------------------------------------------------------
-- Students (STRICT minimal fields — NO child photos per N7)
-- -----------------------------------------------------------------------------
CREATE TABLE students (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  class_id     UUID NOT NULL REFERENCES classes(id),
  first_name   TEXT NOT NULL,
  roll_number  TEXT NOT NULL,
  gender       gender NOT NULL,
  parent_phone TEXT NOT NULL CHECK (parent_phone ~ '^\+91[0-9]{10}$'),
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq'),
  UNIQUE (school_id, class_id, roll_number)
);

-- -----------------------------------------------------------------------------
-- Donations (Phase 2, F16 — referenced by book_copies)
-- -----------------------------------------------------------------------------
CREATE TABLE donations (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id        UUID NOT NULL REFERENCES schools(id),
  donor_name       TEXT NOT NULL,
  donor_contact    TEXT,
  books_received   INTEGER NOT NULL CHECK (books_received >= 1),
  is_suitable      BOOLEAN NOT NULL DEFAULT TRUE,
  received_date    DATE NOT NULL DEFAULT ((now() AT TIME ZONE 'Asia/Kolkata')::date),
  notes            TEXT,
  logged_by_user_id UUID REFERENCES users(id),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted       BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at       TIMESTAMPTZ,
  sync_version     BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

-- -----------------------------------------------------------------------------
-- Books & Individual Copies (F1, F2, F13)
-- -----------------------------------------------------------------------------
CREATE TABLE books (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id       UUID NOT NULL REFERENCES schools(id),
  title           TEXT NOT NULL,
  author          TEXT,
  language        language_code NOT NULL DEFAULT 'ta',
  reading_level   TEXT,
  category        TEXT,
  isbn            TEXT,
  cover_photo_url TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted      BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at      TIMESTAMPTZ,
  sync_version    BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE book_copies (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  book_id      UUID NOT NULL REFERENCES books(id),
  copy_code    TEXT NOT NULL UNIQUE,
  shelf        TEXT,
  condition    book_condition NOT NULL DEFAULT 'good',
  status       copy_status NOT NULL DEFAULT 'on_shelf',
  donation_id  UUID REFERENCES donations(id),
  donated_by   TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted   BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at   TIMESTAMPTZ,
  sync_version BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

-- -----------------------------------------------------------------------------
-- Loans & Phase 2 Reviews (F4–F6, F14, Q3)
-- -----------------------------------------------------------------------------
CREATE TABLE loans (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id             UUID NOT NULL REFERENCES schools(id),
  copy_id               UUID NOT NULL REFERENCES book_copies(id),
  student_id            UUID NOT NULL REFERENCES students(id),
  issued_by_user_id     UUID REFERENCES users(id),
  returned_to_user_id   UUID REFERENCES users(id),
  issued_at_client      TIMESTAMPTZ NOT NULL,
  returned_at_client    TIMESTAMPTZ,
  due_date              DATE NOT NULL,
  status                loan_status NOT NULL DEFAULT 'active',
  condition_on_issue    book_condition NOT NULL DEFAULT 'good',
  condition_on_return   book_condition,
  conflict_with_loan_id UUID REFERENCES loans(id),
  resolution_note       TEXT,
  notes                 TEXT,
  device_id             TEXT,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted            BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at            TIMESTAMPTZ,
  sync_version          BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE loan_reviews (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id       UUID NOT NULL REFERENCES schools(id),
  loan_id         UUID NOT NULL UNIQUE REFERENCES loans(id),
  student_id      UUID NOT NULL REFERENCES students(id),
  book_id         UUID NOT NULL REFERENCES books(id),
  rating          emoji_rating NOT NULL,
  teacher_comment TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted      BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at      TIMESTAMPTZ,
  sync_version    BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

-- -----------------------------------------------------------------------------
-- Reminders (F8 — max 1 message per loan/type/day enforced by DB)
-- -----------------------------------------------------------------------------
CREATE TABLE reminders (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id         UUID NOT NULL REFERENCES schools(id),
  loan_id           UUID NOT NULL REFERENCES loans(id),
  student_id        UUID NOT NULL REFERENCES students(id),
  reminder_type     reminder_type NOT NULL,
  channel           reminder_channel NOT NULL DEFAULT 'sms',
  sent_date         DATE NOT NULL DEFAULT ((now() AT TIME ZONE 'Asia/Kolkata')::date),
  status            reminder_status NOT NULL DEFAULT 'queued',
  provider_msg_id   TEXT,
  error_detail      TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted        BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at        TIMESTAMPTZ,
  sync_version      BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE UNIQUE INDEX uq_reminders_once_per_day
  ON reminders (loan_id, reminder_type, sent_date)
  WHERE status IN ('queued', 'sent') AND is_deleted = FALSE;

-- -----------------------------------------------------------------------------
-- Wish List & Public Donor Pledges (F9, F10, F17)
-- -----------------------------------------------------------------------------
CREATE TABLE wish_list_items (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id       UUID NOT NULL REFERENCES schools(id),
  source_book_id  UUID REFERENCES books(id),
  source_copy_id  UUID REFERENCES book_copies(id),
  title           TEXT NOT NULL,
  author          TEXT,
  language        language_code NOT NULL DEFAULT 'ta',
  reading_level   TEXT,
  priority        wish_list_priority NOT NULL DEFAULT 'medium',
  status          wish_list_status NOT NULL DEFAULT 'open',
  qty_needed      INTEGER NOT NULL DEFAULT 1 CHECK (qty_needed >= 1),
  reason          TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted      BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at      TIMESTAMPTZ,
  sync_version    BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE donor_pledges (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  wish_list_item_id UUID NOT NULL REFERENCES wish_list_items(id),
  school_id         UUID NOT NULL REFERENCES schools(id),
  donor_name        TEXT NOT NULL,
  donor_email       TEXT,
  donor_phone       TEXT,
  qty_pledged       INTEGER NOT NULL DEFAULT 1 CHECK (qty_pledged >= 1),
  payment_reference TEXT,
  status            pledge_status NOT NULL DEFAULT 'pending',
  confirmed_by      UUID REFERENCES users(id),
  confirmed_at      TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted        BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at        TIMESTAMPTZ,
  sync_version      BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

-- -----------------------------------------------------------------------------
-- Admin Notifications, Sync Idempotency & Audit Log (N8, Q3)
-- -----------------------------------------------------------------------------
CREATE TABLE admin_notifications (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  type          notification_type NOT NULL,
  title         TEXT NOT NULL,
  body          TEXT NOT NULL,
  ref_entity    TEXT,
  ref_id        UUID,
  is_read       BOOLEAN NOT NULL DEFAULT FALSE,
  resolved_at   TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  is_deleted    BOOLEAN NOT NULL DEFAULT FALSE,
  deleted_at    TIMESTAMPTZ,
  sync_version  BIGINT NOT NULL DEFAULT nextval('global_sync_version_seq')
);

CREATE TABLE sync_idempotency_log (
  idempotency_key UUID PRIMARY KEY,
  school_id       UUID NOT NULL REFERENCES schools(id),
  user_id         UUID REFERENCES users(id),
  device_id       TEXT,
  entity          TEXT NOT NULL,
  result_status   TEXT NOT NULL,
  response_json   JSONB NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE audit_logs (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID,
  actor_uid    UUID,
  entity_table TEXT NOT NULL,
  entity_id    UUID,
  action       TEXT NOT NULL CHECK (action IN ('INSERT', 'UPDATE', 'DELETE')),
  before_data  JSONB,
  after_data   JSONB,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- Indexes for Delta Pull, Overdue Queries & Lookup Speed
-- -----------------------------------------------------------------------------
CREATE INDEX idx_students_school_sync ON students (school_id, sync_version);
CREATE INDEX idx_books_school_sync ON books (school_id, sync_version);
CREATE INDEX idx_copies_school_sync ON book_copies (school_id, sync_version);
CREATE INDEX idx_copies_book ON book_copies (book_id) WHERE is_deleted = FALSE;
CREATE INDEX idx_loans_school_sync ON loans (school_id, sync_version);
CREATE INDEX idx_loans_active_copy ON loans (copy_id) WHERE status = 'active' AND is_deleted = FALSE;
CREATE INDEX idx_loans_active_student ON loans (student_id) WHERE status = 'active' AND is_deleted = FALSE;
CREATE INDEX idx_loans_overdue ON loans (school_id, due_date) WHERE status = 'active' AND is_deleted = FALSE;
CREATE INDEX idx_reminders_school_date ON reminders (school_id, sent_date);
CREATE INDEX idx_wish_list_school_sync ON wish_list_items (school_id, sync_version);
CREATE INDEX idx_notifications_school_sync ON admin_notifications (school_id, sync_version);
CREATE INDEX idx_audit_entity ON audit_logs (entity_table, entity_id);

-- -----------------------------------------------------------------------------
-- Attach set_row_metadata() trigger to all synced tables
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'schools', 'school_settings', 'school_holidays', 'reminder_templates',
    'users', 'user_school_assignments', 'classes', 'class_teachers',
    'students', 'donations', 'books', 'book_copies', 'loans', 'loan_reviews',
    'reminders', 'wish_list_items', 'donor_pledges', 'admin_notifications'
  ] LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_metadata BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION set_row_metadata();',
      tbl, tbl
    );
  END LOOP;
END;
$$;

-- -----------------------------------------------------------------------------
-- Public Non-PII Views (Phase 2/3, web/ — ZERO student PII)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public_wish_list AS
SELECT
  w.id,
  s.name AS school_name,
  w.title,
  w.author,
  w.language,
  w.reading_level,
  w.priority,
  w.status,
  w.qty_needed
FROM wish_list_items w
JOIN schools s ON s.id = w.school_id
WHERE w.is_deleted = FALSE
  AND s.is_deleted = FALSE
  AND w.status IN ('open', 'pledged');

CREATE OR REPLACE VIEW public_impact_summary AS
SELECT
  s.id AS school_id,
  s.name AS school_name,
  date_trunc('month', l.issued_at_client AT TIME ZONE 'Asia/Kolkata')::date AS month,
  COUNT(l.id) AS books_issued,
  COUNT(DISTINCT l.student_id) AS active_readers,
  COUNT(DISTINCT l.student_id) FILTER (WHERE st.gender = 'girl') AS girls_count,
  COUNT(DISTINCT l.student_id) FILTER (WHERE st.gender = 'boy') AS boys_count
FROM loans l
JOIN schools s ON s.id = l.school_id
JOIN students st ON st.id = l.student_id
WHERE l.is_deleted = FALSE
  AND l.status IN ('active', 'returned', 'lost')
GROUP BY s.id, s.name, 3;

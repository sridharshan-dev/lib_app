-- =============================================================================
-- 0003_sync_engine.sql
-- Tend and Mend Foundation — Offline Sync & Double-Issue Conflict Engine (N1, Q3)
-- Contract Version: v1.1.0 (docs/api_contract.md section 6)
--
-- Public RPCs (called by the Edge Functions with the caller's Firebase JWT):
--   sync_push, sync_pull, resolve_loan_conflict
-- They are SECURITY DEFINER so a batch can touch several tables atomically, so
-- every one of them MUST check school access and role itself.
-- Helpers live in the `private` schema, which the API does not expose.
-- =============================================================================

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC;

-- -----------------------------------------------------------------------------
-- Schema adjustments
-- -----------------------------------------------------------------------------
-- At most one active loan per copy, enforced by the database.
DROP INDEX IF EXISTS idx_loans_active_copy;
CREATE UNIQUE INDEX uq_loans_one_active_per_copy
  ON loans (copy_id) WHERE status = 'active' AND is_deleted = FALSE;
CREATE INDEX idx_loans_conflict_with
  ON loans (conflict_with_loan_id) WHERE status = 'conflict_flagged';

-- A soft-deleted student must not block reuse of the roll number.
ALTER TABLE students DROP CONSTRAINT students_school_id_class_id_roll_number_key;
CREATE UNIQUE INDEX uq_students_roll_number
  ON students (school_id, class_id, roll_number) WHERE is_deleted = FALSE;

-- -----------------------------------------------------------------------------
-- Gap-free delta pulls
-- sync_version is assigned before commit, so a pull could see version 12, move
-- its cursor past 11, and never receive 11 if that transaction commits later.
-- Writers hold this lock shared until commit; a pull takes it exclusively for
-- the length of its own short transaction, so it only reads settled versions.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION set_row_metadata()
RETURNS TRIGGER AS $$
BEGIN
  PERFORM pg_advisory_xact_lock_shared(74770001);
  IF TG_OP = 'INSERT' THEN
    NEW.created_at := COALESCE(NEW.created_at, now());
  END IF;
  NEW.updated_at := now();
  NEW.sync_version := nextval('public.global_sync_version_seq');
  IF NEW.is_deleted = TRUE AND NEW.deleted_at IS NULL THEN
    NEW.deleted_at := now();
  ELSIF NEW.is_deleted = FALSE THEN
    NEW.deleted_at := NULL;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- -----------------------------------------------------------------------------
-- Small helpers
-- -----------------------------------------------------------------------------
-- Rejects one mutation; sync_push turns it into a `rejected` result.
CREATE FUNCTION private.reject(p_code TEXT, p_message TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION USING ERRCODE = 'TM001', MESSAGE = p_message, DETAIL = p_code;
END;
$$;

-- Fails the whole request. PostgREST maps SQLSTATE PTnnn to HTTP status nnn.
CREATE FUNCTION private.fail(p_http INTEGER, p_code TEXT, p_message TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION USING ERRCODE = 'PT' || p_http, MESSAGE = p_code, DETAIL = p_message;
END;
$$;

-- ISO-8601 with a zone only: Postgres would also accept words like 'yesterday'.
CREATE FUNCTION private.try_timestamptz(p_value TEXT)
RETURNS TIMESTAMPTZ LANGUAGE plpgsql STABLE AS $$
BEGIN
  IF p_value !~ '^\d{4}-\d{2}-\d{2}T[0-9:.]+(Z|[+-]\d{2}:?\d{2})$' THEN
    RETURN NULL;
  END IF;
  RETURN p_value::timestamptz;
EXCEPTION WHEN data_exception THEN
  RETURN NULL;
END;
$$;

CREATE FUNCTION private.require_school_access(p_school_id UUID)
RETURNS VOID LANGUAGE plpgsql STABLE AS $$
BEGIN
  IF public.current_app_user_id() IS NULL THEN
    PERFORM private.fail(401, 'UNAUTHENTICATED', 'Sign in again.');
  END IF;
  IF p_school_id IS NULL
     OR NOT public.has_school_access(p_school_id)
     OR NOT EXISTS (SELECT 1 FROM public.schools WHERE id = p_school_id AND is_deleted = FALSE)
  THEN
    PERFORM private.fail(403, 'FORBIDDEN_SCHOOL', 'You are not assigned to this school.');
  END IF;
END;
$$;

-- Inserts or updates one row from a payload. Only keys in p_allowed are used,
-- and keys missing from the payload keep their stored value (or default).
CREATE FUNCTION private.merge_row(
  p_table TEXT, p_key TEXT, p_id UUID, p_school_id UUID,
  p_payload JSONB, p_allowed TEXT[], p_insert BOOLEAN DEFAULT TRUE
) RETURNS BIGINT LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_cols    TEXT;
  v_data    JSONB;
  v_version BIGINT;
BEGIN
  IF p_id IS NULL THEN
    PERFORM private.reject('VALIDATION_ERROR', format('%s is missing its id.', p_table));
  END IF;

  SELECT jsonb_object_agg(key, value), string_agg(quote_ident(key), ', ')
    INTO v_data, v_cols
    FROM jsonb_each(p_payload) WHERE key = ANY (p_allowed);
  IF v_data IS NULL THEN
    PERFORM private.reject('VALIDATION_ERROR', format('%s has no fields to save.', p_table));
  END IF;

  EXECUTE format(
    'UPDATE %1$I t SET (%2$s) = (SELECT %2$s FROM jsonb_populate_record(t, $1))
      WHERE t.%3$I = $2 AND t.school_id = $3 RETURNING sync_version',
    p_table, v_cols, p_key
  ) INTO v_version USING v_data, p_id, p_school_id;
  IF v_version IS NOT NULL THEN
    RETURN v_version;
  END IF;

  IF NOT p_insert THEN
    PERFORM private.reject('VALIDATION_ERROR', format('%s not found.', p_table));
  END IF;

  IF p_key <> 'school_id' THEN
    v_data := v_data || jsonb_build_object(p_key, p_id);
    v_cols := v_cols || ', ' || quote_ident(p_key);
  END IF;
  v_data := v_data || jsonb_build_object('school_id', p_school_id);
  EXECUTE format(
    'INSERT INTO %1$I (%2$s, school_id)
      SELECT %2$s, school_id FROM jsonb_populate_record(NULL::%1$I, $1)
      RETURNING sync_version',
    p_table, v_cols
  ) INTO v_version USING v_data;
  RETURN v_version;
END;
$$;

-- Adds a Wish List item for a lost or damaged copy unless one is still open (F9, F10).
CREATE FUNCTION private.add_wish_for_copy(p_copy_id UUID, p_reason TEXT)
RETURNS VOID LANGUAGE sql SET search_path = public, pg_temp AS $$
  INSERT INTO wish_list_items
    (school_id, source_book_id, source_copy_id, title, author, language, reading_level, priority, reason)
  SELECT c.school_id, b.id, c.id, b.title, b.author, b.language, b.reading_level, 'high',
         format('%s (%s)', p_reason, c.copy_code)
  FROM book_copies c JOIN books b ON b.id = c.book_id
  WHERE c.id = p_copy_id
    AND NOT EXISTS (
      SELECT 1 FROM wish_list_items w
      WHERE w.source_copy_id = c.id AND w.is_deleted = FALSE AND w.status IN ('open', 'pledged')
    );
$$;

-- -----------------------------------------------------------------------------
-- Conflict bookkeeping (Q3)
-- -----------------------------------------------------------------------------
CREATE FUNCTION private.notify_conflict(p_loan_id UUID)
RETURNS VOID LANGUAGE sql SET search_path = public, pg_temp AS $$
  INSERT INTO admin_notifications (school_id, type, title, body, ref_entity, ref_id)
  SELECT l.school_id, 'loan_conflict',
         'இரட்டை வழங்கல் / Double issue',
         format('%s: %s', c.copy_code, b.title), 'loan', l.id
  FROM loans l
  JOIN book_copies c ON c.id = l.copy_id
  JOIN books b ON b.id = c.book_id
  WHERE l.id = p_loan_id
    AND NOT EXISTS (
      SELECT 1 FROM admin_notifications n
      WHERE n.ref_id = l.id AND n.type = 'loan_conflict' AND n.resolved_at IS NULL
    );
$$;

CREATE FUNCTION private.close_notifications(p_loan_id UUID, p_type notification_type)
RETURNS VOID LANGUAGE sql SET search_path = public, pg_temp AS $$
  UPDATE admin_notifications SET is_read = TRUE, resolved_at = now()
  WHERE ref_id = p_loan_id AND type = p_type AND resolved_at IS NULL;
$$;

-- When a loan ends, a loan flagged against it that began at or after that
-- moment was never a real double issue: the return just synced later than the
-- next issue. The earliest such loan becomes active again.
CREATE FUNCTION private.reinstate_after(p_loan_id UUID, p_ended_at TIMESTAMPTZ)
RETURNS BOOLEAN LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_next loans;
BEGIN
  SELECT * INTO v_next FROM loans
  WHERE conflict_with_loan_id = p_loan_id AND status = 'conflict_flagged'
    AND is_deleted = FALSE AND issued_at_client >= p_ended_at
  ORDER BY issued_at_client, id LIMIT 1;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  UPDATE loans SET status = 'active', conflict_with_loan_id = NULL WHERE id = v_next.id;
  UPDATE loans SET conflict_with_loan_id = v_next.id
  WHERE conflict_with_loan_id = p_loan_id AND status = 'conflict_flagged';
  UPDATE book_copies SET status = 'borrowed' WHERE id = v_next.copy_id;
  PERFORM private.close_notifications(v_next.id, 'loan_conflict');
  RETURN TRUE;
END;
$$;

-- -----------------------------------------------------------------------------
-- Entity handlers. Each returns the result fields for one mutation.
-- -----------------------------------------------------------------------------
CREATE FUNCTION private.push_loan(
  p_school_id UUID, p_device_id TEXT, p_op TEXT, p_at TIMESTAMPTZ, p JSONB
) RETURNS JSONB LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_id       UUID := (p ->> 'id')::uuid;
  v_status   loan_status := COALESCE(p ->> 'status', 'active')::loan_status;
  v_loan     loans;
  v_active   loans;
  v_copy     book_copies;
  v_student  students;
  v_limit    INTEGER;
  v_held     INTEGER;
  v_wins     BOOLEAN;
  v_version  BIGINT;
BEGIN
  IF v_id IS NULL THEN
    PERFORM private.reject('VALIDATION_ERROR', 'Loan is missing its id.');
  END IF;
  SELECT * INTO v_loan FROM loans WHERE id = v_id;
  IF FOUND AND v_loan.school_id <> p_school_id THEN
    PERFORM private.reject('VALIDATION_ERROR', 'Loan not found.');
  END IF;

  IF p_op = 'soft_delete' THEN
    IF NOT is_school_admin(p_school_id) THEN
      PERFORM private.reject('FORBIDDEN_ROLE', 'Only an admin can delete a loan.');
    ELSIF v_loan.id IS NULL THEN
      PERFORM private.reject('VALIDATION_ERROR', 'Loan not found.');
    END IF;
    UPDATE loans SET is_deleted = TRUE WHERE id = v_id;
    IF v_loan.status = 'active' AND NOT v_loan.is_deleted
       AND NOT private.reinstate_after(v_id, v_loan.issued_at_client) THEN
      UPDATE book_copies SET status = 'on_shelf' WHERE id = v_loan.copy_id AND status = 'borrowed';
    END IF;
    PERFORM private.close_notifications(v_id, 'loan_conflict');

  ELSIF v_status = 'lost' THEN
    -- Admin confirms the 30-day prompt (F9).
    IF NOT is_school_admin(p_school_id) THEN
      PERFORM private.reject('FORBIDDEN_ROLE', 'Only an admin can confirm a lost book.');
    ELSIF v_loan.id IS NULL THEN
      PERFORM private.reject('VALIDATION_ERROR', 'Loan not found.');
    ELSIF v_loan.status NOT IN ('active', 'lost') THEN
      PERFORM private.reject('VALIDATION_ERROR', format('Loan is already %s.', v_loan.status));
    END IF;
    IF v_loan.status = 'active' THEN
      UPDATE loans SET status = 'lost' WHERE id = v_id;
      UPDATE book_copies SET status = 'lost' WHERE id = v_loan.copy_id;
      PERFORM private.add_wish_for_copy(v_loan.copy_id, 'Confirmed lost');
      PERFORM private.close_notifications(v_id, 'overdue_lost_prompt');
    END IF;

  ELSIF v_status <> 'active' THEN
    PERFORM private.reject('VALIDATION_ERROR', format('A loan cannot be pushed as %s.', v_status));

  ELSIF v_loan.id IS NOT NULL THEN
    -- Already issued. Never reopen a loan that has moved on since.
    IF v_loan.copy_id IS DISTINCT FROM (p ->> 'copy_id')::uuid
       OR v_loan.student_id IS DISTINCT FROM (p ->> 'student_id')::uuid THEN
      PERFORM private.reject('VALIDATION_ERROR', 'A loan cannot change its copy or student.');
    END IF;

  ELSE
    SELECT * INTO v_copy FROM book_copies
    WHERE id = (p ->> 'copy_id')::uuid AND school_id = p_school_id AND is_deleted = FALSE;
    IF NOT FOUND THEN
      PERFORM private.reject('COPY_NOT_FOUND', 'This copy is not in the catalogue.');
    END IF;
    IF v_copy.status IN ('lost', 'damaged', 'retired') THEN
      PERFORM private.reject('COPY_UNAVAILABLE', format('This copy is %s.', v_copy.status));
    END IF;

    SELECT * INTO v_student FROM students
    WHERE id = (p ->> 'student_id')::uuid AND school_id = p_school_id AND is_deleted = FALSE;
    IF NOT FOUND THEN
      PERFORM private.reject('VALIDATION_ERROR', 'Student not found.');
    ELSIF NOT v_student.is_active THEN
      PERFORM private.reject('STUDENT_INACTIVE', 'This student is inactive.');
    END IF;

    SELECT * INTO v_active FROM loans
    WHERE copy_id = v_copy.id AND status = 'active' AND is_deleted = FALSE;
    -- Earliest client_timestamp wins; on an exact tie the stored loan stays.
    v_wins := v_active.id IS NULL OR p_at < v_active.issued_at_client;

    IF v_wins THEN
      SELECT COALESCE((SELECT borrowing_limit FROM school_settings WHERE school_id = p_school_id), 2)
        INTO v_limit;
      SELECT count(*) INTO v_held FROM loans
      WHERE student_id = v_student.id AND status = 'active' AND is_deleted = FALSE
        AND id IS DISTINCT FROM v_active.id;
      IF v_held >= v_limit THEN
        PERFORM private.reject('BORROW_LIMIT_EXCEEDED', format('Student already holds %s books.', v_held));
      END IF;
      IF v_active.id IS NOT NULL THEN
        -- Step the later loan down first: only one loan per copy may be active.
        UPDATE loans SET status = 'conflict_flagged' WHERE id = v_active.id;
      END IF;
    END IF;

    INSERT INTO loans (
      id, school_id, copy_id, student_id, issued_by_user_id, issued_at_client, due_date,
      status, condition_on_issue, conflict_with_loan_id, notes, device_id
    ) VALUES (
      v_id, p_school_id, v_copy.id, v_student.id,
      COALESCE((p ->> 'issued_by_user_id')::uuid, current_app_user_id()),
      p_at, (p ->> 'due_date')::date,
      CASE WHEN v_wins THEN 'active' ELSE 'conflict_flagged' END::loan_status,
      COALESCE(p ->> 'condition_on_issue', v_copy.condition::text)::book_condition,
      CASE WHEN v_wins THEN NULL ELSE v_active.id END,
      p ->> 'notes', p_device_id
    ) RETURNING sync_version INTO v_version;

    IF NOT v_wins THEN
      PERFORM private.notify_conflict(v_id);
      RETURN jsonb_build_object(
        'status', 'conflict_flagged', 'server_version', v_version,
        'conflict_with_loan_id', v_active.id, 'error_code', 'DOUBLE_ISSUE_CONFLICT',
        'conflict', jsonb_build_object('winning_loan_id', v_active.id, 'losing_loan_id', v_id)
      );
    END IF;

    UPDATE book_copies SET status = 'borrowed' WHERE id = v_copy.id AND status <> 'borrowed';
    IF v_active.id IS NOT NULL THEN
      UPDATE loans SET conflict_with_loan_id = v_id
      WHERE id = v_active.id OR (conflict_with_loan_id = v_active.id AND status = 'conflict_flagged');
      PERFORM private.notify_conflict(v_active.id);
      RETURN jsonb_build_object(
        'status', 'applied', 'server_version', v_version,
        'conflict', jsonb_build_object('winning_loan_id', v_id, 'losing_loan_id', v_active.id)
      );
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'status', 'applied',
    'server_version', (SELECT sync_version FROM loans WHERE id = v_id)
  );
END;
$$;

CREATE FUNCTION private.push_loan_return(p_school_id UUID, p_at TIMESTAMPTZ, p JSONB)
RETURNS JSONB LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_loan      loans;
  v_condition book_condition := COALESCE(p ->> 'condition_on_return', 'good')::book_condition;
BEGIN
  SELECT * INTO v_loan FROM loans
  WHERE id = (p ->> 'loan_id')::uuid AND school_id = p_school_id AND is_deleted = FALSE;
  IF NOT FOUND THEN
    PERFORM private.reject('VALIDATION_ERROR', 'Loan not found.');
  END IF;

  -- A second phone returning the same loan changes nothing.
  IF v_loan.status IN ('active', 'lost', 'conflict_flagged') THEN
    UPDATE loans SET
      status = 'returned', returned_at_client = p_at, condition_on_return = v_condition,
      returned_to_user_id = COALESCE((p ->> 'returned_to_user_id')::uuid, current_app_user_id()),
      notes = COALESCE(p ->> 'notes', notes)
    WHERE id = v_loan.id;
    PERFORM private.close_notifications(v_loan.id, 'loan_conflict');
    PERFORM private.close_notifications(v_loan.id, 'overdue_lost_prompt');

    -- The copy belongs to the winning loan, so a flagged loan leaves it alone.
    IF v_loan.status <> 'conflict_flagged' THEN
      UPDATE book_copies SET
        condition = v_condition,
        status = CASE WHEN v_condition = 'damaged' THEN 'damaged' ELSE 'on_shelf' END::copy_status
      WHERE id = v_loan.copy_id;
      IF v_condition = 'damaged' THEN
        PERFORM private.add_wish_for_copy(v_loan.copy_id, 'Returned damaged');
      END IF;
      PERFORM private.reinstate_after(v_loan.id, p_at);
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'status', 'applied',
    'server_version', (SELECT sync_version FROM loans WHERE id = v_loan.id)
  );
END;
$$;

CREATE FUNCTION private.push_wish_list_item(p_school_id UUID, p JSONB)
RETURNS BIGINT LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_id      UUID := (p ->> 'id')::uuid;
  v_auto    wish_list_items;
  v_payload JSONB := p;
BEGIN
  -- The phone and the server both create an item for a lost or damaged copy.
  -- Keep the phone's id, so its local row and the server's stay the same item.
  IF NOT EXISTS (SELECT 1 FROM wish_list_items WHERE id = v_id) THEN
    SELECT * INTO v_auto FROM wish_list_items
    WHERE school_id = p_school_id AND source_copy_id = (p ->> 'source_copy_id')::uuid
      AND is_deleted = FALSE AND status = 'open'
    ORDER BY created_at DESC LIMIT 1;
  END IF;

  IF NOT is_school_admin(p_school_id) THEN
    -- A teacher may only confirm the item their own damaged return created.
    IF v_auto.id IS NULL THEN
      PERFORM private.reject('FORBIDDEN_ROLE', 'Only an admin can edit the Wish List.');
    END IF;
    v_payload := to_jsonb(v_auto);
  END IF;
  IF v_auto.id IS NOT NULL THEN
    UPDATE wish_list_items SET is_deleted = TRUE WHERE id = v_auto.id;
  END IF;

  IF (v_payload ->> 'source_copy_id') IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM book_copies WHERE id = (v_payload ->> 'source_copy_id')::uuid AND school_id = p_school_id)
     OR (v_payload ->> 'source_book_id') IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM books WHERE id = (v_payload ->> 'source_book_id')::uuid AND school_id = p_school_id)
  THEN
    PERFORM private.reject('VALIDATION_ERROR', 'Book not found in this school.');
  END IF;

  RETURN private.merge_row('wish_list_items', 'id', v_id, p_school_id, v_payload, ARRAY[
    'source_book_id', 'source_copy_id', 'title', 'author', 'language', 'reading_level',
    'priority', 'status', 'qty_needed', 'reason', 'is_deleted']);
END;
$$;

CREATE FUNCTION private.push_loan_review(p_school_id UUID, p_op TEXT, p JSONB)
RETURNS BIGINT LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_version BIGINT;
BEGIN
  IF p_op = 'soft_delete' THEN
    RETURN private.merge_row('loan_reviews', 'id', (p ->> 'id')::uuid, p_school_id,
      '{"is_deleted": true}', ARRAY['is_deleted'], FALSE);
  END IF;
  -- Student and book come from the loan, not from the phone. One review per loan.
  INSERT INTO loan_reviews (id, school_id, loan_id, student_id, book_id, rating, teacher_comment)
  SELECT (p ->> 'id')::uuid, p_school_id, l.id, l.student_id, c.book_id,
         (p ->> 'rating')::emoji_rating, p ->> 'teacher_comment'
  FROM loans l JOIN book_copies c ON c.id = l.copy_id
  WHERE l.id = (p ->> 'loan_id')::uuid AND l.school_id = p_school_id
  ON CONFLICT (loan_id) DO UPDATE
    SET rating = EXCLUDED.rating, teacher_comment = EXCLUDED.teacher_comment, is_deleted = FALSE
  RETURNING sync_version INTO v_version;
  IF v_version IS NULL THEN
    PERFORM private.reject('VALIDATION_ERROR', 'Loan not found.');
  END IF;
  RETURN v_version;
END;
$$;

-- Catalogue, students, classes and settings: admin only.
CREATE FUNCTION private.push_admin_row(p_school_id UUID, p_entity TEXT, p_op TEXT, p JSONB)
RETURNS BIGINT LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_id      UUID := (p ->> 'id')::uuid;
  v_table   TEXT;
  v_allowed TEXT[];
  v_found   UUID;
  v_status  TEXT := p ->> 'status';
BEGIN
  IF NOT is_school_admin(p_school_id) THEN
    PERFORM private.reject('FORBIDDEN_ROLE', 'Only an admin can change this.');
  END IF;

  CASE p_entity
    WHEN 'class' THEN
      v_table := 'classes'; v_allowed := ARRAY['name', 'section', 'is_deleted'];
    WHEN 'book' THEN
      v_table := 'books';
      v_allowed := ARRAY['title', 'author', 'language', 'reading_level', 'category', 'isbn',
                         'cover_photo_url', 'is_deleted'];
    WHEN 'book_copy' THEN
      v_table := 'book_copies';
      v_allowed := ARRAY['book_id', 'copy_code', 'shelf', 'condition', 'status', 'donated_by', 'is_deleted'];
    WHEN 'student' THEN
      v_table := 'students';
      v_allowed := ARRAY['class_id', 'first_name', 'roll_number', 'gender', 'parent_phone',
                         'is_active', 'is_deleted'];
    WHEN 'school_holiday' THEN
      v_table := 'school_holidays'; v_allowed := ARRAY['holiday_date', 'label', 'is_deleted'];
    WHEN 'reminder_template' THEN
      v_table := 'reminder_templates';
      v_allowed := ARRAY['reminder_type', 'channel', 'language', 'body_template', 'is_active', 'is_deleted'];
    WHEN 'wish_list_item' THEN  -- soft_delete only; upserts have their own handler
      v_table := 'wish_list_items'; v_allowed := ARRAY['is_deleted'];
    WHEN 'school_settings' THEN
      IF p_op = 'soft_delete' THEN
        PERFORM private.reject('VALIDATION_ERROR', 'School settings cannot be deleted.');
      END IF;
      RETURN private.merge_row('school_settings', 'school_id', p_school_id, p_school_id, p,
        ARRAY['loan_period_days', 'borrowing_limit', 'reminder_day_1', 'reminder_day_2',
              'lost_prompt_days', 'skip_saturdays', 'default_language']);
  END CASE;

  IF p_op = 'soft_delete' THEN
    RETURN private.merge_row(v_table, 'id', v_id, p_school_id,
      '{"is_deleted": true}', ARRAY['is_deleted'], FALSE);
  END IF;

  IF p_entity = 'student' AND p ? 'class_id' AND NOT EXISTS (
       SELECT 1 FROM classes WHERE id = (p ->> 'class_id')::uuid AND school_id = p_school_id) THEN
    PERFORM private.reject('VALIDATION_ERROR', 'Class not found in this school.');

  ELSIF p_entity = 'book_copy' THEN
    IF p ? 'book_id' AND NOT EXISTS (
         SELECT 1 FROM books WHERE id = (p ->> 'book_id')::uuid AND school_id = p_school_id) THEN
      PERFORM private.reject('VALIDATION_ERROR', 'Book not found in this school.');
    END IF;
    IF p ? 'copy_code' AND (p ->> 'copy_code') !~
         (SELECT '^TM-' || code || '-[0-9]{6}$' FROM schools WHERE id = p_school_id) THEN
      PERFORM private.reject('VALIDATION_ERROR', 'Copy ID does not match this school.');
    END IF;
    -- Loans decide whether a copy is borrowed; an older phone must not undo that.
    IF v_status IN ('on_shelf', 'borrowed') THEN
      p := p || jsonb_build_object('status', CASE WHEN EXISTS (
        SELECT 1 FROM loans WHERE copy_id = v_id AND status = 'active' AND is_deleted = FALSE
      ) THEN 'borrowed' ELSE 'on_shelf' END);
    END IF;

  ELSIF p_entity IN ('school_holiday', 'reminder_template')
        AND NOT EXISTS (SELECT 1 FROM school_holidays WHERE id = v_id AND p_entity = 'school_holiday'
                        UNION ALL
                        SELECT 1 FROM reminder_templates WHERE id = v_id AND p_entity = 'reminder_template') THEN
    -- Two phones can add the same date or template under different ids.
    IF p_entity = 'school_holiday' THEN
      SELECT id INTO v_found FROM school_holidays
      WHERE school_id = p_school_id AND holiday_date = (p ->> 'holiday_date')::date;
    ELSE
      SELECT id INTO v_found FROM reminder_templates
      WHERE school_id = p_school_id AND reminder_type = (p ->> 'reminder_type')::reminder_type
        AND channel = COALESCE(p ->> 'channel', 'sms')::reminder_channel
        AND language = (p ->> 'language')::language_code;
    END IF;
    v_id := COALESCE(v_found, v_id);
  END IF;

  RETURN private.merge_row(v_table, 'id', v_id, p_school_id, p, v_allowed);
END;
$$;

CREATE FUNCTION private.push_one(p_school_id UUID, p_device_id TEXT, p_mutation JSONB)
RETURNS JSONB LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_entity  TEXT := p_mutation ->> 'entity';
  v_op      TEXT := p_mutation ->> 'op';
  v_at      TIMESTAMPTZ := private.try_timestamptz(p_mutation ->> 'client_timestamp');
  v_payload JSONB := p_mutation -> 'payload';
  v_version BIGINT;
BEGIN
  IF v_at IS NULL THEN
    PERFORM private.reject('VALIDATION_ERROR', 'client_timestamp is missing or invalid.');
  ELSIF v_op IS NULL OR v_op NOT IN ('upsert', 'soft_delete') THEN
    PERFORM private.reject('VALIDATION_ERROR', 'op must be upsert or soft_delete.');
  ELSIF v_payload IS NULL OR jsonb_typeof(v_payload) <> 'object' THEN
    PERFORM private.reject('VALIDATION_ERROR', 'payload is missing.');
  ELSIF v_payload ? 'school_id' AND (v_payload ->> 'school_id')::uuid IS DISTINCT FROM p_school_id THEN
    PERFORM private.reject('FORBIDDEN_SCHOOL', 'Record belongs to another school.');
  END IF;

  CASE
    WHEN v_entity = 'loan' THEN
      RETURN private.push_loan(p_school_id, p_device_id, v_op, v_at, v_payload);
    WHEN v_entity = 'loan_return' AND v_op = 'upsert' THEN
      RETURN private.push_loan_return(p_school_id, v_at, v_payload);
    WHEN v_entity = 'loan_review' THEN
      v_version := private.push_loan_review(p_school_id, v_op, v_payload);
    WHEN v_entity = 'wish_list_item' AND v_op = 'upsert' THEN
      v_version := private.push_wish_list_item(p_school_id, v_payload);
    WHEN v_entity = 'notification_read' AND v_op = 'upsert' THEN
      IF NOT is_school_admin(p_school_id) THEN
        PERFORM private.reject('FORBIDDEN_ROLE', 'Only an admin can do this.');
      END IF;
      -- Dismissing a 30-day prompt keeps the loan active and settles the prompt (F9).
      UPDATE admin_notifications SET
        is_read = TRUE,
        resolved_at = CASE WHEN type = 'overdue_lost_prompt'
                           THEN COALESCE(resolved_at, now()) ELSE resolved_at END
      WHERE id = (v_payload ->> 'id')::uuid AND school_id = p_school_id
      RETURNING sync_version INTO v_version;
      IF v_version IS NULL THEN
        PERFORM private.reject('VALIDATION_ERROR', 'Notification not found.');
      END IF;
    WHEN v_entity IN ('class', 'book', 'book_copy', 'student', 'school_holiday',
                      'school_settings', 'reminder_template', 'wish_list_item') THEN
      v_version := private.push_admin_row(p_school_id, v_entity, v_op, v_payload);
    ELSE
      PERFORM private.reject('VALIDATION_ERROR', format('Cannot sync %s %s.', v_entity, v_op));
  END CASE;

  RETURN jsonb_build_object('status', 'applied', 'server_version', v_version);
END;
$$;

-- -----------------------------------------------------------------------------
-- RPC: sync_push (contract 6.1)
-- -----------------------------------------------------------------------------
CREATE FUNCTION public.sync_push(p_school_id UUID, p_device_id TEXT, p_mutations JSONB)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_mutation  JSONB;
  v_key       UUID;
  v_seen      sync_idempotency_log;
  v_result    JSONB;
  v_results   JSONB := '[]';
  v_conflicts JSONB := '[]';
  v_code      TEXT;
  v_message   TEXT;
BEGIN
  PERFORM private.require_school_access(p_school_id);
  IF p_mutations IS NULL OR jsonb_typeof(p_mutations) <> 'array' THEN
    PERFORM private.fail(400, 'VALIDATION_ERROR', 'mutations must be a list.');
  ELSIF jsonb_array_length(p_mutations) > 100 THEN
    PERFORM private.fail(400, 'VALIDATION_ERROR', 'Send at most 100 mutations at a time.');
  END IF;

  -- One push at a time per school, so two phones cannot both win the same copy.
  PERFORM pg_advisory_xact_lock(74770002, hashtext(p_school_id::text));

  -- Records saved together share a timestamp, so parents go before children.
  FOR v_mutation IN
    SELECT m FROM jsonb_array_elements(p_mutations) WITH ORDINALITY AS t(m, n)
    ORDER BY private.try_timestamptz(m ->> 'client_timestamp') NULLS LAST,
             array_position(ARRAY['class', 'book', 'book_copy', 'student', 'loan', 'loan_return'],
                            m ->> 'entity') NULLS LAST,
             n
  LOOP
    BEGIN
      v_key := (v_mutation ->> 'idempotency_key')::uuid;
      IF v_key IS NULL THEN
        PERFORM private.reject('VALIDATION_ERROR', 'idempotency_key is missing.');
      END IF;

      SELECT * INTO v_seen FROM sync_idempotency_log WHERE idempotency_key = v_key;
      IF FOUND THEN
        IF v_seen.school_id <> p_school_id THEN
          PERFORM private.reject('VALIDATION_ERROR', 'idempotency_key was already used.');
        END IF;
        -- A retry after a lost response still has to learn about its conflict.
        v_result := v_seen.response_json;
        IF v_seen.result_status = 'applied' THEN
          v_result := v_result || '{"status": "duplicate"}';
        END IF;
      ELSE
        v_result := private.push_one(p_school_id, p_device_id, v_mutation);
        INSERT INTO sync_idempotency_log
          (idempotency_key, school_id, user_id, device_id, entity, result_status, response_json)
        VALUES (v_key, p_school_id, current_app_user_id(), p_device_id,
                v_mutation ->> 'entity', v_result ->> 'status', v_result);
      END IF;
    EXCEPTION
      -- Rejections are not logged, so a corrected or later retry is judged afresh.
      WHEN SQLSTATE 'TM001' THEN
        GET STACKED DIAGNOSTICS v_code = PG_EXCEPTION_DETAIL, v_message = MESSAGE_TEXT;
        v_result := jsonb_build_object('status', 'rejected', 'error_code', v_code, 'message', v_message);
      WHEN data_exception OR integrity_constraint_violation THEN
        GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
        v_result := jsonb_build_object(
          'status', 'rejected', 'error_code', 'VALIDATION_ERROR', 'message', v_message);
    END;

    IF v_result ? 'conflict' THEN
      v_conflicts := v_conflicts || jsonb_build_array(v_result -> 'conflict');
    END IF;
    v_results := v_results || jsonb_build_array(
      jsonb_build_object('idempotency_key', v_mutation -> 'idempotency_key') || (v_result - 'conflict'));
  END LOOP;

  RETURN jsonb_build_object('server_time', now(), 'results', v_results, 'conflicts', v_conflicts);
END;
$$;

-- -----------------------------------------------------------------------------
-- RPC: sync_pull (contract 6.2)
-- -----------------------------------------------------------------------------
CREATE FUNCTION public.sync_pull(p_school_id UUID, p_since_version BIGINT DEFAULT 0, p_limit INTEGER DEFAULT 500)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_since  BIGINT := GREATEST(COALESCE(p_since_version, 0), 0);
  v_limit  INTEGER := LEAST(GREATEST(COALESCE(p_limit, 500), 1), 1000);
  v_me     UUID := current_app_user_id();
  v_admin  BOOLEAN;
  v_out    JSONB;
BEGIN
  PERFORM private.require_school_access(p_school_id);
  v_admin := is_school_admin(p_school_id);

  -- Wait for in-flight writes; see set_row_metadata() above.
  PERFORM pg_advisory_xact_lock(74770001);

  WITH changed AS MATERIALIZED (
    SELECT 'schools' AS tbl, t.sync_version AS v, to_jsonb(t) AS r
      FROM schools t WHERE t.id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'school_settings', t.sync_version, to_jsonb(t)
      FROM school_settings t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'school_holidays', t.sync_version, to_jsonb(t)
      FROM school_holidays t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'reminder_templates', t.sync_version, to_jsonb(t)
      FROM reminder_templates t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    -- Teachers see only themselves, as in RLS. A user counts as changed when
    -- they are assigned, or an earlier-created user would never be sent.
    SELECT 'users', GREATEST(t.sync_version, a.sync_version), to_jsonb(t) - 'firebase_uid'
      FROM users t JOIN user_school_assignments a ON a.user_id = t.id AND a.is_deleted = FALSE
      WHERE a.school_id = p_school_id AND (v_admin OR t.id = v_me)
        AND GREATEST(t.sync_version, a.sync_version) > v_since
    UNION ALL
    SELECT 'user_school_assignments', t.sync_version, to_jsonb(t)
      FROM user_school_assignments t
      WHERE t.school_id = p_school_id AND (v_admin OR t.user_id = v_me) AND t.sync_version > v_since
    UNION ALL
    SELECT 'classes', t.sync_version, to_jsonb(t)
      FROM classes t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'class_teachers', t.sync_version, to_jsonb(t)
      FROM class_teachers t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    -- Parent phones only for admins and that class's teacher (N7, N8).
    SELECT 'students', t.sync_version,
           CASE WHEN v_admin OR is_teacher_of_class(t.class_id)
                THEN to_jsonb(t) ELSE to_jsonb(t) - 'parent_phone' END
      FROM students t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'books', t.sync_version, to_jsonb(t)
      FROM books t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'book_copies', t.sync_version, to_jsonb(t)
      FROM book_copies t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'loans', t.sync_version, to_jsonb(t)
      FROM loans t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'loan_reviews', t.sync_version, to_jsonb(t)
      FROM loan_reviews t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'reminders', t.sync_version, to_jsonb(t)
      FROM reminders t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'wish_list_items', t.sync_version, to_jsonb(t)
      FROM wish_list_items t WHERE t.school_id = p_school_id AND t.sync_version > v_since
    UNION ALL
    SELECT 'admin_notifications', t.sync_version, to_jsonb(t)
      FROM admin_notifications t WHERE t.school_id = p_school_id AND t.sync_version > v_since
  ),
  page AS (
    -- WITH TIES: rows sharing a version must never be split across two pages.
    SELECT * FROM changed ORDER BY v FETCH FIRST v_limit ROWS WITH TIES
  ),
  grouped AS (
    SELECT tbl, jsonb_agg(
             CASE WHEN tbl = 'admin_notifications' THEN r - 'updated_at'
                  ELSE r - 'updated_at' - 'created_at' END ORDER BY v) AS list
    FROM page GROUP BY tbl
  )
  SELECT jsonb_build_object(
    'server_time', now(),
    'next_version', COALESCE((SELECT max(v) FROM page), v_since),
    'has_more', EXISTS (SELECT 1 FROM changed WHERE v > (SELECT max(v) FROM page)),
    'changes', (
      SELECT jsonb_object_agg(k, '[]'::jsonb) FROM unnest(ARRAY[
        'schools', 'school_settings', 'school_holidays', 'reminder_templates', 'users',
        'user_school_assignments', 'classes', 'class_teachers', 'students', 'books',
        'book_copies', 'loans', 'loan_reviews', 'reminders', 'wish_list_items',
        'admin_notifications']) AS k
    ) || COALESCE((SELECT jsonb_object_agg(tbl, list) FROM grouped), '{}')
  ) INTO v_out;
  RETURN v_out;
END;
$$;

-- -----------------------------------------------------------------------------
-- RPC: resolve_loan_conflict (contract 6.3, admin only)
-- -----------------------------------------------------------------------------
CREATE FUNCTION public.resolve_loan_conflict(
  p_winning_loan_id UUID, p_losing_loan_id UUID, p_resolution_note TEXT DEFAULT NULL
) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_school UUID;
  v_win    loans;
  v_lose   loans;
BEGIN
  IF current_app_user_id() IS NULL THEN
    PERFORM private.fail(401, 'UNAUTHENTICATED', 'Sign in again.');
  END IF;
  SELECT school_id INTO v_school FROM loans WHERE id = p_winning_loan_id;
  -- The same answer for "missing" and "not yours", so ids cannot be probed.
  IF v_school IS NULL OR NOT is_school_admin(v_school) THEN
    PERFORM private.fail(403, 'FORBIDDEN_ROLE', 'Only an admin of this school can resolve this loan.');
  END IF;

  PERFORM pg_advisory_xact_lock(74770002, hashtext(v_school::text));
  SELECT * INTO v_win FROM loans WHERE id = p_winning_loan_id AND is_deleted = FALSE;
  SELECT * INTO v_lose FROM loans WHERE id = p_losing_loan_id AND is_deleted = FALSE;

  IF v_win.id IS NULL OR v_lose.id IS NULL OR v_win.id = v_lose.id
     OR v_win.copy_id <> v_lose.copy_id THEN
    PERFORM private.fail(400, 'VALIDATION_ERROR', 'These two loans are not for the same copy.');
  END IF;

  -- Repeating a finished resolution is a no-op, so the app can retry safely.
  IF v_lose.status <> 'conflict_resolved' OR v_win.status = 'conflict_flagged' THEN
    IF 'conflict_flagged' NOT IN (v_win.status, v_lose.status) THEN
      PERFORM private.fail(400, 'VALIDATION_ERROR', 'These loans are not in conflict.');
    ELSIF v_win.status = 'conflict_flagged' AND EXISTS (
        SELECT 1 FROM loans WHERE copy_id = v_win.copy_id AND status = 'active'
          AND is_deleted = FALSE AND id <> v_lose.id) THEN
      PERFORM private.fail(400, 'VALIDATION_ERROR', 'Another loan is active for this copy.');
    END IF;

    UPDATE loans SET status = 'conflict_resolved', resolution_note = p_resolution_note
    WHERE id = v_lose.id AND status IN ('active', 'conflict_flagged');
    -- A winner that was already returned or lost stays that way.
    UPDATE loans SET
      status = CASE WHEN status = 'conflict_flagged' THEN 'active' ELSE status END,
      conflict_with_loan_id = NULL, resolution_note = p_resolution_note
    WHERE id = v_win.id;
    IF v_win.status IN ('active', 'conflict_flagged') THEN
      UPDATE book_copies SET status = 'borrowed' WHERE id = v_win.copy_id AND status <> 'borrowed';
    END IF;
    UPDATE loans SET conflict_with_loan_id = v_win.id
    WHERE conflict_with_loan_id = v_lose.id AND status = 'conflict_flagged' AND id <> v_win.id;
    PERFORM private.close_notifications(v_win.id, 'loan_conflict');
    PERFORM private.close_notifications(v_lose.id, 'loan_conflict');
  END IF;

  RETURN jsonb_build_object('server_time', now(), 'loans', (
    SELECT jsonb_agg(jsonb_build_object('id', id, 'status', status, 'server_version', sync_version))
    FROM loans WHERE id IN (v_win.id, v_lose.id)));
END;
$$;

-- -----------------------------------------------------------------------------
-- Grants. Supabase grants EXECUTE to anon by default, so revoke it by name.
-- -----------------------------------------------------------------------------
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC;
REVOKE ALL ON FUNCTION sync_push(UUID, TEXT, JSONB) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION sync_pull(UUID, BIGINT, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION resolve_loan_conflict(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION sync_push(UUID, TEXT, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION sync_pull(UUID, BIGINT, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION resolve_loan_conflict(UUID, UUID, TEXT) TO authenticated;

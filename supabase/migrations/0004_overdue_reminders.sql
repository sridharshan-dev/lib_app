-- =============================================================================
-- 0004_overdue_reminders.sql
-- Tend and Mend Foundation — Daily 8:00 AM Overdue Job (F8, F9, F12)
-- Contract Version: v1.2.0 (docs/api_contract.md section 6.8)
--
-- pg_cron -> private.start_reminder_run()
--   1. private.queue_overdue_reminders(): queues SMS rows, raises Lost prompts
--   2. calls the send-reminders Edge Function, which sends the queued rows via
--      claim_reminders() and finish_reminder()
-- To test by hand, run in the SQL editor:  SELECT private.start_reminder_run();
-- =============================================================================

-- One row per send attempt. Claiming before sending means a crash halfway can
-- lose a message but can never text a parent twice.
CREATE TABLE private.reminder_claims (
  reminder_id UUID PRIMARY KEY REFERENCES public.reminders(id),
  claimed_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE FUNCTION private.is_school_day(p_school_id UUID, p_date DATE)
RETURNS BOOLEAN LANGUAGE sql STABLE SET search_path = public, pg_temp AS $$
  SELECT CASE extract(isodow FROM p_date)
           WHEN 7 THEN FALSE
           WHEN 6 THEN NOT COALESCE(
             (SELECT skip_saturdays FROM school_settings WHERE school_id = p_school_id), FALSE)
           ELSE TRUE
         END
     AND NOT EXISTS (
       SELECT 1 FROM school_holidays
       WHERE school_id = p_school_id AND holiday_date = p_date AND is_deleted = FALSE);
$$;

-- The school's active SMS template in its default language.
CREATE FUNCTION private.sms_template(p_school_id UUID, p_type reminder_type)
RETURNS SETOF reminder_templates LANGUAGE sql STABLE SET search_path = public, pg_temp AS $$
  SELECT t.* FROM reminder_templates t
  WHERE t.school_id = p_school_id AND t.reminder_type = p_type AND t.channel = 'sms'
    AND t.is_active AND NOT t.is_deleted
    AND t.language = COALESCE(
      (SELECT default_language FROM school_settings WHERE school_id = p_school_id), 'ta');
$$;

-- Fills in a template. A Tamil SMS over 70 characters costs a second credit, so
-- a long book title is shortened, never in the middle of a Tamil letter.
CREATE FUNCTION private.render_sms(
  p_template TEXT, p_language language_code, p_student TEXT, p_title TEXT, p_due DATE
) RETURNS TEXT LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_text TEXT := replace(replace(p_template, '{{student_name}}', p_student),
                         '{{due_date}}', to_char(p_due, 'DD-MM-YYYY'));
  v_room INTEGER := 70 - length(replace(v_text, '{{book_title}}', ''));
BEGIN
  IF p_language = 'ta' AND length(p_title) > v_room THEN
    v_room := GREATEST(v_room - 1, 5);
    WHILE v_room > 1 AND substr(p_title, v_room + 1, 1) ~ '[\u0BBE-\u0BCD\u0BD7]' LOOP
      v_room := v_room - 1;
    END LOOP;
    p_title := rtrim(left(p_title, v_room)) || '…';
  END IF;
  RETURN replace(v_text, '{{book_title}}', p_title);
END;
$$;

-- Queues today's reminders and raises the Lost prompts. Safe to run repeatedly.
-- "At least N days late", not "exactly": a reminder that falls on a Sunday or
-- holiday goes out on the next school day. Each type is sent once per loan.
CREATE FUNCTION private.queue_overdue_reminders(
  p_today DATE DEFAULT (now() AT TIME ZONE 'Asia/Kolkata')::date
) RETURNS INTEGER LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE
  v_queued INTEGER;
BEGIN
  PERFORM pg_advisory_xact_lock(74770003);

  -- Left over from an earlier day: never sent, or the sender died midway.
  UPDATE reminders SET status = 'failed', error_detail = 'Not confirmed as sent that day.'
  WHERE status = 'queued' AND sent_date < p_today;

  WITH overdue AS (
    SELECT l.id, l.school_id, l.student_id,
           CASE WHEN p_today - l.due_date >= COALESCE(s.reminder_day_2, 7)
                THEN 'overdue_day_7' ELSE 'overdue_day_1' END::reminder_type AS type
    FROM loans l
    JOIN schools sc ON sc.id = l.school_id AND sc.is_active AND NOT sc.is_deleted
    JOIN students st ON st.id = l.student_id AND NOT st.is_deleted
    LEFT JOIN school_settings s ON s.school_id = l.school_id
    WHERE l.status = 'active' AND l.is_deleted = FALSE
      AND p_today - l.due_date >= COALESCE(s.reminder_day_1, 1)
      AND p_today - l.due_date < COALESCE(s.lost_prompt_days, 30)
      AND private.is_school_day(l.school_id, p_today)
  ), added AS (
    INSERT INTO reminders (school_id, loan_id, student_id, reminder_type, sent_date, status, error_detail)
    SELECT o.school_id, o.id, o.student_id, o.type, p_today,
           CASE WHEN t.has THEN 'queued' ELSE 'failed' END::reminder_status,
           CASE WHEN t.has THEN NULL ELSE 'No active SMS template.' END
    FROM overdue o
    CROSS JOIN LATERAL (
      SELECT EXISTS (SELECT 1 FROM private.sms_template(o.school_id, o.type)) AS has) t
    WHERE NOT EXISTS (
      SELECT 1 FROM reminders r
      WHERE r.loan_id = o.id AND r.reminder_type = o.type AND r.is_deleted = FALSE
        AND (r.status IN ('queued', 'sent') OR (NOT t.has AND r.sent_date = p_today)))
    ON CONFLICT DO NOTHING
    RETURNING status
  )
  SELECT count(*) INTO v_queued FROM added WHERE status = 'queued';

  -- One prompt per loan: once an admin answers "keep overdue" it is not repeated.
  INSERT INTO admin_notifications (school_id, type, title, body, ref_entity, ref_id)
  SELECT l.school_id, 'overdue_lost_prompt',
         'புத்தகம் தொலைந்ததா? / Is this book lost?',
         format('%s: %s (%s)', c.copy_code, b.title, st.first_name), 'loan', l.id
  FROM loans l
  JOIN schools sc ON sc.id = l.school_id AND sc.is_active AND NOT sc.is_deleted
  JOIN students st ON st.id = l.student_id
  JOIN book_copies c ON c.id = l.copy_id
  JOIN books b ON b.id = c.book_id
  LEFT JOIN school_settings s ON s.school_id = l.school_id
  WHERE l.status = 'active' AND l.is_deleted = FALSE
    AND p_today - l.due_date >= COALESCE(s.lost_prompt_days, 30)
    AND private.is_school_day(l.school_id, p_today)
    AND NOT EXISTS (
      SELECT 1 FROM admin_notifications n
      WHERE n.ref_id = l.id AND n.type = 'overdue_lost_prompt');

  RETURN v_queued;
END;
$$;

-- -----------------------------------------------------------------------------
-- RPCs for the send-reminders Edge Function (service_role only: they return
-- parent phones)
-- -----------------------------------------------------------------------------
CREATE FUNCTION public.claim_reminders(p_limit INTEGER DEFAULT 50)
RETURNS JSONB LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp AS $$
  WITH ready AS (
    SELECT r.id, st.parent_phone, t.dlt_template_id,
           private.render_sms(t.body_template, t.language, st.first_name, b.title, l.due_date) AS message
    FROM reminders r
    JOIN loans l ON l.id = r.loan_id AND l.status = 'active' AND l.is_deleted = FALSE
    JOIN students st ON st.id = r.student_id
    JOIN book_copies c ON c.id = l.copy_id
    JOIN books b ON b.id = c.book_id
    CROSS JOIN LATERAL private.sms_template(r.school_id, r.reminder_type) t
    WHERE r.status = 'queued' AND r.is_deleted = FALSE
      AND NOT EXISTS (SELECT 1 FROM private.reminder_claims k WHERE k.reminder_id = r.id)
    ORDER BY r.created_at, r.id
    LIMIT p_limit
  ), claimed AS (
    INSERT INTO private.reminder_claims (reminder_id) SELECT id FROM ready
    ON CONFLICT DO NOTHING
    RETURNING reminder_id
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', ready.id, 'phone', parent_phone, 'message', message, 'dlt_template_id', dlt_template_id
  )), '[]') FROM ready JOIN claimed ON reminder_id = ready.id;
$$;

CREATE FUNCTION public.finish_reminder(
  p_id UUID, p_sent BOOLEAN, p_provider_msg_id TEXT DEFAULT NULL, p_error TEXT DEFAULT NULL
) RETURNS VOID LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp AS $$
  UPDATE reminders SET
    status = CASE WHEN p_sent THEN 'sent' ELSE 'failed' END::reminder_status,
    provider_msg_id = p_provider_msg_id, error_detail = left(p_error, 500)
  WHERE id = p_id AND status = 'queued';
$$;

-- -----------------------------------------------------------------------------
-- Daily entry point. pg_net posts only after this transaction commits, so the
-- Edge Function always sees the queued rows.
-- -----------------------------------------------------------------------------
CREATE FUNCTION private.start_reminder_run()
RETURNS INTEGER LANGUAGE plpgsql AS $$
DECLARE
  v_queued INTEGER := private.queue_overdue_reminders();
  v_url    TEXT;
  v_secret TEXT;
BEGIN
  IF v_queued = 0 THEN
    RETURN 0;
  END IF;
  IF to_regclass('vault.decrypted_secrets') IS NOT NULL THEN
    EXECUTE $q$ SELECT max(decrypted_secret) FILTER (WHERE name = 'project_url'),
                       max(decrypted_secret) FILTER (WHERE name = 'reminder_cron_secret')
                FROM vault.decrypted_secrets $q$ INTO v_url, v_secret;
  END IF;
  IF v_url IS NULL OR v_secret IS NULL THEN
    RAISE WARNING 'Reminders queued but not sent: add project_url and reminder_cron_secret to Vault.';
    RETURN v_queued;
  END IF;
  EXECUTE 'SELECT net.http_post(url := $1, headers := $2, body := $3, timeout_milliseconds := 120000)'
    USING v_url || '/functions/v1/send-reminders',
          jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', v_secret),
          '{}'::jsonb;
  RETURN v_queued;
END;
$$;

REVOKE ALL ON ALL TABLES IN SCHEMA private FROM PUBLIC, anon, authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC;
REVOKE ALL ON FUNCTION claim_reminders(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION finish_reminder(UUID, BOOLEAN, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION claim_reminders(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION finish_reminder(UUID, BOOLEAN, TEXT, TEXT) TO service_role;

-- -----------------------------------------------------------------------------
-- Schedule: 02:30 UTC = 08:00 Asia/Kolkata (no daylight saving).
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF (SELECT count(*) FROM pg_available_extensions WHERE name IN ('pg_cron', 'pg_net')) < 2 THEN
    RAISE WARNING 'pg_cron or pg_net is unavailable: the 8:00 AM reminder job is NOT scheduled.';
    RETURN;
  END IF;
  CREATE EXTENSION IF NOT EXISTS pg_cron;
  CREATE EXTENSION IF NOT EXISTS pg_net;
  PERFORM cron.schedule('overdue-reminders', '30 2 * * *', 'SELECT private.start_reminder_run()');
END;
$$;

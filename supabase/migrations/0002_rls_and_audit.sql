-- =============================================================================
-- 0002_rls_and_audit.sql
-- Tend and Mend Foundation — Server-Side RBAC, RLS & Audit Triggers (N7, N8)
-- Contract Version: v1.0.0 (2026-12-25)
-- IMPORTANT: Firebase JWT carries top-level "role": "authenticated" and custom
--            claims: app_user_id, app_role, school_ids[], assigned_class_ids[].
-- =============================================================================

-- -----------------------------------------------------------------------------
-- JWT Claim Helper Functions
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION current_app_user_id()
RETURNS UUID AS $$
  SELECT NULLIF(auth.jwt() ->> 'app_user_id', '')::uuid;
$$ LANGUAGE sql STABLE;

CREATE OR REPLACE FUNCTION current_app_role()
RETURNS app_role AS $$
  SELECT COALESCE(NULLIF(auth.jwt() ->> 'app_role', '')::app_role, 'teacher'::app_role);
$$ LANGUAGE sql STABLE;

CREATE OR REPLACE FUNCTION is_active_app_user()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM users u
    WHERE u.id = current_app_user_id()
      AND u.is_active = TRUE
      AND u.is_deleted = FALSE
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION is_super_admin()
RETURNS BOOLEAN AS $$
  SELECT is_active_app_user() AND current_app_role() = 'super_admin';
$$ LANGUAGE sql STABLE;

CREATE OR REPLACE FUNCTION has_school_access(p_school_id UUID)
RETURNS BOOLEAN AS $$
  SELECT is_super_admin() OR (
    is_active_app_user() AND EXISTS (
      SELECT 1 FROM user_school_assignments a
      WHERE a.user_id = current_app_user_id()
        AND a.school_id = p_school_id
        AND a.is_deleted = FALSE
    )
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION is_school_admin(p_school_id UUID)
RETURNS BOOLEAN AS $$
  SELECT is_super_admin() OR (
    is_active_app_user() AND EXISTS (
      SELECT 1 FROM user_school_assignments a
      WHERE a.user_id = current_app_user_id()
        AND a.school_id = p_school_id
        AND a.role IN ('school_admin', 'super_admin')
        AND a.is_deleted = FALSE
    )
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION is_teacher_of_class(p_class_id UUID)
RETURNS BOOLEAN AS $$
  SELECT is_active_app_user() AND EXISTS (
    SELECT 1 FROM class_teachers ct
    WHERE ct.class_id = p_class_id
      AND ct.user_id = current_app_user_id()
      AND ct.is_deleted = FALSE
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

-- -----------------------------------------------------------------------------
-- Safe Cross-Class Student Directory View (NO parent_phone — N7, N8)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW students_public_directory AS
SELECT
  st.id,
  st.school_id,
  st.class_id,
  st.first_name,
  st.roll_number,
  st.gender,
  st.is_active,
  st.is_deleted,
  st.deleted_at,
  st.sync_version
FROM students st
WHERE has_school_access(st.school_id);

-- -----------------------------------------------------------------------------
-- Enable RLS on ALL Core Tables
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'schools', 'school_settings', 'school_holidays', 'reminder_templates',
    'users', 'user_school_assignments', 'classes', 'class_teachers',
    'students', 'donations', 'books', 'book_copies', 'loans', 'loan_reviews',
    'reminders', 'wish_list_items', 'donor_pledges', 'admin_notifications',
    'sync_idempotency_log', 'audit_logs'
  ] LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY;', tbl);
  END LOOP;
END;
$$;

-- -----------------------------------------------------------------------------
-- Policies
-- -----------------------------------------------------------------------------
-- schools
CREATE POLICY schools_read ON schools FOR SELECT USING (has_school_access(id));
CREATE POLICY schools_write ON schools FOR ALL USING (is_super_admin()) WITH CHECK (is_super_admin());

-- school_settings, school_holidays, reminder_templates
CREATE POLICY settings_read ON school_settings FOR SELECT USING (has_school_access(school_id));
CREATE POLICY settings_write ON school_settings FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

CREATE POLICY holidays_read ON school_holidays FOR SELECT USING (has_school_access(school_id));
CREATE POLICY holidays_write ON school_holidays FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

CREATE POLICY templates_read ON reminder_templates FOR SELECT USING (has_school_access(school_id));
CREATE POLICY templates_write ON reminder_templates FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

-- users & assignments
CREATE POLICY users_read_self_or_admin ON users FOR SELECT USING (
  is_super_admin()
  OR id = current_app_user_id()
  OR EXISTS (
    SELECT 1 FROM user_school_assignments a
    WHERE a.user_id = users.id
      AND a.is_deleted = FALSE
      AND is_school_admin(a.school_id)
  )
);
CREATE POLICY users_write_super ON users FOR ALL USING (is_super_admin()) WITH CHECK (is_super_admin());

CREATE POLICY assignments_read ON user_school_assignments FOR SELECT USING (
  is_super_admin() OR user_id = current_app_user_id() OR is_school_admin(school_id)
);
CREATE POLICY assignments_write ON user_school_assignments FOR ALL USING (is_super_admin()) WITH CHECK (is_super_admin());

-- classes & class_teachers
CREATE POLICY classes_read ON classes FOR SELECT USING (has_school_access(school_id));
CREATE POLICY classes_write ON classes FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

CREATE POLICY class_teachers_read ON class_teachers FOR SELECT USING (has_school_access(school_id));
CREATE POLICY class_teachers_write ON class_teachers FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

-- students (STRICT: parent_phone readable only by admins + assigned class teacher!)
CREATE POLICY students_read_scoped ON students FOR SELECT USING (
  is_school_admin(school_id) OR is_teacher_of_class(class_id)
);
CREATE POLICY students_write_admin ON students FOR ALL USING (
  is_school_admin(school_id)
) WITH CHECK (is_school_admin(school_id));

-- donations (STRICT: ONLY super_admin — school_admin is blocked!)
CREATE POLICY donations_read ON donations FOR SELECT USING (is_super_admin());
CREATE POLICY donations_write ON donations FOR ALL USING (is_super_admin()) WITH CHECK (is_super_admin());

-- books & book_copies
CREATE POLICY books_read ON books FOR SELECT USING (has_school_access(school_id));
CREATE POLICY books_write_admin ON books FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

CREATE POLICY copies_read ON book_copies FOR SELECT USING (has_school_access(school_id));
CREATE POLICY copies_insert_admin ON book_copies FOR INSERT WITH CHECK (is_school_admin(school_id));
CREATE POLICY copies_update_school ON book_copies FOR UPDATE USING (has_school_access(school_id)) WITH CHECK (has_school_access(school_id));
CREATE POLICY copies_delete_admin ON book_copies FOR DELETE USING (FALSE); -- soft delete only

-- loans & loan_reviews
CREATE POLICY loans_read ON loans FOR SELECT USING (has_school_access(school_id));
CREATE POLICY loans_insert ON loans FOR INSERT WITH CHECK (has_school_access(school_id));
CREATE POLICY loans_update ON loans FOR UPDATE USING (has_school_access(school_id)) WITH CHECK (has_school_access(school_id));

CREATE POLICY reviews_read ON loan_reviews FOR SELECT USING (has_school_access(school_id));
CREATE POLICY reviews_insert ON loan_reviews FOR INSERT WITH CHECK (has_school_access(school_id));
CREATE POLICY reviews_update ON loan_reviews FOR UPDATE USING (has_school_access(school_id)) WITH CHECK (has_school_access(school_id));

-- reminders (server cron writes via service_role; school staff read)
CREATE POLICY reminders_read ON reminders FOR SELECT USING (has_school_access(school_id));

-- wish_list_items & donor_pledges
CREATE POLICY wishlist_read ON wish_list_items FOR SELECT USING (has_school_access(school_id));
CREATE POLICY wishlist_write_admin ON wish_list_items FOR ALL USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

CREATE POLICY pledges_read_admin ON donor_pledges FOR SELECT USING (is_school_admin(school_id));
CREATE POLICY pledges_update_admin ON donor_pledges FOR UPDATE USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

-- admin_notifications
CREATE POLICY notifications_read ON admin_notifications FOR SELECT USING (has_school_access(school_id));
CREATE POLICY notifications_update_admin ON admin_notifications FOR UPDATE USING (is_school_admin(school_id)) WITH CHECK (is_school_admin(school_id));

-- audit_logs (read-only for super_admin / school_admin of own school)
CREATE POLICY audit_read ON audit_logs FOR SELECT USING (
  is_super_admin() OR (school_id IS NOT NULL AND is_school_admin(school_id))
);

-- Public view grants (ZERO student PII)
GRANT SELECT ON public_wish_list TO anon, authenticated;
GRANT SELECT ON public_impact_summary TO anon, authenticated;
GRANT SELECT ON students_public_directory TO authenticated;

-- -----------------------------------------------------------------------------
-- Audit Log Trigger (N8 — records actor, timestamp, entity, before/after)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION record_audit_log()
RETURNS TRIGGER AS $$
DECLARE
  v_school_id UUID;
  v_entity_id UUID;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_school_id := (to_jsonb(OLD) ->> 'school_id')::uuid;
    v_entity_id := (to_jsonb(OLD) ->> 'id')::uuid;
    INSERT INTO audit_logs (school_id, actor_uid, entity_table, entity_id, action, before_data, after_data)
    VALUES (v_school_id, current_app_user_id(), TG_TABLE_NAME, v_entity_id, 'DELETE', to_jsonb(OLD), NULL);
    RETURN OLD;
  ELSIF TG_OP = 'UPDATE' THEN
    v_school_id := (to_jsonb(NEW) ->> 'school_id')::uuid;
    v_entity_id := (to_jsonb(NEW) ->> 'id')::uuid;
    INSERT INTO audit_logs (school_id, actor_uid, entity_table, entity_id, action, before_data, after_data)
    VALUES (v_school_id, current_app_user_id(), TG_TABLE_NAME, v_entity_id, 'UPDATE', to_jsonb(OLD), to_jsonb(NEW));
    RETURN NEW;
  ELSE
    v_school_id := (to_jsonb(NEW) ->> 'school_id')::uuid;
    v_entity_id := (to_jsonb(NEW) ->> 'id')::uuid;
    INSERT INTO audit_logs (school_id, actor_uid, entity_table, entity_id, action, before_data, after_data)
    VALUES (v_school_id, current_app_user_id(), TG_TABLE_NAME, v_entity_id, 'INSERT', NULL, to_jsonb(NEW));
    RETURN NEW;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'school_settings', 'school_holidays', 'reminder_templates',
    'users', 'user_school_assignments', 'class_teachers',
    'students', 'donations', 'books', 'book_copies',
    'loans', 'wish_list_items', 'donor_pledges'
  ] LOOP
    EXECUTE format(
      'CREATE TRIGGER trg_%I_audit AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION record_audit_log();',
      tbl, tbl
    );
  END LOOP;
END;
$$;

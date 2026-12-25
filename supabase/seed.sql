-- =============================================================================
-- seed.sql — Deterministic Staging / Dev Seed Data
-- Fixed UUIDs match docs/mocks/sync_pull_sample.json & sync_push_sample.json
-- =============================================================================

-- 1. Pilot School & Settings
INSERT INTO schools (id, code, name, district) VALUES
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'TM01', 'Tend & Mend Pilot School', 'Madurai')
ON CONFLICT (id) DO NOTHING;

INSERT INTO school_settings (
  school_id, loan_period_days, borrowing_limit,
  reminder_day_1, reminder_day_2, lost_prompt_days,
  skip_saturdays, default_language
) VALUES (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 7, 2, 1, 7, 30, FALSE, 'ta'
) ON CONFLICT (school_id) DO NOTHING;

-- Sample holiday
INSERT INTO school_holidays (id, school_id, holiday_date, label) VALUES
  ('f0000001-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2027-01-14', 'Pongal')
ON CONFLICT (id) DO NOTHING;

-- Draft Tamil & English SMS templates (replace with final DLT-approved text & IDs)
INSERT INTO reminder_templates (id, school_id, reminder_type, channel, language, body_template, dlt_template_id) VALUES
  ('f1000001-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'overdue_day_1', 'sms', 'ta',
   'அன்புள்ள பெற்றோரே, {{student_name}} வாங்கிய "{{book_title}}" நூல் {{due_date}} அன்று திருப்பித் தர வேண்டியிருந்தது. தயவுசெய்து நாளை பள்ளிக்கு அனுப்பவும்.', NULL),
  ('f1000001-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'overdue_day_1', 'sms', 'en',
   'Dear parent, "{{book_title}}" borrowed by {{student_name}} was due on {{due_date}}. Please send it back to school tomorrow.', NULL),
  ('f1000001-0000-4000-8000-000000000003', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'overdue_day_7', 'sms', 'ta',
   'நினைவூட்டல்: {{student_name}} வாங்கிய "{{book_title}}" நூல் 7 நாட்களாக தாமதமாக உள்ளது. தயவுசெய்து பள்ளி நூலகத்தில் திருப்பித் தரவும்.', NULL),
  ('f1000001-0000-4000-8000-000000000004', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'overdue_day_7', 'sms', 'en',
   'Reminder: "{{book_title}}" borrowed by {{student_name}} is 7 days overdue. Please return it to the school library.', NULL)
ON CONFLICT (id) DO NOTHING;

-- 2. Test Users (one per role; replace firebase_uid with staging Firebase UIDs)
INSERT INTO users (id, firebase_uid, full_name, phone, global_role) VALUES
  ('11111111-1111-4111-8111-111111111111', 'seed-super-admin',  'Super Admin (Test)',    '+919000000001', 'super_admin'),
  ('11111111-1111-4111-8111-111111111112', 'seed-school-admin', 'Headmaster (Test)',     '+919000000002', 'school_admin'),
  ('11111111-1111-4111-8111-111111111113', 'seed-teacher-c3',   'Class 3 Teacher (Test)','+919000000003', 'teacher')
ON CONFLICT (id) DO NOTHING;

INSERT INTO user_school_assignments (id, user_id, school_id, role) VALUES
  ('22222222-2222-4222-8222-222222222201', '11111111-1111-4111-8111-111111111111', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'super_admin'),
  ('22222222-2222-4222-8222-222222222202', '11111111-1111-4111-8111-111111111112', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'school_admin'),
  ('22222222-2222-4222-8222-222222222203', '11111111-1111-4111-8111-111111111113', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'teacher')
ON CONFLICT (id) DO NOTHING;

-- 3. Classes & Teacher Assignment (Teacher assigned ONLY to Class 3A)
INSERT INTO classes (id, school_id, name, section) VALUES
  ('c0000003-0000-4000-8000-000000000003', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '3', 'A'),
  ('c0000004-0000-4000-8000-000000000004', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '4', 'A'),
  ('c0000005-0000-4000-8000-000000000005', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '5', 'A')
ON CONFLICT (id) DO NOTHING;

INSERT INTO class_teachers (id, school_id, class_id, user_id) VALUES
  ('c1000003-0000-4000-8000-000000000003', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'c0000003-0000-4000-8000-000000000003', '11111111-1111-4111-8111-111111111113')
ON CONFLICT (id) DO NOTHING;

-- 4. Sample Students (includes 1 inactive student with open loan for UAT)
INSERT INTO students (id, school_id, class_id, first_name, roll_number, gender, parent_phone, is_active) VALUES
  ('50000001-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'c0000003-0000-4000-8000-000000000003', 'Kavya',   '1', 'girl', '+919876543210', TRUE),
  ('50000001-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'c0000003-0000-4000-8000-000000000003', 'Karthik', '2', 'boy',  '+919876543211', TRUE),
  ('50000001-0000-4000-8000-000000000003', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'c0000004-0000-4000-8000-000000000004', 'Anitha',  '1', 'girl', '+919876543212', TRUE),
  ('50000001-0000-4000-8000-000000000004', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'c0000005-0000-4000-8000-000000000005', 'Surya',   '1', 'boy',  '+919876543213', FALSE)
ON CONFLICT (id) DO NOTHING;

-- 5. Sample Books & Copies
INSERT INTO books (id, school_id, title, author, language, reading_level, category) VALUES
  ('b0000001-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'பூனைக்குட்டி பயணங்கள்', 'Kavitha Sundar', 'ta', 'beginner', 'story'),
  ('b0000001-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'The Banyan Tree',        'Arun Kumar',     'en', 'level_1',  'nature')
ON CONFLICT (id) DO NOTHING;

INSERT INTO book_copies (id, school_id, book_id, copy_code, shelf, condition, status) VALUES
  ('d0000001-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'b0000001-0000-4000-8000-000000000001', 'TM-TM01-000001', 'A1', 'good', 'borrowed'),
  ('d0000002-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'b0000001-0000-4000-8000-000000000001', 'TM-TM01-000002', 'A1', 'good', 'on_shelf'),
  ('d0000003-0000-4000-8000-000000000003', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'b0000001-0000-4000-8000-000000000002', 'TM-TM01-000003', 'B1', 'good', 'borrowed')
ON CONFLICT (id) DO NOTHING;

-- 6. Sample Loans (1 normal active + 1 aged >30-day overdue on inactive student for UAT)
INSERT INTO loans (
  id, school_id, copy_id, student_id, issued_by_user_id,
  issued_at_client, due_date, status, condition_on_issue
) VALUES
  ('e0000001-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'd0000001-0000-4000-8000-000000000001',
   '50000001-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111113',
   now() - interval '3 days', ((now() AT TIME ZONE 'Asia/Kolkata')::date + 4), 'active', 'good'),
  ('e0000002-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'd0000003-0000-4000-8000-000000000003',
   '50000001-0000-4000-8000-000000000004', '11111111-1111-4111-8111-111111111112',
   now() - interval '40 days', ((now() AT TIME ZONE 'Asia/Kolkata')::date - 33), 'active', 'good')
ON CONFLICT (id) DO NOTHING;

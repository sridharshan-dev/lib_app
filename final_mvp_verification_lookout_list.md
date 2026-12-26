# Final MVP Lookout List — Verification & UAT
Use this list before deploying Phase 1 to the pilot school to confirm every critical path, edge case, and non-functional guarantee works in real rural school conditions.

---

## 1. Real-World Hardware & Network Stress Tests
- [ ] **Low-End Device Test (`N2`):** Install the release APK (bundled ML Kit, split-per-ABI) on a real **Android 8+ device with 2 GB RAM**. Verify APK size is **under 30 MB**, cold start is snappy, and scrolling a list of 500+ books does not lag or crash.
- [ ] **Airplane Mode Full-Period Drill (`N1, N3`):** Turn on Airplane Mode. Run a full mock library period of **30 students**:
  - [ ] Issue 30 books in Class Lending Mode (`F5`) — confirm total time fits comfortably inside one school period.
  - [ ] Return books with condition logs (`F6`).
  - [ ] Verify the **visible offline/pending sync indicator** shows accurate pending counts.
  - [ ] Re-enable internet and confirm **all records sync automatically** with zero duplicates.
- [ ] **Speed Benchmark (`N3`):** Time a single QR scan → issue and QR scan → return. Confirm both complete in **under 15 seconds**.

---

## 2. Offline Conflict & Edge Case Verification
- [ ] **Double-Issue Conflict Test (`Q3, N1`):** Put Phone A and Phone B in Airplane Mode. Issue the **same copy ID** on both phones (Phone A first, Phone B 1 minute later). Bring both online. Confirm the server keeps **Phone A’s loan** and flags **Phone B’s loan** to the School Admin.
- [ ] **5-Second Undo Test (`F6`):** Issue and return a book, then tap **Undo** within 5 seconds (also test backgrounding and reopening within 5 seconds). Verify the persisted Isar `sync_after` hold reverses the action and **nothing erroneous syncs** to the server.
- [ ] **Unreadable / Damaged QR Fallback (`F3`):** Cover half of a QR sticker and verify the teacher can seamlessly tap manual search by **copy ID or title**.
- [ ] **Uncatalogued QR Scan:** Scan a random QR code not in the database:
  - [ ] Logged in as **Admin**: prompts `"Add this book"`.
  - [ ] Logged in as **Volunteer**: instructs volunteer to ask the admin.
- [ ] **Borrowing Limit Block (`F4`):** Try issuing a book to a student already at the school's borrowing limit. Confirm the app **blocks the loan** and clearly displays the **books currently held**.
- [ ] **Inactive Student Test:** Mark a student with an open loan as inactive (left school). Confirm they are **hidden from the Issue list**, while their open loan **still appears on the Overdue list**.

---

## 3. Tamil UI, Usability & Accessibility
- [ ] **Tamil Font Inspection (`N4`):** Switch the app to Tamil on a low-end Android phone. Check for broken ligatures, clipped text, overflowing buttons, or untranslated English strings across all 5 tabs.
- [ ] **3-Tap Rule & Touch Targets (`N5`):** Verify primary tasks (Issue, Return, Overdue list) take **≤ 3 taps** and have large, icon-paired touch targets easy for first-time app users.

---

## 4. Reminders, Holidays & Wish List Loop
- [ ] **Holiday & Sunday Skip Test (`F8, F12`):** Add tomorrow's date as a holiday in School Settings and test on a Sunday (plus configurable Saturday). Verify the **8:00 AM daily SMS job (MSG91) skips sending reminders** on non-school days.
- [ ] **Duplicate Reminder Protection (`F8`):** Trigger the 8:00 AM reminder job twice manually in staging. Confirm the `Reminder` table blocks sending the same message twice in one day to the same parent.
- [ ] **30-Day Lost → Wish List Flow (`F9, F10`):** Age a test loan to 30 days overdue. Verify the admin prompt appears: **rejecting** keeps the loan on the overdue list; **confirming Lost** auto-creates a **Wish List** item (and the same happens when returning a copy marked **Damaged**).

---

## 5. Privacy, Security & Data Safety
- [ ] **Role & Parent Phone Leakage Test (`N7, N8`):** Log in as a **Volunteer / Teacher of Class 3** and attempt to view/fetch a Class 5 student’s parent phone (both in UI and via direct API request). Confirm the **server blocks access**.
- [ ] **Admin Donation Block:** Confirm a **School Admin** cannot log donations (UI hidden + server blocked).
- [ ] **No Child Photos (`N7`):** Confirm the Student form and database schema contain **only** first name, class, roll number, gender, and parent phone.
- [ ] **Shared Phone PIN Switch (`N6, N7`):** Lock the app and unlock using the per-user 4-digit PIN offline. Verify switching users works without a new OTP and encrypted local fields prevent reading another class's parent phone numbers.
- [ ] **Soft Delete & Backup/Export (`N9`):** Delete a test book and verify it is soft-deleted in the DB. Run a full **Excel/CSV export** and verify the scheduled **GitHub Actions `pg_dump` daily backup** workflow runs and stores encrypted backups cleanly.
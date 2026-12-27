import '../constants/enums.dart';

/// Bilingual UI strings (Tamil & English) for the Tend and Mend Library app (N4).
/// Centralizes copy so switching language updates all 5 tabs instantly.
class AppStrings {
  const AppStrings._(this.language);
  final AppLanguage language;

  bool get isTamil => language == AppLanguage.ta;

  static AppStrings of(AppLanguage lang) => AppStrings._(lang);

  String get appTitle => isTamil ? 'நூலக மேலாண்மை' : 'Tend & Mend Library';

  // Language picker
  String get chooseLanguage => isTamil ? 'மொழியைத் தேர்ந்தெடுக்கவும்' : 'Choose Language';
  String get languageSubtitle => isTamil
      ? 'அமைப்புகளில் எப்போது வேண்டுமானாலும் மாற்றலாம்.'
      : 'You can change this anytime in Settings.';
  String get continueLabel => isTamil ? 'தொடரவும்' : 'Continue';

  // Bottom tabs (5 tabs per spec)
  String get tabHome => isTamil ? 'முகப்பு' : 'Home';
  String get tabScan => isTamil ? 'ஸ்கேன்' : 'Scan';
  String get tabBooks => isTamil ? 'புத்தகங்கள்' : 'Books';
  String get tabStudents => isTamil ? 'மாணவர்கள்' : 'Students';
  String get tabMore => isTamil ? 'மேலும்' : 'More';

  // Sync status badge (N1)
  String get syncOnline => isTamil ? 'இணைப்பு உள்ளது' : 'Online';
  String get syncOffline => isTamil ? 'ஆஃப்லைன்' : 'Offline';
  String get syncSyncing => isTamil ? 'ஒத்திசைக்கிறது...' : 'Syncing...';
  String pendingCount(int count) =>
      isTamil ? '$count நிலுவை' : '$count pending';

  // Home
  String get todaySummary => isTamil ? 'இன்றைய சுருக்கம்' : "Today's Summary";
  String get overdueList => isTamil ? 'தாமதமான புத்தகங்கள்' : 'Overdue List';
  String get booksOnShelf => isTamil ? 'அலமாரியில்' : 'On Shelf';
  String get activeLoans => isTamil ? 'கொடுக்கப்பட்டவை' : 'Borrowed';
  String get studentsCount => isTamil ? 'மாணவர்கள்' : 'Students';
  String get loadSampleData =>
      isTamil ? 'மாதிரி தரவை ஏற்று' : 'Load Sample Data';

  // Scan
  String get scanPrompt => isTamil
      ? 'புத்தகத்தின் QR குறியீட்டைக் காட்டவும்'
      : 'Point camera at book QR sticker';
  String get manualSearch =>
      isTamil ? 'கைமுறையாகத் தேடவும்' : 'Search by copy ID or title';
  String get undoAction => isTamil ? 'திரும்பப்பெறு' : 'Undo';

  // Books / Students / More placeholders
  String get wishList => isTamil ? 'விருப்பப் பட்டியல்' : 'Wish List';
  String get classList => isTamil ? 'வகுப்புகள்' : 'Classes';
  String get schoolSettings => isTamil ? 'பள்ளி அமைப்புகள்' : 'School Settings';
  String get appSettings => isTamil ? 'செயலி அமைப்புகள்' : 'App Settings';
  String get switchLanguage => isTamil ? 'மொழி மாற்றம்' : 'Switch Language';
  String get reports => isTamil ? 'அறிக்கைகள்' : 'Reports';
  String get donations => isTamil ? 'நன்கொடைகள்' : 'Donations';
  String get users => isTamil ? 'பயனர்கள்' : 'Users';
  String get exportData =>
      isTamil ? 'தரவு ஏற்றுமதி (CSV/Excel)' : 'Export Data (CSV/Excel)';
  String get noDataYet =>
      isTamil ? 'தரவு இன்னும் இல்லை.' : 'No data loaded yet.';
  String get sampleDataLoaded =>
      isTamil ? 'மாதிரி தரவு ஏற்றப்பட்டது' : 'Sample data loaded';
  String daysOverdue(int days) =>
      isTamil ? '$days நாள் தாமதம்' : '${days}d overdue';
  String get inactiveBadge => isTamil ? 'செயலில் இல்லை' : 'Inactive';
  String copiesCount(int onShelf, int total) =>
      isTamil ? '$onShelf / $total அலமாரியில்' : '$onShelf / $total on shelf';
  String classLabel(String name, String section) =>
      isTamil ? 'வகுப்பு $name$section' : 'Class $name$section';
  String get noOverdueBooks =>
      isTamil ? 'தாமதமான புத்தகங்கள் இல்லை' : 'No overdue books right now';
  String get searchHint =>
      isTamil ? 'தலைப்பு அல்லது நகல் எண்...' : 'Title or copy ID...';
  String get rollPrefix => isTamil ? 'எண்' : 'Roll';

  // Books & Copies CRUD (F1, F2)
  String get addBook => isTamil ? 'புத்தகம் சேர்' : 'Add Book';
  String get editBook => isTamil ? 'புத்தகம் திருத்து' : 'Edit Book';
  String get bookTitle => isTamil ? 'தலைப்பு' : 'Title';
  String get author => isTamil ? 'ஆசிரியர்' : 'Author';
  String get languageLabel => isTamil ? 'மொழி' : 'Language';
  String get readingLevel => isTamil ? 'வாசிப்பு நிலை' : 'Reading Level';
  String get category => isTamil ? 'வகை' : 'Category';
  String get isbnLabel => isTamil ? 'ISBN (விருப்பம்)' : 'ISBN (optional)';
  String get shelfLabel => isTamil ? 'அலமாரி' : 'Shelf';
  String get numberOfCopies => isTamil ? 'நகல்கள் எண்ணிக்கை' : 'Number of Copies';
  String get addCopy => isTamil ? 'நகல் சேர்' : 'Add Copy';
  String get save => isTamil ? 'சேமி' : 'Save';
  String get cancel => isTamil ? 'ரத்து' : 'Cancel';
  String get deleteLabel => isTamil ? 'நீக்கு' : 'Delete';
  String get requiredField => isTamil ? 'தேவையான புலம்' : 'Required';
  String get printQrLabels => isTamil ? 'QR லேபிள் PDF' : 'Print QR Labels';
  String get bookSaved => isTamil ? 'புத்தகம் சேமிக்கப்பட்டது' : 'Book saved';
  String get copiesListTitle => isTamil ? 'நகல்கள்' : 'Copies';
  String get viewBook => isTamil ? 'புத்தக விவரம்' : 'View Book';
  String get deleteBookConfirm => isTamil
      ? 'இந்தப் புத்தகத்தை நீக்கவா? (மென்-நீக்கம்)'
      : 'Soft-delete this book and hide it from lists?';

  // Scan & Uncatalogued QR (F3)
  String get uncataloguedTitle =>
      isTamil ? 'பதிவு செய்யப்படாத QR' : 'Book Not Found';
  String get uncataloguedAdminMsg => isTamil
      ? 'இந்த QR குறியீடு பட்டியலில் இல்லை. இப்போது சேர்க்கவா?'
      : 'This QR code is not in the catalogue. Add this book now?';
  String get uncataloguedVolunteerMsg => isTamil
      ? 'இந்தப் புத்தகம் பதிவு செய்யப்படவில்லை. நிர்வாகியிடம் தெரிவிக்கவும்.'
      : 'This book is not registered. Please ask the school admin to add it.';
  String get addThisBook => isTamil ? 'இந்தப் புத்தகத்தை சேர்' : 'Add this book';
  // ISBN lookup (F13)
  String get scanIsbn => isTamil ? 'ISBN ஸ்கேன் செய்' : 'Scan ISBN';
  String get scanIsbnPrompt => isTamil
      ? 'புத்தகத்தின் பின் அட்டையில் உள்ள பார்கோடைக் காட்டவும்'
      : 'Point camera at the barcode on the back cover';
  String get fetchBookDetails =>
      isTamil ? 'விவரங்களைப் பெறு' : 'Get book details';
  String get isbnLookingUp =>
      isTamil ? 'விவரங்களைத் தேடுகிறது...' : 'Looking up book details...';
  String get isbnFound => isTamil
      ? 'விவரங்கள் நிரப்பப்பட்டன. சேமிக்கும் முன் சரிபார்க்கவும்.'
      : 'Details filled in. Please check them before saving.';
  String get isbnNotFound => isTamil
      ? 'இந்த ISBN-க்கு விவரங்கள் கிடைக்கவில்லை. கைமுறையாக நிரப்பவும்.'
      : 'No details found for this ISBN. Please fill them in yourself.';
  String get isbnUnavailable => isTamil
      ? 'ஆன்லைனில் தேட முடியவில்லை. கைமுறையாக நிரப்பவும் அல்லது மீண்டும் முயலவும்.'
      : 'Could not look this up online. Fill in the details yourself or try again.';
  String get isbnInvalid => isTamil
      ? 'ISBN சரியாக இல்லை. எண்களைச் சரிபார்க்கவும்.'
      : 'This ISBN is not valid. Please check the numbers.';
  String isbnAlreadyInCatalogue(String title) => isTamil
      ? 'இந்தப் புத்தகம் ஏற்கனவே உள்ளது: $title'
      : 'This book is already in the catalogue: $title';
  String get pauseCamera => isTamil ? 'கேமரா நிறுத்து' : 'Pause Camera';
  String get resumeCamera => isTamil ? 'கேமரா இயக்கு' : 'Resume Camera';
  String get toggleTorch => isTamil ? 'ஒளி' : 'Torch';
  String get noSearchResults =>
      isTamil ? 'பொருத்தமான புத்தகங்கள் இல்லை' : 'No matching books found';
  String get conditionLabel => isTamil ? 'நிலை' : 'Condition';
  String get statusLabel => isTamil ? 'இருப்பு' : 'Status';

  // Students & CSV Import (F11, N7)
  String get addStudent => isTamil ? 'மாணவர் சேர்' : 'Add Student';
  String get editStudent => isTamil ? 'மாணவர் திருத்து' : 'Edit Student';
  String get importCsv => isTamil ? 'CSV இறக்குமதி' : 'Import CSV';
  String get firstName => isTamil ? 'பெயர்' : 'First Name';
  String get classNameLabel => isTamil ? 'வகுப்பு' : 'Class';
  String get sectionLabel => isTamil ? 'பிரிவு' : 'Section';
  String get rollNumberLabel => isTamil ? 'எண்' : 'Roll Number';
  String get genderLabel => isTamil ? 'பாலினம்' : 'Gender';
  String get parentPhoneLabel => isTamil ? 'பெற்றோர் எண்' : 'Parent Phone';
  String get activeStudentLabel =>
      isTamil ? 'செயலில் உள்ள மாணவர்' : 'Active Student';
  String get studentSaved =>
      isTamil ? 'மாணவர் சேமிக்கப்பட்டது' : 'Student saved';
  String get csvHint => isTamil
      ? 'வரிசையை ஒட்டவும்: class_name,section,roll_number,first_name,gender,parent_phone,is_active'
      : 'Paste rows: class_name,section,roll_number,first_name,gender,parent_phone,is_active';
  String get loadSampleCsv => isTamil ? 'மாதிரி CSV' : 'Use Sample CSV';
  String importedCount(int count) =>
      isTamil ? '$count மாணவர்கள் சேர்க்கப்பட்டனர்' : '$count students imported';
  String get privacyNoPhotoNote => isTamil
      ? 'பாதுகாப்பு (N7): குழந்தை புகைப்படங்கள் சேகரிக்கப்படாது.'
      : 'Privacy (N7): No child photos are collected.';

  // School Settings (F12)
  String get loanPeriodDays =>
      isTamil ? 'கடன் காலம் (நாட்கள்)' : 'Loan Period (days)';
  String get borrowingLimit =>
      isTamil ? 'புத்தக வரம்பு (ஒரு மாணவருக்கு)' : 'Borrowing Limit (per student)';
  String get reminderDay1 =>
      isTamil ? '1-ஆம் நினைவூட்டல் (நாள்)' : '1st Reminder (days late)';
  String get reminderDay2 =>
      isTamil ? '2-ஆம் நினைவூட்டல் (நாள்)' : '2nd Reminder (days late)';
  String get lostPromptDays =>
      isTamil ? 'காணாமல் போனது அறிவிப்பு (நாள்)' : 'Lost Prompt (days late)';
  String get skipSaturdays =>
      isTamil ? 'சனிக்கிழமைகளில் SMS அனுப்ப வேண்டாம்' : 'Skip Saturdays for SMS';
  String get holidaysTitle => isTamil ? 'பள்ளி விடுமுறைகள்' : 'School Holidays';
  String get addHoliday => isTamil ? 'விடுமுறை சேர்' : 'Add Holiday';
  String get holidayLabel => isTamil ? 'விடுமுறை பெயர்' : 'Holiday Name';
  String get reminderTemplatesTitle =>
      isTamil ? 'SMS வார்ப்புருக்கள்' : 'SMS Reminder Templates';
  String get settingsSaved =>
      isTamil ? 'அமைப்புகள் சேமிக்கப்பட்டன' : 'Settings saved';
  String get invalidCadenceError => isTamil
      ? 'நாட்கள் வரிசையாக இருக்க வேண்டும்: நாள் 1 < நாள் 2 < காணாமல்'
      : 'Timings must increase: Day 1 < Day 2 < Lost prompt';
  String get tamilLimitWarning => isTamil
      ? '70 எழுத்துகளுக்கு மேல் = 2+ SMS கட்டணம்!'
      : 'Over 70 chars = 2+ Unicode SMS credits!';

  // Lending, Class Mode & Returns (F4–F6, F9)
  String get issueBook => isTamil ? 'புத்தகம் வழங்கு' : 'Issue Book';
  String get returnBook => isTamil ? 'திருப்பிப் பெறு' : 'Return Book';
  String get classLendingMode => isTamil ? 'வகுப்பு வழங்கல்' : 'Class Lending Mode';
  String get selectClass => isTamil ? 'வகுப்பைத் தேர்ந்தெடு' : 'Select Class';
  String get selectStudent => isTamil ? 'மாணவரைத் தேர்ந்தெடு' : 'Select Student';
  String get limitBlockedTitle =>
      isTamil ? 'புத்தக வரம்பு எட்டப்பட்டது' : 'Borrowing Limit Reached';
  String get limitBlockedBody => isTamil
      ? 'இந்த மாணவர் ஏற்கனவே வைத்திருக்கும் புத்தகங்கள்:'
      : 'This student currently holds:';
  String get confirmIssue => isTamil ? 'வழங்கலை உறுதிசெய்' : 'Confirm Issue';
  String get confirmReturn => isTamil ? 'திரும்பப்பெறலை உறுதிசெய்' : 'Confirm Return';
  String get damagedWishNote => isTamil
      ? 'சேதமடைந்ததாக குறித்தால் விருப்பப் பட்டியலில் சேர்க்கப்படும் (F9).'
      : 'Marking as damaged automatically adds a Wish List item (F9).';
  String get skipStudent => isTamil ? 'தவிர்' : 'Skip';
  String get finishSession => isTamil ? 'முடி' : 'Finish';
  String get returnNotesHint => isTamil ? 'குறிப்புகள் (விருப்பம்)' : 'Notes (optional)';
  // 3-face review on return (F14)
  String get reviewTitle => isTamil
      ? 'புத்தகம் எப்படி இருந்தது? (விருப்பம்)'
      : 'How was the book? (optional)';
  String get teacherCommentHint =>
      isTamil ? 'ஆசிரியர் கருத்து (விருப்பம்)' : 'Teacher comment (optional)';
  String ratingLabel(EmojiRating rating) => switch (rating) {
        EmojiRating.loved => isTamil ? 'மிகவும் பிடித்தது' : 'Loved it',
        EmojiRating.okay => isTamil ? 'பரவாயில்லை' : 'Okay',
        EmojiRating.notForMe => isTamil ? 'பிடிக்கவில்லை' : 'Not for me',
      };

  String get actionUndone => isTamil ? 'செயல் திரும்பப் பெறப்பட்டது' : 'Action undone';
  String get undoExpired => isTamil
      ? '5 வினாடிகள் முடிந்துவிட்டன; ஒத்திசைவுக்கு அனுப்பப்பட்டது'
      : '5s undo window expired; queued for sync';
  String get issuedSuccess => isTamil ? 'புத்தகம் வழங்கப்பட்டது' : 'Book issued';
  String get returnedSuccess => isTamil ? 'புத்தகம் பெறப்பட்டது' : 'Book returned';
  String get copyNotOnShelf =>
      isTamil ? 'இந்த நகல் அலமாரியில் இல்லை' : 'This copy is not on the shelf';
  String get enterCopyId => isTamil ? 'நகல் எண் / QR' : 'Copy ID or QR';
  String get scanNextCopy => isTamil ? 'வழங்கு & அடுத்து' : 'Issue & Next';
  String get sessionComplete =>
      isTamil ? 'வகுப்பு வழங்கல் முடிந்தது' : 'Class lending session complete';
  String get duePrefix => isTamil ? 'கடைசி தேதி' : 'Due';

  // Lost Prompt, Wish List & Conflict Notifications (F9, F10, Q3)
  String get confirmLost => isTamil ? 'காணாமல் உறுதி' : 'Confirm Lost';
  String get keepOverdue => isTamil ? 'தாமதத்தில் வை' : 'Keep Overdue';
  String get markedLostAddedWish => isTamil
      ? 'காணாமல் போனதாகக் குறிக்கப்பட்டு விருப்பப் பட்டியலில் சேர்க்கப்பட்டது'
      : 'Marked Lost and added to Wish List';
  String get keptOnOverdueList => isTamil
      ? 'புத்தகம் தாமதப் பட்டியலில் தொடர்ந்து இருக்கும்'
      : 'Kept active on the overdue list';
  String get addWishItem => isTamil ? 'தேவை சேர்' : 'Add Wish Item';
  String get editWishItem => isTamil ? 'தேவை திருத்து' : 'Edit Wish Item';
  String get priorityLabel => isTamil ? 'முன்னுரிமை' : 'Priority';
  String get qtyNeededLabel => isTamil ? 'எண்ணிக்கை' : 'Qty Needed';
  String get reasonLabel => isTamil ? 'காரணம்' : 'Reason';
  String get markPledged => isTamil ? 'உறுதியளிக்கப்பட்டது' : 'Mark Pledged';
  String get markReceived => isTamil ? 'பெறப்பட்டது' : 'Mark Received';
  String get filterAll => isTamil ? 'அனைத்தும்' : 'All';
  String get notificationsTitle =>
      isTamil ? 'அறிவிப்புகள் & முரண்பாடுகள்' : 'Notifications & Conflicts';
  String get conflictsSection =>
      isTamil ? 'இரட்டை வழங்கல் முரண்பாடுகள்' : 'Double-Issue Conflicts';
  String get noNotifications =>
      isTamil ? 'புதிய அறிவிப்புகள் இல்லை' : 'No alerts or conflicts';
  String get keepEarlierLoan =>
      isTamil ? 'முந்தைய கடனை வைத்திரு' : 'Keep Earlier Loan';
  String get conflictResolved =>
      isTamil ? 'முரண்பாடு தீர்க்கப்பட்டது' : 'Conflict resolved';

  // Shared-Phone PIN Lock & Parent Phone Privacy (N6, N7)
  String get switchUserLock =>
      isTamil ? 'பயனர் மாற்றம் / PIN பூட்டு' : 'Switch User / Lock PIN';
  String get chooseUserTitle =>
      isTamil ? 'பயனரைத் தேர்ந்தெடுக்கவும்' : 'Choose User';
  // School picker, only for users with 2+ schools
  String get chooseSchool =>
      isTamil ? 'பள்ளியைத் தேர்ந்தெடுக்கவும்' : 'Choose School';
  String schoolNumber(int n) => isTamil ? 'பள்ளி $n' : 'School $n';
  String get schoolNotDownloaded => isTamil
      ? 'இந்த ஃபோனில் இன்னும் பதிவிறக்கப்படவில்லை'
      : 'Not downloaded to this phone yet';

  String get enterPinTitle => isTamil ? '4-இலக்க PIN உள்ளிடவும்' : 'Enter 4-Digit PIN';
  String get setupPinTitle => isTamil ? 'புதிய 4-இலக்க PIN அமைக்கவும்' : 'Set Up 4-Digit PIN';
  String get confirmPinTitle =>
      isTamil ? 'PIN மீண்டும் உள்ளிடவும்' : 'Confirm 4-Digit PIN';
  String get pinMismatch =>
      isTamil ? 'PIN பொருந்தவில்லை. மீண்டும் முயற்சிக்கவும்.' : 'PINs did not match. Try again.';
  String get pinWrong =>
      isTamil ? 'தவறான PIN.' : 'Incorrect PIN.';
  String get pinLockedOut => isTamil
      ? '5 தவறான முயற்சிகள். ஆன்லைன் OTP உள்நுழைவு தேவை.'
      : 'Locked after 5 failed attempts. Online OTP login required.';
  String get pinSetSuccess => isTamil ? 'PIN சேமிக்கப்பட்டது' : 'PIN saved';
  String get phoneRestricted =>
      isTamil ? 'பாதுகாக்கப்பட்டது (இந்த வகுப்பு ஆசிரியருக்கு மட்டும்)' : 'Restricted (admins & class teacher only)';
  String get backToUsers => isTamil ? 'பயனர் பட்டியல்' : 'Change User';
}

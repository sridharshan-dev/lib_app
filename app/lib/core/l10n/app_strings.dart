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
  String get isbnDetected => isTamil
      ? 'ISBN பார்கோடு கண்டறியப்பட்டது (ஆன்லைன் தேடல் விரைவில்)'
      : 'ISBN barcode detected (online pre-fill coming soon)';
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
}

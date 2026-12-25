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
}

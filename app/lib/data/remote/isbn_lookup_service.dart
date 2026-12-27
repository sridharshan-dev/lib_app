import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/isbn.dart';

/// Book details used to pre-fill the Add Book form.
class IsbnBookDetails {
  const IsbnBookDetails({
    required this.title,
    this.author,
    this.language,
    this.category,
  });

  final String title;
  final String? author;

  /// `ta` or `en`; `null` when unknown or not a supported language.
  final String? language;
  final String? category;
}

enum IsbnLookupStatus {
  found,

  /// Every source answered and none knows this ISBN.
  notFound,

  /// At least one source could not be reached, so the ISBN may still exist.
  unavailable,
}

class IsbnLookupResult {
  const IsbnLookupResult(this.status, [this.details]);

  final IsbnLookupStatus status;
  final IsbnBookDetails? details;
}

/// Online ISBN lookup (`F13`). Sends only the ISBN; never throws.
///
/// Google Books allows zero requests without an API key, so it is used only
/// when one is supplied at build time:
/// `--dart-define=GOOGLE_BOOKS_API_KEY=...`. Open Library needs no key.
class IsbnLookupService {
  IsbnLookupService({
    http.Client? client,
    this.googleApiKey = const String.fromEnvironment('GOOGLE_BOOKS_API_KEY'),
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String googleApiKey;
  final Duration timeout;

  void close() => _client.close();

  Future<IsbnLookupResult> lookup(String isbn) async {
    final isbn13 = Isbn.normalize(isbn);
    if (isbn13 == null) {
      return const IsbnLookupResult(IsbnLookupStatus.notFound);
    }

    var anyFailed = false;
    for (final source in [
      if (googleApiKey.isNotEmpty) _fromGoogleBooks,
      _fromOpenLibrary,
    ]) {
      try {
        final details = await source(isbn13);
        if (details != null) {
          return IsbnLookupResult(IsbnLookupStatus.found, details);
        }
      } catch (_) {
        // Offline, timeout, quota or malformed reply: try the next source.
        anyFailed = true;
      }
    }
    return IsbnLookupResult(
      anyFailed ? IsbnLookupStatus.unavailable : IsbnLookupStatus.notFound,
    );
  }

  Future<IsbnBookDetails?> _fromOpenLibrary(String isbn13) async {
    final json = await _getJson(
      Uri.https('openlibrary.org', '/api/books', {
        'bibkeys': 'ISBN:$isbn13',
        'format': 'json',
        'jscmd': 'details',
      }),
    );
    final entry = json['ISBN:$isbn13'] as Map<String, dynamic>?;
    final details = entry?['details'] as Map<String, dynamic>?;
    if (details == null) return null;

    final languages = [
      for (final l in details['languages'] as List<dynamic>? ?? const [])
        ((l as Map<String, dynamic>)['key'] as String).split('/').last,
    ];
    return _build(
      isbn13: isbn13,
      title: details['title'] as String?,
      subtitle: details['subtitle'] as String?,
      authors: [
        for (final a in details['authors'] as List<dynamic>? ?? const [])
          (a as Map<String, dynamic>)['name'] as String?,
      ],
      languages: languages,
    );
  }

  Future<IsbnBookDetails?> _fromGoogleBooks(String isbn13) async {
    final json = await _getJson(
      Uri.https('www.googleapis.com', '/books/v1/volumes', {
        'q': 'isbn:$isbn13',
        'maxResults': '1',
        'key': googleApiKey,
      }),
    );
    final items = json['items'] as List<dynamic>? ?? const [];
    if (items.isEmpty) return null;
    final info = (items.first as Map<String, dynamic>)['volumeInfo']
        as Map<String, dynamic>;
    final categories = info['categories'] as List<dynamic>? ?? const [];
    final language = info['language'] as String?;
    return _build(
      isbn13: isbn13,
      title: info['title'] as String?,
      subtitle: info['subtitle'] as String?,
      authors: [
        for (final a in info['authors'] as List<dynamic>? ?? const [])
          a as String?,
      ],
      languages: [?language],
      category: categories.isEmpty ? null : categories.first as String?,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri).timeout(timeout);
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}');
    }
    // Decode bytes directly: Tamil titles break if the charset is not declared.
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  static IsbnBookDetails? _build({
    required String isbn13,
    required String? title,
    required String? subtitle,
    required List<String?> authors,
    required List<String> languages,
    String? category,
  }) {
    final cleanTitle = _clean(title);
    if (cleanTitle == null) return null;
    final cleanSubtitle = _clean(subtitle);
    final names = authors.map(_clean).nonNulls.join(', ');
    return IsbnBookDetails(
      title: cleanSubtitle == null ? cleanTitle : '$cleanTitle: $cleanSubtitle',
      author: names.isEmpty ? null : names,
      language: _language(isbn13, cleanTitle, languages),
      category: _clean(category),
    );
  }

  static String? _language(String isbn13, String title, List<String> codes) {
    if (codes.any((c) => c == 'tam' || c == 'ta')) return 'ta';
    if (RegExp(r'[\u0B80-\u0BFF]').hasMatch(title)) return 'ta';
    if (codes.isNotEmpty) {
      return codes.any((c) => c == 'eng' || c.startsWith('en')) ? 'en' : null;
    }
    // ISBN groups 978-0 and 978-1 are the English-language area.
    return isbn13.startsWith('9780') || isbn13.startsWith('9781') ? 'en' : null;
  }

  static String? _clean(String? v) {
    final trimmed = v?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

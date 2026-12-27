import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lib_app/core/constants/enums.dart';
import 'package:lib_app/core/constants/isbn.dart';
import 'package:lib_app/core/constants/qr_format.dart';
import 'package:lib_app/data/remote/isbn_lookup_service.dart';
import 'package:lib_app/presentation/providers/app_providers.dart';
import 'package:lib_app/presentation/providers/database_providers.dart';
import 'package:lib_app/presentation/screens/book_form_screen.dart';
import 'package:material_ui/material_ui.dart';

const _isbnA = '9780143333623';
const _isbnB = '9780439708180';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

Map<String, dynamic> _openLibrary(
  String isbn,
  String title, {
  String? author,
  List<String> languages = const [],
}) =>
    {
      'ISBN:$isbn': {
        'details': {
          'title': title,
          if (author != null)
            'authors': [
              {'key': '/authors/OL1A', 'name': author},
            ],
          'languages': [
            for (final l in languages) {'key': '/languages/$l'},
          ],
        },
      },
    };

IsbnLookupService _service(MockClientHandler handler, {String key = ''}) =>
    IsbnLookupService(
      client: MockClient(handler),
      googleApiKey: key,
      timeout: const Duration(milliseconds: 50),
    );

void main() {
  group('Isbn.normalize (F13)', () {
    test('accepts valid ISBN-13 and converts ISBN-10', () {
      expect(Isbn.normalize('978-0-14-333362-3'), _isbnA);
      expect(Isbn.normalize('0-439-70818-4'), _isbnB);
      expect(Isbn.normalize('818386080x'), '9788183860802');
    });

    test('rejects phone numbers, groceries, bad check digits and QR text', () {
      expect(Isbn.normalize('9876543211'), isNull);
      expect(Isbn.normalize('8901030865278'), isNull);
      expect(Isbn.normalize('9780143333624'), isNull);
      expect(Isbn.normalize('https://example.org/$_isbnA'), isNull);
      expect(QrFormat.isIsbnBarcode('TM1:TM-TM01-000142'), isFalse);
    });
  });

  group('IsbnLookupService (F13)', () {
    test('reads Open Library and skips Google without a key', () async {
      final hosts = <String>[];
      final result = await _service((req) async {
        hosts.add(req.url.host);
        return _json(
          _openLibrary(_isbnA, 'பொன்னியின் செல்வன்',
              author: 'கல்கி', languages: ['tam']),
        );
      }).lookup(_isbnA);

      expect(hosts, ['openlibrary.org']);
      expect(result.status, IsbnLookupStatus.found);
      expect(result.details!.title, 'பொன்னியின் செல்வன்');
      expect(result.details!.author, 'கல்கி');
      expect(result.details!.language, 'ta');
    });

    test('uses Google with a key and falls back when its quota is exhausted',
        () async {
      final google = await _service(
        key: 'k',
        (req) async => _json({
          'items': [
            {
              'volumeInfo': {
                'title': 'Title',
                'subtitle': 'Sub',
                'authors': ['A', 'B'],
                'language': 'en',
                'categories': ['Fiction'],
              },
            },
          ],
        }),
      ).lookup(_isbnA);
      expect(google.details!.title, 'Title: Sub');
      expect(google.details!.author, 'A, B');
      expect(google.details!.category, 'Fiction');

      final fallback = await _service(
        key: 'k',
        (req) async => req.url.host == 'openlibrary.org'
            ? _json(_openLibrary(_isbnA, 'From OL'))
            : _json({'error': {}}, 429),
      ).lookup(_isbnA);
      expect(fallback.details!.title, 'From OL');
    });

    test('separates unknown ISBNs from connection failures', () async {
      Future<IsbnLookupStatus> status(MockClientHandler h, {String key = ''}) =>
          _service(h, key: key).lookup(_isbnA).then((r) => r.status);

      expect(await status((_) async => _json({})), IsbnLookupStatus.notFound);
      expect(
        await status((_) async => throw http.ClientException('offline')),
        IsbnLookupStatus.unavailable,
      );
      expect(
        await status((_) => Completer<http.Response>().future),
        IsbnLookupStatus.unavailable,
      );
      expect(
        await status((_) async => http.Response('<html>', 200)),
        IsbnLookupStatus.unavailable,
      );
      expect(
        await status(
          key: 'k',
          (req) async => req.url.host == 'openlibrary.org'
              ? _json({})
              : _json({}, 429),
        ),
        IsbnLookupStatus.unavailable,
      );
    });

    test('leaves language empty when unsupported or unknown', () async {
      Future<String?> language(String isbn, List<String> codes) =>
          _service((_) async => _json(_openLibrary(isbn, 'T', languages: codes)))
              .lookup(isbn)
              .then((r) => r.details!.language);

      expect(await language(_isbnA, ['hin']), isNull);
      expect(await language(_isbnA, []), 'en');
      expect(await language('9788183860802', []), isNull);
    });
  });

  group('Book form pre-fill (F13)', () {
    Future<void> pumpForm(
      WidgetTester tester,
      MockClientHandler handler, {
      String? isbn,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appLanguageProvider.overrideWith(() => _EnglishLanguage()),
            isbnLookupServiceProvider.overrideWithValue(_service(handler)),
          ],
          child: MaterialApp(home: BookFormScreen(initialIsbn: isbn)),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    String text(WidgetTester tester, String label) =>
        tester.widget<TextFormField>(field(label)).controller!.text;

    Future<http.Response> twoBooks(http.Request req) async =>
        req.url.query.contains(_isbnA)
            ? _json(_openLibrary(_isbnA, 'Book A',
                author: 'Author A', languages: ['eng']))
            : _json(_openLibrary(_isbnB, 'Book B', languages: ['eng']));

    testWidgets('scanned ISBN fills title, author and language',
        (tester) async {
      await pumpForm(tester, twoBooks, isbn: _isbnA);
      expect(text(tester, 'Title'), 'Book A');
      expect(text(tester, 'Author'), 'Author A');
      expect(find.text('English'), findsOneWidget);
      expect(find.textContaining('Details filled in'), findsOneWidget);
    });

    testWidgets('a second ISBN replaces looked-up text but not typed text',
        (tester) async {
      await pumpForm(tester, twoBooks, isbn: _isbnA);
      await tester.enterText(field('Author'), 'Typed by hand');
      await tester.enterText(field('ISBN (optional)'), _isbnB);
      await tester.tap(find.text('Get book details'));
      await tester.pumpAndSettle();
      expect(text(tester, 'Title'), 'Book B');
      expect(text(tester, 'Author'), 'Typed by hand');
    });

    testWidgets('offline and invalid ISBNs leave the form usable',
        (tester) async {
      await pumpForm(
        tester,
        (_) async => throw http.ClientException('offline'),
        isbn: _isbnA,
      );
      expect(find.textContaining('Could not look this up'), findsOneWidget);
      await tester.enterText(field('Title'), 'Typed title');
      await tester.enterText(field('ISBN (optional)'), '123');
      await tester.tap(find.text('Get book details'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not valid'), findsOneWidget);
      expect(text(tester, 'Title'), 'Typed title');
    });
  });
}

class _EnglishLanguage extends AppLanguageNotifier {
  @override
  AppLanguage build() => AppLanguage.en;
}

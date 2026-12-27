/// Lets each continuously visible QR sticker through once.
///
/// In Class Lending the last book often stays in view while the next student
/// steps up; without this it would be offered to that student too. A sticker
/// counts again after it has been out of view for [quietPeriod].
class ScanDebouncer {
  ScanDebouncer({this.quietPeriod = const Duration(seconds: 2)});

  final Duration quietPeriod;
  final _lastSeen = <String, DateTime>{};

  /// Returns the first newly visible code, or `null`. All [codes] are marked
  /// as seen, so a second sticker in the same view is not picked up next.
  String? firstNew(Iterable<String> codes, DateTime now) {
    _lastSeen.removeWhere((_, seen) => now.difference(seen) >= quietPeriod);
    final visible = codes.toList();
    final fresh = visible.where((c) => !_lastSeen.containsKey(c)).firstOrNull;
    for (final code in visible) {
      _lastSeen[code] = now;
    }
    return fresh;
  }
}

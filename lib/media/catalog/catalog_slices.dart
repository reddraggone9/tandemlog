/// Work over thousands of entries in short pieces, with room for a frame
/// after each: zero-length timers would run back to back.
class CatalogSlices {
  final _worked = Stopwatch()..start();
  bool get over => _worked.elapsedMicroseconds >= 2000;
  Future<void> rest() async {
    await Future<void>.delayed(const Duration(milliseconds: 4));
    _worked.reset();
  }
}

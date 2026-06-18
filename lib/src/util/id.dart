/// Generates short, process-unique ids for annotations without pulling in a
/// uuid dependency. Monotonic within a session, which is all the editor needs
/// (ids are never persisted across runs yet).
class IdGenerator {
  IdGenerator._();

  static int _counter = 0;

  /// Returns a new unique id, e.g. `a_1718700000000000_7`.
  static String next() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return 'a_${now}_${_counter++}';
  }
}

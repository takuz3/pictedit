import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the user is "peeking" — holding the eye button to temporarily hide
/// all annotations and reveal the underlying base image (to check for missed
/// redactions). Transient UI state, never part of the document/history.
class PeekController extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool peeking) => state = peeking;
}

final peekControllerProvider =
    NotifierProvider<PeekController, bool>(PeekController.new);

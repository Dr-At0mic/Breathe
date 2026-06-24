import 'package:flutter/foundation.dart';

/// Drives 30s polling for the tab currently visible in [MainShell] (index 0–2).
class ActiveTabRefreshBus {
  final List<ValueNotifier<int>> _notifiers = List.generate(
    3,
    (_) => ValueNotifier<int>(0),
  );

  ValueNotifier<int> tickFor(int tabIndex) =>
      _notifiers[tabIndex.clamp(0, _notifiers.length - 1)];

  void pulse(int tabIndex) {
    final n = tickFor(tabIndex);
    n.value = n.value + 1;
  }
}

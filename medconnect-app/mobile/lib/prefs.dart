import 'package:flutter/foundation.dart';
import 'core.dart';

/// Settings kept on this device. Logging out clears them.
class Prefs {
  static final dark = ValueNotifier(true);
  static final glass = ValueNotifier(true);
  static final discreet = ValueNotifier(true);
  static final saver = ValueNotifier(false);
  static final unread = ValueNotifier(0);

  static final _saved = {'dark': dark, 'glass': glass, 'discreet': discreet, 'saver': saver};

  static Future<void> load() async {
    for (final e in _saved.entries) {
      final v = await store.read(key: e.key);
      if (v != null) e.value.value = v == '1';
    }
  }

  static Future<void> set(String key, bool v) async {
    _saved[key]!.value = v;
    await store.write(key: key, value: v ? '1' : '0');
  }
}

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../data/local/local_database.dart';

abstract class ThemePrefsStore {
  Future<ThemeMode?> read();
  Future<void> write(ThemeMode mode);
}

class InMemoryThemePrefsStore implements ThemePrefsStore {
  InMemoryThemePrefsStore([this._mode]);

  ThemeMode? _mode;

  @override
  Future<ThemeMode?> read() async => _mode;

  @override
  Future<void> write(ThemeMode mode) async {
    _mode = mode;
  }
}

class SqfliteThemePrefsStore implements ThemePrefsStore {
  SqfliteThemePrefsStore(this._localDb);

  static const _key = 'theme_mode';
  final LocalDatabase _localDb;

  @override
  Future<ThemeMode?> read() async {
    final rows = await _localDb.db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: [_key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['value'] as String?;
    return switch (raw) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => null,
    };
  }

  @override
  Future<void> write(ThemeMode mode) async {
    await _localDb.db.insert(
      'app_state',
      {'key': _key, 'value': mode == ThemeMode.dark ? 'dark' : 'light'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}

/// Manages Light Mode and Dark Mode across the entire app and persists the
/// user's choice locally on the device.
class ThemeProvider extends ChangeNotifier {
  ThemeProvider({ThemePrefsStore? store, ThemeMode initial = ThemeMode.light})
      : _store = store ?? InMemoryThemePrefsStore(initial),
        _mode = initial;

  final ThemePrefsStore _store;
  ThemeMode _mode;

  ThemeMode get themeMode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  Future<void> restore() async {
    try {
      final saved = await _store.read();
      if (saved != null && saved != _mode) {
        _mode = saved;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setDark(bool dark) async {
    final next = dark ? ThemeMode.dark : ThemeMode.light;
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
    try {
      await _store.write(next);
    } catch (_) {}
  }

  Future<void> toggle() => setDark(!isDark);
}

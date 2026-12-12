import 'dart:convert' show JsonUnsupportedObjectError, jsonEncode;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dialogue_save_data.dart';
import 'dialogue_save_exception.dart';

/// Persists and restores [DialogueSaveData].
abstract interface class DialogueSaveStore {
  /// Returns `null` when no save exists.
  ///
  /// Throws [DialogueSaveException] when a save exists but cannot be read or
  /// is incompatible with this app version.
  Future<DialogueSaveData?> load();

  /// Throws [DialogueSaveException] when the save cannot be encoded or written.
  Future<void> save(DialogueSaveData data);

  /// Deletes any saved dialogue.
  ///
  /// This is a no-op when no save exists, and throws [DialogueSaveException]
  /// when the save cannot be removed.
  Future<void> clear();
}

/// Provides [DialogueSaveStoreWithSharedPrefs]
///
/// Intentionally typed [DialogueSaveStore] so users cannot rely on its
/// internals without casting. If you're reading this, suggestion: DON'T cast!
final saveStoreWithPrefsProvider = FutureProvider<DialogueSaveStore>(
  isAutoDispose: false,
  (ref) async {
    return DialogueSaveStoreWithSharedPrefs();
  },
);

/// A [DialogueSaveStore] backed by [SharedPreferencesAsync].
final class DialogueSaveStoreWithSharedPrefs implements DialogueSaveStore {
  new _(
    this.prefs, {
    this.key = defaultKey,
  });

  /// Default preference key for the single autosave slot.
  static const defaultKey = 'mitho.dialogue.save.v1';

  final SharedPreferencesAsync prefs;
  final String key;

  factory({String? key}) {
    final prefs = SharedPreferencesAsync();
    if (key != null) {
      return ._(prefs, key: key);
    } else {
      return ._(prefs);
    }
  }

  @override
  Future<DialogueSaveData?> load() async {
    final String? raw;
    try {
      raw = await prefs.getString(key);
    } on TypeError catch (error, stackTrace) {
      throw DialogueSaveCorruptedException(
        'Stored save data has an unexpected type.',
        error,
        stackTrace,
      );
    } on Exception catch (error, stackTrace) {
      throw DialogueSaveStorageException(
        'Could not read save data from preferences.',
        error,
        stackTrace,
      );
    }

    if (raw == null) {
      return null;
    }
    return DialogueSaveData.fromJsonString(raw);
  }

  @override
  Future<void> save(DialogueSaveData data) async {
    final String encoded;
    try {
      encoded = jsonEncode(data.toJson());
    } on JsonUnsupportedObjectError catch (error, stackTrace) {
      throw DialogueSaveFormatException(
        'variables',
        'Save data could not be encoded as JSON.',
        error,
        stackTrace,
      );
    }

    try {
      await prefs.setString(key, encoded);
    } on Exception catch (error, stackTrace) {
      throw DialogueSaveStorageException(
        'Could not write save data to preferences.',
        error,
        stackTrace,
      );
    }
  }

  @override
  Future<void> clear() async {
    try {
      await prefs.remove(key);
    } on Exception catch (error, stackTrace) {
      throw DialogueSaveStorageException(
        'Could not clear save data from preferences.',
        error,
        stackTrace,
      );
    }
  }
}

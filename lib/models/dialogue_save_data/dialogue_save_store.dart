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

final saveStoreWithPrefsProvider = FutureProvider<DialogueSaveStore>(
  isAutoDispose: false,
  (ref) async {
    return DialogueSaveStoreWithSharedPrefs.createInstance();
  },
);

/// A [DialogueSaveStore] backed by [SharedPreferences].
final class DialogueSaveStoreWithSharedPrefs implements DialogueSaveStore {
  new _(
    this.prefs, {
    this.key = defaultKey,
  });

  /// Default preference key for the single autosave slot.
  static const defaultKey = 'mitho.dialogue.save.v1';

  final SharedPreferences prefs;
  final String key;

  static Future<DialogueSaveStoreWithSharedPrefs> createInstance({String? key}) async {
    final prefs = await SharedPreferences.getInstance();
    if (key != null) {
      return ._(prefs, key: key);
    } else {
      return ._(prefs);
    }
  }

  @override
  Future<DialogueSaveData?> load() async {
    final Object? raw;
    try {
      raw = prefs.get(key);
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
    if (raw is! String) {
      throw DialogueSaveCorruptedException(
        'Stored save data has type ${raw.runtimeType}, expected String.',
      );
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

    final bool written;
    try {
      written = await prefs.setString(key, encoded);
    } on Exception catch (error, stackTrace) {
      throw DialogueSaveStorageException(
        'Could not write save data to preferences.',
        error,
        stackTrace,
      );
    }

    if (!written) {
      throw const DialogueSaveStorageException(
        'The save data was not persisted.',
      );
    }
  }

  @override
  Future<void> clear() async {
    final bool removed;
    try {
      removed = await prefs.remove(key);
    } on Exception catch (error, stackTrace) {
      throw DialogueSaveStorageException(
        'Could not clear save data from preferences.',
        error,
        stackTrace,
      );
    }

    if (!removed) {
      throw const DialogueSaveStorageException(
        'The save data was not cleared.',
      );
    }
  }
}

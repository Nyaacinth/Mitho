import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/dialogue_save_store.dart';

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

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../models/dialogue_save_data/dialogue_save_data.dart';
import '../models/dialogue_save_data/dialogue_save_store.dart';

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

/// Loads the save slot for the continue prompt and for resuming dialogue.
final dialogueResumeProvider = FutureProvider<DialogueSaveData?>(
  isAutoDispose: true,
  retry: (retryCount, error) => null,
  (ref) async {
    final store = await ref.watch(saveStoreWithPrefsProvider.future);
    return store.load();
  },
);

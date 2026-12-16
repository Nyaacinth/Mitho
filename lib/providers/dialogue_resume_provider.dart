import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../models/dialogue_save_data.dart';
import 'save_store_provider.dart';

/// Loads the save slot for the continue prompt and for resuming dialogue.
final dialogueResumeProvider = FutureProvider<DialogueSaveData?>(
  isAutoDispose: true,
  retry: (retryCount, error) => null,
  (ref) async {
    final store = await ref.watch(saveStoreWithPrefsProvider.future);
    return store.load();
  },
);

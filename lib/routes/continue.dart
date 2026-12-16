import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';
import '../models/dialogue_save_data.dart';
import '../models/dialogue_save_exception.dart';
import '../providers/dialogue_resume_provider.dart';
import '../providers/save_store_provider.dart';

/// Asks the player whether to resume the dialogue found in the save slot.
class ContinueRoute extends HookConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saveAsync = ref.watch(dialogueResumeProvider);
    final isNavigating = useState(false);
    final autoStartScheduled = useRef(false);

    Future<void> startFromBeginning({bool discardSave = true}) async {
      if (isNavigating.value) {
        return;
      }
      isNavigating.value = true;
      if (discardSave) {
        final store = ref.read(saveStoreWithPrefsProvider).value;
        if (store != null) {
          try {
            await store.clear();
          } on DialogueSaveException {
            // Starting over is still better than being stuck on a bad save.
          }
        }
      }
      if (!context.mounted) {
        return;
      }
      context.replace('/dialogue');
    }

    void continueDialogue() {
      if (isNavigating.value) {
        return;
      }
      isNavigating.value = true;
      // The dialogue route reads the save from storage so that reloading the
      // page (or opening a deep link) can still resume it.
      context.go('/dialogue?resume=1');
    }

    void retry() {
      autoStartScheduled.value = false;
      ref.invalidate(saveStoreWithPrefsProvider);
      ref.invalidate(dialogueResumeProvider);
    }

    return Scaffold(
      body: saveAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _MessagePage(
          title: loca.routeContinueCouldNotLoadSavedDialogue,
          message: error is DialogueSaveException ? error.message : '$error',
          actions: [
            OutlinedButton(
              autofocus: true,
              onPressed: retry,
              child: Text(loca.routeContinueRetryLoading),
            ),
            OutlinedButton(
              onPressed: () => startFromBeginning(),
              child: Text(loca.routeContinueStartOver),
            ),
          ],
        ),
        data: (save) {
          if (save == null) {
            // Nothing to continue: skip the prompt and start a new dialogue.
            if (!autoStartScheduled.value) {
              autoStartScheduled.value = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  unawaited(startFromBeginning(discardSave: false));
                }
              });
            }
            return const Center(child: CircularProgressIndicator());
          }

          return _ContinuePrompt(
            save: save,
            onContinue: continueDialogue,
            onStartFromBeginning: () => startFromBeginning(),
          );
        },
      ),
    );
  }
}

class _ContinuePrompt extends StatelessWidget {
  const new({
    required this.save,
    required this.onContinue,
    required this.onStartFromBeginning,
  });

  final DialogueSaveData save;
  final VoidCallback onContinue;
  final VoidCallback onStartFromBeginning;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final headingTheme = textTheme.headlineSmall;
    final headingStyle = headingTheme?.copyWith(
      fontSize: (headingTheme.fontSize ?? 24) * 0.85,
    );
    return Center(
      child: SingleChildScrollView(
        padding: const .all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .center,
            children: [
              Text(
                loca.routeContinueContinueFromWhereYouLeft,
                style: headingStyle,
                textAlign: .center,
              ),
              const SizedBox(height: 16),
              Text(
                save.welcomeBackMessage,
                style: textTheme.bodyLarge,
                textAlign: .center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                autofocus: true,
                onPressed: onContinue,
                icon: const Icon(Icons.play_arrow),
                label: Text(loca.routeContinueContinue),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onStartFromBeginning,
                label: Text(loca.routeContinueStartOver),
                icon: const Icon(Icons.restart_alt),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessagePage extends StatelessWidget {
  const new({
    required this.title,
    required this.message,
    required this.actions,
  });

  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const .all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            children: [
              Text(
                title,
                style: textTheme.headlineSmall,
                textAlign: .center,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: textTheme.bodyMedium,
                textAlign: .center,
              ),
              const SizedBox(height: 24),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                actions[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

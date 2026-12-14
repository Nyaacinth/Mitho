import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/jenny_configs.dart';
import '../configurable_constants/loca.dart';
import '../models/dialogue_save_data/dialogue_save_data.dart';
import '../models/dialogue_save_data/dialogue_save_exception.dart';
import '../models/dialogue_save_data/dialogue_save_store.dart';
import '../utils/dialogue_markup/dialogue_markup_renderer.dart';
import '../utils/embed_builders.dart';
import '../widgets/dialogue_page.dart';

class DialogueRoute extends ConsumerWidget {
  const new({super.key, this.resume = false});

  /// Whether to load the save slot and resume it.
  final bool resume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (resume) {
      return ref
          .watch(dialogueResumeProvider)
          .when(
            data: (save) =>
                save == null ? const _ResumeFallback() : _dialoguePage(context, ref, save),
            loading: () => const _SaveStoreLoadingPage(),
            error: (error, stackTrace) => _SaveStoreErrorPage(
              title: loca.routeContinueCouldNotLoadSavedDialogue,
              error: error,
              onRetry: () => ref.invalidate(saveStoreWithPrefsProvider),
              onStartOver: () async {
                final store = ref.read(saveStoreWithPrefsProvider).value;
                if (store != null) {
                  try {
                    await store.clear();
                  } on DialogueSaveException {
                    // Starting over is still better than being stuck on a bad
                    // save.
                  }
                }
                if (context.mounted) {
                  context.replace('/dialogue');
                }
              },
            ),
          );
    }
    return _dialoguePage(context, ref, null);
  }

  Widget _dialoguePage(
    BuildContext context,
    WidgetRef ref,
    DialogueSaveData? resumeFrom,
  ) {
    return ref
        .watch(saveStoreWithPrefsProvider)
        .when(
          data: (_) => DialoguePage(
            yarnHeaderPath: jennyConfigs.yarnHeaderPath,
            yarnSourcePaths: jennyConfigs.yarnSourcePaths,
            entryNode: jennyConfigs.entryNode,
            resumeFrom: resumeFrom,
            titleOverride: loca.routeDialogueTitleOverride,
            markupRenderer: DialogueMarkupRenderer(embedBuilders: embedBuilders),
            configureProject: (project, controller) {
              // Resolve the store when the command runs. A running dialogue
              // otherwise keeps the store instance captured when this widget
              // was last built, even after the provider is invalidated.
              Future<DialogueSaveStore> currentStore() =>
                  ref.read(saveStoreWithPrefsProvider.future);

              // Saves have per-node granularity: Jenny can only resume a node
              // from its first line, so scripts must only call this command on
              // the first line of a node.
              //
              // Scripts shall not call this command while visiting a node and
              // relying on the call stack to pop the node and go back to call
              // site, as call stack is not saved to save data, which cannot be
              // implemented due to runtime implementations.
              project.commands.addCommand1<String>('save', (
                welcomeBackMessage,
              ) async {
                if (controller.isDisposed) {
                  return;
                }
                final nodeTitle = controller.currentNodeTitle;
                if (nodeTitle == null) {
                  throw StateError(
                    '<<save>> can only be called while a node is running.',
                  );
                }
                final store = await currentStore();
                if (controller.isDisposed) {
                  return;
                }
                return store.save(
                  DialogueSaveData(
                    variables: Map<String, Object?>.from(
                      project.variables.variables,
                    ),
                    nodeTitle: nodeTitle,
                    welcomeBackMessage: welcomeBackMessage,
                  ),
                );
              });

              // Clears existing save data
              // You might not know that save slot is not automatically cleared
              // when dialogue ends, which is meant to give flexibility to
              // dialogue author. If you actually want to clear the save data,
              // please call <<clearsave>> at the end of your story.
              project.commands.addCommand0('clearsave', () async {
                if (controller.isDisposed) {
                  return;
                }
                final store = await currentStore();
                if (controller.isDisposed) {
                  return;
                }
                return store.clear();
              });
            },
          ),
          loading: () => const _SaveStoreLoadingPage(),
          error: (error, stackTrace) => _SaveStoreErrorPage(
            title: loca.routeDialogueCouldNotOpenSaveStorage,
            error: error,
            onRetry: () => ref.invalidate(saveStoreWithPrefsProvider),
          ),
        );
  }
}

/// To make sure a browser reload or a deep link can still resume the dialogue.
final dialogueResumeProvider = FutureProvider<DialogueSaveData?>(
  isAutoDispose: true,
  (ref) async {
    final store = await ref.watch(saveStoreWithPrefsProvider.future);
    return store.load();
  },
);

/// Drops the stale `?resume=1` flag when the save slot is empty.
class _ResumeFallback extends StatefulWidget {
  const new();

  @override
  State<_ResumeFallback> createState() => _ResumeFallbackState();
}

class _ResumeFallbackState extends State<_ResumeFallback> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.replace('/dialogue');
      }
    });
  }

  @override
  Widget build(BuildContext context) => const _SaveStoreLoadingPage();
}

class _SaveStoreLoadingPage extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

class _SaveStoreErrorPage extends StatelessWidget {
  const new({
    required this.title,
    required this.error,
    required this.onRetry,
    this.onStartOver,
  });

  final String title;
  final Object error;
  final VoidCallback onRetry;

  /// Offered when the error came from a save that cannot be resumed.
  final VoidCallback? onStartOver;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisSize: .min,
            children: [
              Text(
                title,
                style: textTheme.titleMedium,
                textAlign: .center,
              ),
              const SizedBox(height: 8),
              SelectableText(
                '$error',
                textAlign: .center,
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(loca.routeDialogueRetry),
              ),
              if (onStartOver != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: onStartOver,
                  icon: const Icon(Icons.restart_alt),
                  label: Text(loca.routeContinueStartOver),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

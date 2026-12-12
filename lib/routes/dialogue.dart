import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mitho/models/localization_texts_provider.dart';

import '../models/dialogue_save_data/dialogue_save_data.dart';
import '../models/dialogue_save_data/dialogue_save_store.dart';
import '../utils/embed_builders.dart';
import '../utils/markup/dialogue_markup_renderer.dart';
import '../widgets/dialogue_page.dart';

/// To make sure a browser reload or a deep link can still resume the dialogue.
final dialogueResumeProvider = FutureProvider<DialogueSaveData?>(
  isAutoDispose: true,
  (ref) async {
    final store = await ref.watch(saveStoreWithPrefsProvider.future);
    return store.load();
  },
);

class Dialogue extends ConsumerWidget {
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
              error: error,
              onRetry: () => ref.invalidate(saveStoreWithPrefsProvider),
              onStartOver: () => context.replace('/dialogue'),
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
            yarnHeaderPath: 'assets/dialogue/@header.yarn',
            yarnSourcePaths: ['assets/dialogue/@main.yarn'],
            entryNode: 'Start',
            resumeFrom: resumeFrom,
            markupRenderer: DialogueMarkupRenderer(embedBuilders: embedBuilders),
            configureProject: (project, controller) {
              // Resolve the store when the command runs. A running dialogue
              // otherwise keeps the store instance captured when this widget
              // was last built, even after the provider is invalidated.
              Future<DialogueSaveStore> currentStore() =>
                  ref.read(saveStoreWithPrefsProvider.future);

              // Saves have per-node granularity: Jenny can only resume a node from
              // its first line, so scripts must only call this command on the first
              // line of a node.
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
            error: error,
            onRetry: () => ref.invalidate(saveStoreWithPrefsProvider),
          ),
        );
  }
}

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
  const new({required this.error, required this.onRetry, this.onStartOver});

  final Object error;
  final VoidCallback onRetry;

  /// Offered when the error came from a save that cannot be resumed.
  final VoidCallback? onStartOver;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Consumer(
                builder: (context, ref, child) {
                  final t = ref.watch(localizationTextsProvider);
                  return Text(
                    t.value?.widgetDialogueCouldNotOpenSaveStorage ??
                        'Could not open save storage.',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  );
                },
              ),
              const SizedBox(height: 8),
              SelectableText(
                '$error',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Consumer(
                  builder: (context, ref, child) {
                    final t = ref.watch(localizationTextsProvider);
                    return Text(t.value?.widgetDialogueRetry ?? 'Retry');
                  },
                ),
              ),
              if (onStartOver != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: onStartOver,
                  icon: const Icon(Icons.restart_alt),
                  label: Consumer(
                    builder: (context, ref, child) {
                      final t = ref.watch(localizationTextsProvider);
                      return Text(
                        t.value?.widgetContinueStartOver ?? 'Start Over',
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

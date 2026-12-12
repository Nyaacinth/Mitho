import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mitho/models/localization_texts_provider.dart';

import '../models/dialogue_save_data/dialogue_save_data.dart';
import '../models/dialogue_save_data/dialogue_save_store.dart';
import '../utils/embed_builders.dart';
import '../utils/markup/dialogue_markup_renderer.dart';
import '../widgets/dialogue_page.dart';

class Dialogue extends ConsumerWidget {
  const new({super.key, this.resumeFrom});

  /// Saved dialogue to show instead of starting from the first node.
  final DialogueSaveData? resumeFrom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(saveStoreWithPrefsProvider)
        .when(
          data: (store) => DialoguePage(
            yarnHeaderPath: 'assets/dialogue/@header.yarn',
            yarnSourcePaths: ['assets/dialogue/@main.yarn'],
            entryNode: 'Start',
            resumeFrom: resumeFrom,
            markupRenderer: DialogueMarkupRenderer(embedBuilders: embedBuilders),
            configureProject: (project, controller) {
              // Saves have per-node granularity: Jenny can only resume a node from
              // its first line, so scripts must only call this command on the first
              // line of a node.
              project.commands.addCommand1<String>('save', (welcomeBackMessage) {
                final nodeTitle = controller.currentNodeTitle;
                if (nodeTitle == null) {
                  throw StateError(
                    '<<save>> can only be called while a node is running.',
                  );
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
              project.commands.addCommand0('clearsave', () {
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
  const new({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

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
            ],
          ),
        ),
      ),
    );
  }
}

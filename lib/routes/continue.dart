import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mitho/models/localization_texts_provider.dart';

import '../models/dialogue_save_data/dialogue_save_data.dart';
import '../models/dialogue_save_data/dialogue_save_exception.dart';
import '../models/dialogue_save_data/dialogue_save_store.dart';

/// Asks the player whether to resume the dialogue found in the save slot.
class ContinuePage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ContinuePage> createState() => _ContinuePageState();
}

class _ContinuePageState extends ConsumerState<ContinuePage> {
  late Future<DialogueSaveData?> _saveFuture;

  @override
  void initState() {
    super.initState();
    _saveFuture = _loadSave();
  }

  Future<DialogueSaveData?> _loadSave() async {
    final store = await ref.read(saveStoreWithPrefsProvider.future);
    return store.load();
  }

  void _retry() {
    ref.invalidate(saveStoreWithPrefsProvider);
    setState(() {
      _saveFuture = _loadSave();
    });
  }

  void _startFromBeginning() {
    context.go('/dialogue');
  }

  void _continue(DialogueSaveData save) {
    // The dialogue route resumes from the save passed as `extra`.
    context.go('/dialogue', extra: save);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<DialogueSaveData?>(
        future: _saveFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            final error = snapshot.error!;
            return Consumer(
              builder: (context, ref, child) {
                final t = ref.watch(localizationTextsProvider);
                return _MessagePage(
                  title:
                      t.value?.widgetContinueCouldNotLoadSavedDialogue ??
                      'Could not load saved dialogue',
                  message: error is DialogueSaveException ? error.message : '$error',
                  actions: [
                    OutlinedButton(
                      autofocus: true,
                      onPressed: _retry,
                      child: Text(t.value?.widgetContinueRetryLoading ?? 'Retry Loading'),
                    ),
                    OutlinedButton(
                      onPressed: _startFromBeginning,
                      child: Text(t.value?.widgetContinueStartOver ?? 'Start Over'),
                    ),
                  ],
                );
              },
            );
          }

          final save = snapshot.data;
          if (save == null) {
            // Nothing to continue: skip the prompt and start a new dialogue.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _startFromBeginning();
              }
            });
            return const Center(child: CircularProgressIndicator());
          }

          return _ContinuePrompt(
            save: save,
            onContinue: () => _continue(save),
            onStartFromBeginning: _startFromBeginning,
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
    return Center(
      child: SingleChildScrollView(
        padding: const .all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .center,
            children: [
              Consumer(
                builder: (context, ref, child) {
                  final t = ref.watch(localizationTextsProvider);
                  return Text(
                    t.value?.widgetContinueContinueFromWhereYouLeft ??
                        'Continue from where you left?',
                    style: textTheme.headlineSmall,
                    textScaler: .linear(0.85),
                    textAlign: .center,
                  );
                },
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
                label: Consumer(
                  builder: (context, ref, child) {
                    final t = ref.watch(localizationTextsProvider);
                    return Text(t.value?.widgetContinueContinue ?? 'Continue');
                  },
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onStartFromBeginning,
                label: Consumer(
                  builder: (context, ref, child) {
                    final t = ref.watch(localizationTextsProvider);
                    return Text(t.value?.widgetContinueStartOver ?? 'Start Over');
                  },
                ),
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
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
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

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
  DialogueSaveStore? _store;
  int _loadGeneration = 0;
  bool _autoStartScheduled = false;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    _saveFuture = _loadSave();
  }

  Future<DialogueSaveData?> _loadSave() async {
    final generation = ++_loadGeneration;
    final store = await ref.read(saveStoreWithPrefsProvider.future);
    // A slow load must not overwrite the store captured by a newer retry.
    if (generation == _loadGeneration) {
      _store = store;
    }
    return store.load();
  }

  void _retry() {
    ref.invalidate(saveStoreWithPrefsProvider);
    setState(() {
      _autoStartScheduled = false;
      _saveFuture = _loadSave();
    });
  }

  Future<void> _startFromBeginning({bool discardSave = true}) async {
    if (_isNavigating) {
      return;
    }
    _isNavigating = true;
    final store = _store;
    if (discardSave && store != null) {
      try {
        await store.clear();
      } on DialogueSaveException {
        // Starting over is still better than being stuck on a bad save.
      }
    }
    if (!mounted) {
      return;
    }
    context.replace('/dialogue');
  }

  void _continue() {
    if (_isNavigating) {
      return;
    }
    _isNavigating = true;
    // The dialogue route reads the save from storage so that reloading the
    // page (or opening a deep link) can still resume it.
    context.go('/dialogue?resume=1');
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
                      onPressed: () => _startFromBeginning(),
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
            if (!_autoStartScheduled) {
              _autoStartScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _startFromBeginning(discardSave: false);
                }
              });
            }
            return const Center(child: CircularProgressIndicator());
          }

          return _ContinuePrompt(
            save: save,
            onContinue: _continue,
            onStartFromBeginning: () => _startFromBeginning(),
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
              Consumer(
                builder: (context, ref, child) {
                  final t = ref.watch(localizationTextsProvider);
                  return Text(
                    t.value?.widgetContinueContinueFromWhereYouLeft ??
                        'Continue from where you left?',
                    style: headingStyle,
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

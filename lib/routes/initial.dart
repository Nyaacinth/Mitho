import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../models/localization_texts_provider.dart';

class InitialRoute extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = TextTheme.of(context);
    final t = ref.watch(localizationTextsProvider);
    final topicTitle = t.value?.routeInitialTopicTitle;
    return Scaffold(
      body: Center(
        child: switch (topicTitle) {
          null => IconButton.outlined(
            autofocus: true,
            padding: .all(16),
            iconSize: 48,
            onPressed: () => context.go('/continue'),
            tooltip: t.value?.routeInitialStartPlaying ?? 'Start Playing',
            icon: const Icon(Icons.arrow_forward),
          ),
          _ => Column(
            mainAxisSize: .min,
            crossAxisAlignment: .center,
            children: [
              Text(topicTitle, style: textTheme.headlineMedium),
              const SizedBox(height: 38),
              IconButton.outlined(
                autofocus: true,
                padding: .all(16),
                iconSize: 48,
                onPressed: () => context.go('/continue'),
                tooltip: t.value?.routeInitialStartPlaying ?? 'Start Playing',
                icon: const Icon(Icons.arrow_forward),
              ),
            ],
          ),
        },
      ),
    );
  }
}

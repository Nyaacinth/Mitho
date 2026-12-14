import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';

class InitialRoute extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final topicTitle = loca.routeInitialTopicTitle;
    return Scaffold(
      body: Center(
        child: switch (topicTitle) {
          null => IconButton.outlined(
            autofocus: true,
            padding: .all(16),
            iconSize: 48,
            onPressed: () => context.go('/continue'),
            tooltip: loca.routeInitialStartPlaying,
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
                tooltip: loca.routeInitialStartPlaying,
                icon: const Icon(Icons.arrow_forward),
              ),
            ],
          ),
        },
      ),
    );
  }
}

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';

class InitialRoute extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    return Scaffold(
      body: Center(
        child: FittedBox(
          child: Row(
            mainAxisSize: .min,
            crossAxisAlignment: .center,
            children: [
              Text(
                loca.routeInitialTopicTitle ?? loca.routeInitialStartPlaying,
                style: textTheme.headlineMedium,
              ),
              const SizedBox.square(dimension: 38),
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
        ),
      ),
    );
  }
}

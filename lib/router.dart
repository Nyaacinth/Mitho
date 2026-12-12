import 'package:go_router/go_router.dart';

import 'models/dialogue_save_data/dialogue_save_data.dart';
import 'routes/continue.dart';
import 'routes/dialogue.dart';

final router = GoRouter(
  // Ask for confirmation first when a save exists; ContinuePage starts the
  // dialogue immediately when there is nothing to resume.
  initialLocation: '/continue',
  routes: [
    GoRoute(
      path: '/dialogue',
      builder: (context, state) {
        final extra = state.extra;
        return Dialogue(
          resumeFrom: extra is DialogueSaveData ? extra : null,
        );
      },
    ),
    GoRoute(
      path: '/continue',
      builder: (context, state) => const ContinuePage(),
    ),
  ],
);

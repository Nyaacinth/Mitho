import 'package:go_router/go_router.dart';

import 'routes/continue.dart';
import 'routes/dialogue.dart';
import 'routes/initial.dart';

final router = GoRouter(
  initialLocation: '/',
  routerNeglect: true,
  routes: [
    GoRoute(path: '/', builder: (context, state) => const InitialRoute()),
    GoRoute(
      path: '/dialogue',
      builder: (context, state) {
        // Only signal, the save is always read from storage by the dialogue route.
        return DialogueRoute(resume: state.uri.queryParameters['resume'] == '1');
      },
    ),
    GoRoute(
      path: '/continue',
      builder: (context, state) => const ContinueRoute(),
    ),
  ],
);

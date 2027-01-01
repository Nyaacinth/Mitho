import 'package:go_router/go_router.dart';

import 'routes/continue.dart';
import 'routes/dialogue.dart';
import 'routes/initial.dart';

final router = GoRouter(
  initialLocation: '/',
  routerNeglect: true,
  routes: [
    GoRoute(path: '/', builder: (_, _) => const InitialRoute()),
    GoRoute(
      path: '/dialogue',
      builder: (_, state) =>
          // Only signal, the save is always read from storage by the dialogue route.
          DialogueRoute(resume: state.uri.queryParameters['resume'] == '1'),
    ),
    GoRoute(
      path: '/continue',
      builder: (_, _) => const ContinueRoute(),
    ),
  ],
);

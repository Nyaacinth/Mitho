import 'package:go_router/go_router.dart';

import 'routes/continue.dart';
import 'routes/dialogue.dart';

final router = GoRouter(
  initialLocation: '/continue',
  routerNeglect: true,
  routes: [
    GoRoute(path: '/', redirect: (_, _) => '/continue'),
    GoRoute(
      path: '/dialogue',
      builder: (context, state) {
        return Dialogue(resume: state.uri.queryParameters['resume'] == '1');
      },
    ),
    GoRoute(
      path: '/continue',
      builder: (context, state) => const ContinuePage(),
    ),
  ],
);

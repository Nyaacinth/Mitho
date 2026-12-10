import 'package:go_router/go_router.dart';

import 'routes/initial.dart';

final router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => Initial(),
    ),
  ],
);

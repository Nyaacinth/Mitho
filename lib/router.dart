import 'package:go_router/go_router.dart';

import './routes/home.dart';

final router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => Home(),
    ),
  ],
);

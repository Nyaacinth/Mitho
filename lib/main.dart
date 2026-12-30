import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mitho/theme.dart';

import 'router.dart';

void main() {
  runApp(const ProviderScope(child: MainApp()));
}

class const MainApp({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: appThemeDataLight,
      darkTheme: appThemeDataDark,
      themeMode: .system,
      routerConfig: router,
    );
  }
}

import 'package:material_ui/material_ui.dart';

abstract final class PaleThemeData {
  static final light = ThemeData.from(
    colorScheme: ColorScheme.fromSeed(
      brightness: .light,
      seedColor: Color(0xFFEAE4D1),
    ),
  );

  static final dark = ThemeData.from(
    colorScheme: ColorScheme.fromSeed(
      brightness: .dark,
      seedColor: Color(0xFFEAE4D1),
    ),
  );
}

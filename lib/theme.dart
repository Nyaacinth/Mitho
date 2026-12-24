import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

const appBorderWidth = 1.0;

const appFontFamily = 'IBM Plex Mono';
const appFontFamilyFallback = <String>['Noto Sans Mono CJK HK'];

BorderSide appBorderSide(Color color) => BorderSide(color: color, width: appBorderWidth);

final appThemeDataLight = _processTheme(
  FlexThemeData.light(
    scheme: FlexScheme.limeM3,
    fontFamily: appFontFamily,
    fontFamilyFallback: appFontFamilyFallback,
  ),
);

final appThemeDataDark = _processTheme(
  FlexThemeData.dark(
    scheme: FlexScheme.limeM3,
    fontFamily: appFontFamily,
    fontFamilyFallback: appFontFamilyFallback,
  ),
);

ThemeData _processTheme(ThemeData baseTheme) {
  final baseColorScheme = baseTheme.colorScheme;
  const borderRadius = BorderRadius.zero;

  BorderSide borderSide(Color color) => appBorderSide(color);

  RoundedRectangleBorder squareShape() {
    return const RoundedRectangleBorder(borderRadius: borderRadius);
  }

  RoundedRectangleBorder borderedShape(Color color) {
    return RoundedRectangleBorder(
      borderRadius: borderRadius,
      side: borderSide(color),
    );
  }

  WidgetStateProperty<BorderSide?> statefulBorder(Color enabledColor) {
    return WidgetStateProperty.resolveWith<BorderSide?>((states) {
      if (states.contains(WidgetState.disabled)) {
        return borderSide(baseColorScheme.onSurface.withValues(alpha: 0.38));
      }
      return borderSide(enabledColor);
    });
  }

  ButtonStyle buttonStyle(
    ButtonStyle? baseStyle,
    Color borderColor, {
    bool bordered = true,
  }) {
    final style = baseStyle ?? const ButtonStyle();
    return style.copyWith(
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        bordered ? borderedShape(borderColor) : squareShape(),
      ),
      side: bordered
          ? statefulBorder(borderColor)
          : const WidgetStatePropertyAll<BorderSide>(BorderSide.none),
    );
  }

  final menuStyle = (baseTheme.menuTheme.style ?? const MenuStyle()).copyWith(
    side: WidgetStatePropertyAll<BorderSide?>(borderSide(baseColorScheme.onSurface)),
    shape: WidgetStatePropertyAll<OutlinedBorder?>(borderedShape(baseColorScheme.onSurface)),
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(baseColorScheme.onSurface),
  );
  final focusedInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(baseColorScheme.primary),
  );
  final errorInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(baseColorScheme.error),
  );
  final focusedErrorInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(baseColorScheme.error),
  );
  final disabledInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(baseColorScheme.onSurface.withValues(alpha: 0.38)),
  );

  return baseTheme.copyWith(
    splashFactory: NoSplash.splashFactory,
    appBarTheme: baseTheme.appBarTheme.copyWith(
      shape: Border(bottom: borderSide(baseColorScheme.onSurface)),
    ),
    bottomSheetTheme: baseTheme.bottomSheetTheme.copyWith(
      shape: borderedShape(baseColorScheme.onSurface),
    ),
    cardTheme: baseTheme.cardTheme.copyWith(shape: borderedShape(baseColorScheme.onSurface)),
    chipTheme: baseTheme.chipTheme.copyWith(
      shape: borderedShape(baseColorScheme.onSurfaceVariant),
      side: borderSide(baseColorScheme.onSurfaceVariant),
    ),
    dialogTheme: baseTheme.dialogTheme.copyWith(shape: borderedShape(baseColorScheme.onSurface)),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: buttonStyle(baseTheme.elevatedButtonTheme.style, baseColorScheme.primary),
      variant: baseTheme.elevatedButtonTheme.variant,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: buttonStyle(baseTheme.filledButtonTheme.style, baseColorScheme.onPrimary),
      variant: baseTheme.filledButtonTheme.variant,
    ),
    floatingActionButtonTheme: baseTheme.floatingActionButtonTheme.copyWith(
      shape: borderedShape(baseColorScheme.onPrimaryContainer),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: buttonStyle(baseTheme.iconButtonTheme.style, baseColorScheme.onSurfaceVariant),
      variant: baseTheme.iconButtonTheme.variant,
    ),
    inputDecorationTheme: baseTheme.inputDecorationTheme.copyWith(
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: focusedInputBorder,
      errorBorder: errorInputBorder,
      focusedErrorBorder: focusedErrorInputBorder,
      disabledBorder: disabledInputBorder,
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: buttonStyle(
        baseTheme.menuButtonTheme.style,
        baseColorScheme.onSurface,
        bordered: false,
      ),
    ),
    menuTheme: MenuThemeData(style: menuStyle, submenuIcon: baseTheme.menuTheme.submenuIcon),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttonStyle(baseTheme.outlinedButtonTheme.style, baseColorScheme.primary),
      variant: baseTheme.outlinedButtonTheme.variant,
    ),
    popupMenuTheme: baseTheme.popupMenuTheme.copyWith(
      shape: borderedShape(baseColorScheme.onSurface),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: (baseTheme.segmentedButtonTheme.style ?? const ButtonStyle()).copyWith(
        shape: WidgetStatePropertyAll<OutlinedBorder>(squareShape()),
        side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return borderSide(baseColorScheme.onSurface.withValues(alpha: 0.38));
          }
          if (states.contains(WidgetState.selected)) {
            return borderSide(baseColorScheme.onSecondaryContainer);
          }
          return borderSide(baseColorScheme.onSurface);
        }),
      ),
      selectedIcon: baseTheme.segmentedButtonTheme.selectedIcon,
    ),
    snackBarTheme: baseTheme.snackBarTheme.copyWith(
      shape: borderedShape(baseColorScheme.onInverseSurface),
    ),
    textButtonTheme: TextButtonThemeData(
      style: buttonStyle(baseTheme.textButtonTheme.style, baseColorScheme.primary),
      variant: baseTheme.textButtonTheme.variant,
    ),
  );
}

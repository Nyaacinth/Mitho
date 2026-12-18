import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';

const appBorderWidth = 1.0;

const appFontFamily = 'IBM Plex Mono';
const appFontFamilyFallback = <String>['Noto Sans Mono CJK HK'];

BorderSide appBorderSide(Color color) => BorderSide(color: color, width: appBorderWidth);

final appThemeDataLight = _processTheme(
  FlexThemeData.light(
    scheme: FlexScheme.dellGenoa,
    fontFamily: appFontFamily,
    fontFamilyFallback: appFontFamilyFallback,
  ),
);

final appThemeDataDark = _processTheme(
  FlexThemeData.dark(
    scheme: FlexScheme.dellGenoa,
    fontFamily: appFontFamily,
    fontFamilyFallback: appFontFamilyFallback,
  ),
);

ThemeData _processTheme(ThemeData base) {
  final colorScheme = base.colorScheme;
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
        return borderSide(colorScheme.onSurface.withValues(alpha: 0.38));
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

  final menuStyle = (base.menuTheme.style ?? const MenuStyle()).copyWith(
    side: WidgetStatePropertyAll<BorderSide?>(borderSide(colorScheme.onSurface)),
    shape: WidgetStatePropertyAll<OutlinedBorder?>(borderedShape(colorScheme.onSurface)),
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(colorScheme.onSurface),
  );
  final focusedInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(colorScheme.primary),
  );
  final errorInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(colorScheme.error),
  );
  final focusedErrorInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(colorScheme.error),
  );
  final disabledInputBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: borderSide(colorScheme.onSurface.withValues(alpha: 0.38)),
  );

  return base.copyWith(
    appBarTheme: base.appBarTheme.copyWith(
      shape: Border(bottom: borderSide(colorScheme.onSurface)),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(shape: borderedShape(colorScheme.onSurface)),
    cardTheme: base.cardTheme.copyWith(shape: borderedShape(colorScheme.onSurface)),
    chipTheme: base.chipTheme.copyWith(
      shape: borderedShape(colorScheme.onSurfaceVariant),
      side: borderSide(colorScheme.onSurfaceVariant),
    ),
    dialogTheme: base.dialogTheme.copyWith(shape: borderedShape(colorScheme.onSurface)),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: buttonStyle(base.elevatedButtonTheme.style, colorScheme.primary),
      variant: base.elevatedButtonTheme.variant,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: buttonStyle(base.filledButtonTheme.style, colorScheme.onPrimary),
      variant: base.filledButtonTheme.variant,
    ),
    floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
      shape: borderedShape(colorScheme.onPrimaryContainer),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: buttonStyle(base.iconButtonTheme.style, colorScheme.onSurfaceVariant),
      variant: base.iconButtonTheme.variant,
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: focusedInputBorder,
      errorBorder: errorInputBorder,
      focusedErrorBorder: focusedErrorInputBorder,
      disabledBorder: disabledInputBorder,
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: buttonStyle(base.menuButtonTheme.style, colorScheme.onSurface, bordered: false),
    ),
    menuTheme: MenuThemeData(style: menuStyle, submenuIcon: base.menuTheme.submenuIcon),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttonStyle(base.outlinedButtonTheme.style, colorScheme.primary),
      variant: base.outlinedButtonTheme.variant,
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(shape: borderedShape(colorScheme.onSurface)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: (base.segmentedButtonTheme.style ?? const ButtonStyle()).copyWith(
        shape: WidgetStatePropertyAll<OutlinedBorder>(squareShape()),
        side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return borderSide(colorScheme.onSurface.withValues(alpha: 0.38));
          }
          if (states.contains(WidgetState.selected)) {
            return borderSide(colorScheme.onSecondaryContainer);
          }
          return borderSide(colorScheme.onSurface);
        }),
      ),
      selectedIcon: base.segmentedButtonTheme.selectedIcon,
    ),
    snackBarTheme: base.snackBarTheme.copyWith(shape: borderedShape(colorScheme.onInverseSurface)),
    textButtonTheme: TextButtonThemeData(
      style: buttonStyle(base.textButtonTheme.style, colorScheme.primary),
      variant: base.textButtonTheme.variant,
    ),
  );
}

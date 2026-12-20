import 'package:material_ui/material_ui.dart';

import 'dialogue_markup.dart';

typedef DialogueEmbedWidgetBuilder = Widget Function(
  BuildContext context,
  DialogueZeroWidthNode node,
);

/// Turns a [DialogueContent] document into a single Flutter widget.
///
/// Text is rendered with [Text.rich], and tags are translated into [TextStyle]
/// changes. Unknown tags are ignored. Non-text zero-width tags are passed to
/// [embedBuilders] for message extension points (e.g. `[image key="..." /]`)
///
/// Supported tags:
/// - `[b]...[/b]`, `[i]...[/i]`, `[u]...[/u]`, `[s]...[/s]`
/// - `[color value="0xFFFF0000"]...[/color]`
/// - `[size value="large"]...[/size]` (supported values: `xsmall`/`xs`,
///   `small`/`s`, `normal`/`medium`/`m`, `large`/`l`, `xlarge`/`xl`)
/// - `[br/]`
class const DialogueMarkupRenderer({
  this.embedBuilders = const {},
}) {
  final Map<String, DialogueEmbedWidgetBuilder> embedBuilders;

  Widget build(
    BuildContext context,
    DialogueContent content, {
    TextStyle? style,
    TextAlign? textAlign,
  }) {
    final span = buildTextSpan(context, content, style: style);
    if (span == null) {
      return const SizedBox.shrink();
    }
    return Text.rich(span, textAlign: textAlign);
  }

  /// Builds the [InlineSpan] that [build] renders.
  ///
  /// Returns null when [content] would render nothing.
  ///
  /// When [forMeasurement] is true, embedded widgets are replaced with a
  /// single space. [TextPainter] cannot lay out a [WidgetSpan] without
  /// placeholder dimensions, so this variant is safe to use for measuring the
  /// text with a [TextPainter].
  InlineSpan? buildTextSpan(
    BuildContext context,
    DialogueContent content, {
    TextStyle? style,
    bool forMeasurement = false,
  }) {
    final baseStyle = style ?? DefaultTextStyle.of(context).style;

    if (content.isEmpty) {
      return null;
    }

    final isPlainText = content.nodes.every(
      (node) => node is DialogueTextNode && node.markup.isEmpty,
    );
    final spans = <InlineSpan>[];
    if (isPlainText) {
      final text = content.nodes.whereType<DialogueTextNode>().map((node) => node.text).join();
      spans.add(TextSpan(text: text, style: baseStyle));
    } else {
      for (final node in content.nodes) {
        switch (node) {
          case DialogueTextNode():
            spans.add(
              TextSpan(
                text: node.text,
                style: resolveStyle(node.markup, baseStyle),
              ),
            );
          case DialogueZeroWidthNode() when node.name.toLowerCase() == 'br':
            // handles line break tags [br/], which is not possible with plain yarn scripts
            spans.add(
              TextSpan(
                text: '\n',
                style: baseStyle,
              ),
            );
          case DialogueZeroWidthNode():
            // handles embed nodes
            final builder = embedBuilders[node.name.toLowerCase()];
            if (builder != null) {
              if (forMeasurement) {
                spans.add(TextSpan(text: 'Placeholder' * 3, style: baseStyle));
              } else {
                spans.add(
                  WidgetSpan(
                    alignment: .middle,
                    child: builder(context, node),
                  ),
                );
              }
            }
        }
      }
    }

    if (spans.isEmpty) {
      return null;
    }
    return TextSpan(style: baseStyle, children: spans);
  }

  /// Applies the supported tags from outer to inner.
  ///
  /// Supported tags are `b`, `i`, `u`, `s`, `color`, and `size`.
  ///
  /// Effects are resolved against [baseStyle], so an inner tag of the same kind
  /// replaces the outer one's effect.
  TextStyle resolveStyle(
    List<DialogueMarkupSpan> markup,
    TextStyle baseStyle,
  ) {
    var style = baseStyle;
    for (final span in markup) {
      style = _applyTag(span, style, baseStyle);
    }
    return style;
  }

  TextStyle _applyTag(
    DialogueMarkupSpan span,
    TextStyle style,
    TextStyle baseStyle,
  ) {
    switch (span.name.toLowerCase()) {
      case 'b':
        return style.copyWith(fontWeight: .bold);
      case 'i':
        return style.copyWith(fontStyle: .italic);
      case 'u':
        return style.copyWith(
          decoration: _addDecoration(style.decoration, .underline),
        );
      case 's':
        return style.copyWith(
          decoration: _addDecoration(
            style.decoration,
            .lineThrough,
          ),
        );
      case 'color':
        final color = _parseColor(_parameterValue(span.parameters));
        return color == null ? style : style.copyWith(color: color);
      case 'size':
        final scale = _parseSize(_parameterValue(span.parameters));
        if (scale == null) {
          return style;
        }
        // To let a nested [size] overrides the enclosing tag instead of
        // compounding with it.
        final fontSize = (baseStyle.fontSize ?? 14) * scale;
        return style.copyWith(fontSize: fontSize);
      default:
        return style;
    }
  }

  TextDecoration _addDecoration(
    TextDecoration? existing,
    TextDecoration decoration,
  ) {
    if (existing == null || existing == TextDecoration.none) {
      return decoration;
    }
    if (existing.contains(decoration)) {
      return existing;
    }
    return TextDecoration.combine(<TextDecoration>[existing, decoration]);
  }

  Object? _parameterValue(Map<String, Object?> parameters) {
    if (parameters.isEmpty) {
      return null;
    }
    if (parameters.containsKey('value')) {
      return parameters['value'];
    }
    if (parameters.containsKey('color')) {
      return parameters['color'];
    }
    if (parameters.containsKey('size')) {
      return parameters['size'];
    }
    if (parameters.length == 1) {
      final entry = parameters.entries.single;
      return entry.value == true ? entry.key : entry.value; // `[size big]` becomes {big: true}.
    }
    return parameters.values.first;
  }

  Color? _parseColor(Object? value) {
    if (value is int) {
      return value >= 0 && value <= 0xFFFFFFFF ? Color(value) : null;
    }
    if (value is num) {
      if (!value.isFinite) {
        return null;
      }
      final intValue = value.toInt();
      return intValue >= 0 && intValue <= 0xFFFFFFFF ? Color(intValue) : null;
    }
    if (value is! String) {
      return null;
    }

    var hex = value.trim();
    if (hex.startsWith('#')) {
      hex = hex.substring(1);
    } else if (hex.startsWith('0x') || hex.startsWith('0X')) {
      hex = hex.substring(2);
    }
    if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
      return null;
    }
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    if (hex.length != 8) {
      return null;
    }
    return Color(int.parse(hex, radix: 16));
  }

  double? _parseSize(Object? value) {
    if (value is! String) {
      return null;
    }
    final key = value
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
    return switch (key) {
      'xsmall' || 'xs' => 0.7,
      'small' || 's' => 0.85,
      'normal' || 'medium' || 'm' => 1.0,
      'large' || 'l' => 1.25,
      'xlarge' || 'xl' => 1.5,
      _ => null,
    };
  }
}

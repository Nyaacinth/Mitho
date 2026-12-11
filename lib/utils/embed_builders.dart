import 'package:material_ui/material_ui.dart';
import 'package:mitho/utils/markup/dialogue_markup_renderer.dart';

/// Currently supports:
///
/// `[image key:String maxW:num? maxH:num? /]`
final Map<String, DialogueEmbedWidgetBuilder> embedBuilders = {
  'image': (context, node) {
    final assetKey = node.parameters["key"];
    if (assetKey is! String) {
      return Container(
        width: 80,
        height: 80,
        alignment: .center,
        color: Colors.red,
        child: const Text(
          '?Key?',
          style: TextStyle(
            color: Colors.white,
            fontWeight: .w600,
            fontSize: 16.0,
          ),
        ),
      );
    }
    final maxWidth = node.parameters["maxW"];
    final maxHeight = node.parameters["maxH"];
    return Image.asset(
      assetKey,
      width: maxWidth is num ? maxWidth.toDouble() : null,
      height: maxHeight is num ? maxHeight.toDouble() : null,
      fit: .contain,
    );
  },
};

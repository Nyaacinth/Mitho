import 'package:material_ui/material_ui.dart';
import 'package:mitho/utils/markup/dialogue_markup_renderer.dart';

/// Currently supports:
///
/// `[image key:String width:num? height:num? alt:String? /]`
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
    final width = node.parameters["width"];
    final height = node.parameters["height"];
    final alt = node.parameters["alt"];
    return Image.asset(
      assetKey,
      width: width is num ? width.toDouble() : null,
      height: height is num ? height.toDouble() : null,
      fit: .contain,
      semanticLabel: alt is String ? alt : "an image without description, sorry",
    );
  },
};

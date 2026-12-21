import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';
import 'dialogue_markup.dart' show DialogueZeroWidthNode;
import 'dialogue_markup_renderer.dart';

/// Currently supports:
///
/// * `[image /]`
///
/// With only required params:
/// `[image key="assets/resources/images/example.jpg" /]`
///
/// With all possible params:
/// `[image key="assets/resources/images/example.jpg" width=120 height=80 alt="Description" /]`
///
/// Where: `key` is required and shall be a [String], `width` and `height` are
/// optional and shall be finite and non-negative [num], `alt` is optional and
/// shall be a [String]. Invalid `key` gives you an `ERR_KEY` placeholder during
/// rendering, missing assets gives you an `ERR_RES` placeholder. Invalid `width`,
/// `height` or `alt` would be ignored.
const Map<String, DialogueEmbedWidgetBuilder> defaultEmbedBuilders = {
  'image': _buildImageEmbed,
};

Widget _buildImageEmbed(BuildContext context, DialogueZeroWidthNode node) {
  final assetKey = node.parameters['key'];
  if (assetKey is! String) {
    return _imageEmbedErrorPlaceholder('ERR_KEY');
  }
  final width = node.parameters['width'];
  final height = node.parameters['height'];
  final alt = node.parameters['alt'];
  final imageWidth = (width is num && width.isFinite && width >= 0) ? width.toDouble() : null;
  final imageHeight = (height is num && height.isFinite && height >= 0) ? height.toDouble() : null;
  return Image.asset(
    assetKey,
    width: imageWidth,
    height: imageHeight,
    fit: .contain,
    errorBuilder: (context, error, stackTrace) => _imageEmbedErrorPlaceholder(
      'ERR_RES',
      width: imageWidth,
      height: imageHeight,
    ),
    semanticLabel: alt is String ? alt : loca.widgetDialogueChatViewImageWithoutDescription,
  );
}

Widget _imageEmbedErrorPlaceholder(String label, {double? width, double? height}) {
  return Container(
    width: width ?? 80,
    height: height ?? 80,
    alignment: .center,
    color: Colors.red,
    child: Text(
      label,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: .w600,
        fontSize: 16,
      ),
    ),
  );
}

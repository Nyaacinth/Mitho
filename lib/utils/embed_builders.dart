import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/localization_texts_provider.dart';
import 'dialogue_markup/dialogue_markup_renderer.dart';

/// Currently supports:
///
/// `[image key:String width:num? height:num? alt:String? /]`
final Map<String, DialogueEmbedWidgetBuilder> embedBuilders = {
  'image': (context, node) {
    final assetKey = node.parameters['key'];
    if (assetKey is! String) {
      return _imageEmbedErrorPlaceholder('ERR_KEY');
    }
    final width = node.parameters['width'];
    final height = node.parameters['height'];
    final alt = node.parameters['alt'];
    final imageWidth = (width is num && width.isFinite && width >= 0) ? width.toDouble() : null;
    final imageHeight = (height is num && height.isFinite && height >= 0)
        ? height.toDouble()
        : null;
    return Consumer(
      builder: (context, ref, child) {
        final t = ref.watch(localizationTextsProvider);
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
          semanticLabel: alt is String
              ? alt
              : t.value?.widgetDialogueChatViewImageWithoutDescription ??
                    'An image without a description.',
        );
      },
    );
  },
};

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
        fontSize: 16.0,
      ),
    ),
  );
}

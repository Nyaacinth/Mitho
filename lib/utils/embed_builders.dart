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
      return Container(
        width: 80,
        height: 80,
        alignment: .center,
        color: Colors.red,
        child: const Text(
          'ERR_KEY',
          style: TextStyle(
            color: Colors.white,
            fontWeight: .w600,
            fontSize: 16.0,
          ),
        ),
      );
    }
    final width = node.parameters['width'];
    final height = node.parameters['height'];
    final alt = node.parameters['alt'];
    return Consumer(
      builder: (context, ref, child) {
        final t = ref.watch(localizationTextsProvider);
        return Image.asset(
          assetKey,
          width: (width is num && width.isFinite && !width.isNaN && width >= 0)
              ? width.toDouble()
              : null,
          height: (height is num && height.isFinite && !height.isNaN && height >= 0)
              ? height.toDouble()
              : null,
          fit: .contain,
          semanticLabel: alt is String
              ? alt
              : t.value?.widgetDialogueChatViewImageWithoutDescription ??
                    'An image without a description.',
        );
      },
    );
  },
};

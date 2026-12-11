import 'package:material_ui/material_ui.dart';

import '../utils/embed_builders.dart';
import '../utils/markup/dialogue_markup_renderer.dart';
import '../widgets/dialogue_page.dart';

class Initial extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return DialoguePage(
      yarnHeaderPath: 'assets/dialogue/@header.yarn',
      yarnSourcePaths: ['assets/dialogue/@main.yarn'],
      entryNode: 'Start',
      markupRenderer: DialogueMarkupRenderer(embedBuilders: embedBuilders),
      configureProject: (project, controller) {},
    );
  }
}

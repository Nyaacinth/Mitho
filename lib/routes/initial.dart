import 'package:material_ui/material_ui.dart';

import '../widgets/dialogue_page.dart';

class Initial extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const DialoguePage(
      yarnHeaderPath: 'assets/dialogue/_header.yarn',
      yarnSourcePaths: ['assets/dialogue/demo.yarn'],
      entryNode: 'Start',
    );
  }
}

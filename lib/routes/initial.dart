import 'package:material_ui/material_ui.dart';

import '../widgets/dialogue_page.dart';

class Initial extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const DialoguePage(
      yarnHeaderPath: 'assets/dialogue/@header.yarn',
      yarnSourcePaths: ['assets/dialogue/@main.yarn'],
      entryNode: 'Start',
    );
  }
}

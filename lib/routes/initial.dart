import 'package:material_ui/material_ui.dart';

import '../widgets/dialogue_page.dart';

class Initial extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const DialoguePage(
      headerPath: 'assets/dialogue/_header.yarn',
      assetPaths: ['assets/dialogue/demo.yarn'],
      startNode: 'Start',
    );
  }
}

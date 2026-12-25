import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';
import '../utils/show_app_licenses.dart';

class InitialRoute extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: FittedBox(
                child: Padding(
                  padding: const .all(16.0),
                  child: Row(
                    mainAxisSize: .min,
                    crossAxisAlignment: .center,
                    children: [
                      Text(
                        loca.routeInitialTopicTitle ?? loca.routeInitialStartPlaying,
                        style: textTheme.headlineMedium,
                      ),
                      const SizedBox.square(dimension: 38),
                      IconButton.outlined(
                        autofocus: true,
                        padding: .all(16),
                        iconSize: 48,
                        onPressed: () => context.go('/continue'),
                        tooltip: loca.routeInitialStartPlaying,
                        icon: const Icon(Icons.arrow_forward),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: .bottomEnd,
              child: FittedBox(
                child: Padding(
                  padding: const .all(16.0),
                  child: IconButton.outlined(
                    onPressed: () => showAppLicenses(
                      context: context,
                      applicationName: loca.widgetLicensePageApplicationName,
                    ),
                    tooltip: loca.routeInitialShowLicenses,
                    icon: const Icon(Icons.info_outline),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

void showAppLicenses({
  required BuildContext context,
  String? applicationName,
  String? applicationVersion,
  Widget? applicationIcon,
  String? applicationLegalese,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Theme(
        data: switch (Theme.brightnessOf(context)) {
          .light => ThemeData.light(),
          .dark => ThemeData.dark(),
        },
        child: LicensePage(
          applicationName: applicationName,
          applicationVersion: applicationVersion,
          applicationIcon: applicationIcon,
          applicationLegalese: applicationLegalese,
        ),
      ),
    ),
  );
}

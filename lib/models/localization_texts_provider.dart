import 'dart:convert' show jsonDecode;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/asset_paths.dart';

/// Localization load failures are silent. If you as an author see the default
/// English UI after an edit, go check your file and compare it with the class
/// [LocalizationTexts] as the file is probably invalid.
final localizationTextsProvider = FutureProvider<LocalizationTexts>(
  isAutoDispose: false,
  (ref) async {
    final jsonStr = await rootBundle.loadString(assetPaths.locatext);
    return LocalizationTexts.fromJson(jsonDecode(jsonStr));
  },
);

class const LocalizationTexts({
  required final String? routeInitialTopicTitle,
  required final String routeInitialStartPlaying,
  required final String routeContinueCouldNotLoadSavedDialogue,
  required final String routeContinueRetryLoading,
  required final String routeContinueStartOver,
  required final String routeContinueContinueFromWhereYouLeft,
  required final String routeContinueContinue,
  required final String routeDialogueCouldNotOpenSaveStorage,
  required final String routeDialogueRetry,
  required final String? routeDialogueTitleOverride,
  required final String widgetDialogueChatViewTheDialogueIsStarting,
  required final String widgetDialogueChatViewChoose,
  required final String widgetDialogueChatViewContinue,
  required final String widgetDialogueChatViewTheEnd,
  required final String widgetDialogueChatViewReplay,
  required final String widgetDialogueChatViewDialogueError,
  required final String widgetDialogueChatViewImageWithoutDescription,
  required final String widgetDialoguePageNoTitle,
  required final String widgetDialoguePageRestartDialogue,
  required final String widgetDialoguePageCouldNotLoadTheYarnScript,
  required final String widgetDialoguePageRetry,
}) {
  factory fromJson(Map<String, dynamic> json) {
    return .new(
      routeInitialTopicTitle: json['routeInitialTopicTitle'] as String?,
      routeInitialStartPlaying: json['routeInitialStartPlaying'] as String,
      routeContinueCouldNotLoadSavedDialogue:
          json['routeContinueCouldNotLoadSavedDialogue'] as String,
      routeContinueRetryLoading: json['routeContinueRetryLoading'] as String,
      routeContinueStartOver: json['routeContinueStartOver'] as String,
      routeContinueContinueFromWhereYouLeft:
          json['routeContinueContinueFromWhereYouLeft'] as String,
      routeContinueContinue: json['routeContinueContinue'] as String,
      routeDialogueCouldNotOpenSaveStorage: json['routeDialogueCouldNotOpenSaveStorage'] as String,
      routeDialogueRetry: json['routeDialogueRetry'] as String,
      routeDialogueTitleOverride: json['routeDialogueTitleOverride'] as String?,
      widgetDialogueChatViewTheDialogueIsStarting:
          json['widgetDialogueChatViewTheDialogueIsStarting'] as String,
      widgetDialogueChatViewChoose: json['widgetDialogueChatViewChoose'] as String,
      widgetDialogueChatViewContinue: json['widgetDialogueChatViewContinue'] as String,
      widgetDialogueChatViewTheEnd: json['widgetDialogueChatViewTheEnd'] as String,
      widgetDialogueChatViewReplay: json['widgetDialogueChatViewReplay'] as String,
      widgetDialogueChatViewDialogueError: json['widgetDialogueChatViewDialogueError'] as String,
      widgetDialogueChatViewImageWithoutDescription:
          json['widgetDialogueChatViewImageWithoutDescription'] as String,
      widgetDialoguePageNoTitle: json['widgetDialoguePageNoTitle'] as String,
      widgetDialoguePageRestartDialogue: json['widgetDialoguePageRestartDialogue'] as String,
      widgetDialoguePageCouldNotLoadTheYarnScript:
          json['widgetDialoguePageCouldNotLoadTheYarnScript'] as String,
      widgetDialoguePageRetry: json['widgetDialoguePageRetry'] as String,
    );
  }
}

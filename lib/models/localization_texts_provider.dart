import 'dart:convert' show jsonDecode;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Localization load failures are silent. If you as an author see the default
/// English UI after an edit, go check your file and compare it with the class
/// [LocalizationTexts] as the file is probably invalid.
final localizationTextsProvider = FutureProvider<LocalizationTexts>(
  isAutoDispose: false,
  (ref) async {
    final jsonStr = await rootBundle.loadString('assets/resources/data/locatext.json');
    return LocalizationTexts.fromJson(jsonDecode(jsonStr));
  },
);

class const LocalizationTexts({
  required final String widgetInitialStartPlaying,
  required final String widgetContinueCouldNotLoadSavedDialogue,
  required final String widgetContinueRetryLoading,
  required final String widgetContinueStartOver,
  required final String widgetContinueContinueFromWhereYouLeft,
  required final String widgetContinueContinue,
  required final String widgetDialogueCouldNotOpenSaveStorage,
  required final String widgetDialogueRetry,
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
      widgetInitialStartPlaying: json['widgetInitialStartPlaying'] as String,
      widgetContinueCouldNotLoadSavedDialogue:
          json['widgetContinueCouldNotLoadSavedDialogue'] as String,
      widgetContinueRetryLoading: json['widgetContinueRetryLoading'] as String,
      widgetContinueStartOver: json['widgetContinueStartOver'] as String,
      widgetContinueContinueFromWhereYouLeft:
          json['widgetContinueContinueFromWhereYouLeft'] as String,
      widgetContinueContinue: json['widgetContinueContinue'] as String,
      widgetDialogueCouldNotOpenSaveStorage:
          json['widgetDialogueCouldNotOpenSaveStorage'] as String,
      widgetDialogueRetry: json['widgetDialogueRetry'] as String,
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

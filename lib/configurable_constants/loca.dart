const loca = LocalizationTexts(
  routeInitialTopicTitle: '!?猫猫?!',
  routeInitialStartPlaying: '开始喵',
  routeInitialShowLicenses: '查看许可证',
  routeContinueCouldNotLoadSavedDialogue: '无法加载存档',
  routeContinueRetryLoading: '重试加载',
  routeContinueStartOver: '从头开始',
  routeContinueContinueFromWhereYouLeft: '从离开的地方继续',
  routeContinueContinue: '继续',
  routeDialogueCouldNotOpenSaveStorage: '无法打开存储空间',
  routeDialogueRetry: '重试',
  routeDialogueTitleOverride: null,
  widgetDialogueChatViewTheDialogueIsStarting: '正在开始...',
  widgetDialogueChatViewChoose: '选择...',
  widgetDialogueChatViewContinue: '继续',
  widgetDialogueChatViewTheEnd: '抵达了一个结局',
  widgetDialogueChatViewReplay: '再次游玩',
  widgetDialogueChatViewDialogueError: '对话错误',
  widgetDialogueChatViewImageWithoutDescription: '一张没有描述的图片',
  widgetDialoguePageNoTitle: ' ',
  widgetDialoguePageRestartDialogue: '重启对话',
  widgetDialoguePageCouldNotLoadTheYarnScript: 'Yarn 脚本无法载入',
  widgetDialoguePageRetry: '重试',
  widgetLicensePageApplicationName: 'Interactive Novel',
);

class const LocalizationTexts({
  /// Default is `null`.
  required final String? routeInitialTopicTitle,

  /// Default is `'Start Playing'`.
  required final String routeInitialStartPlaying,

  /// Default is `'Show Licenses'`
  required final String routeInitialShowLicenses,

  /// Default is `'Could not load saved dialogue'`.
  required final String routeContinueCouldNotLoadSavedDialogue,

  /// Default is `'Retry Loading'`.
  required final String routeContinueRetryLoading,

  /// Default is `'Start Over'`.
  required final String routeContinueStartOver,

  /// Default is `'Continue from where you left?'`.
  required final String routeContinueContinueFromWhereYouLeft,

  /// Default is `'Continue'`.
  required final String routeContinueContinue,

  /// Default is `'Could not open save storage.'`.
  required final String routeDialogueCouldNotOpenSaveStorage,

  /// Default is `'Retry'`.
  required final String routeDialogueRetry,

  /// Default is `null`.
  required final String? routeDialogueTitleOverride,

  /// Default is `'Starting...'`.
  required final String widgetDialogueChatViewTheDialogueIsStarting,

  /// Default is `'Choose...'`.
  required final String widgetDialogueChatViewChoose,

  /// Default is `'Continue'`.
  required final String widgetDialogueChatViewContinue,

  /// Default is `'The end.'`.
  required final String widgetDialogueChatViewTheEnd,

  /// Default is `'Replay'`.
  required final String widgetDialogueChatViewReplay,

  /// Default is `'Dialogue error'`.
  required final String widgetDialogueChatViewDialogueError,

  /// Default is `'An image without a description.'`.
  required final String widgetDialogueChatViewImageWithoutDescription,

  /// Default is `'<No Title>'`.
  required final String widgetDialoguePageNoTitle,

  /// Default is `'Restart Dialogue'`.
  required final String widgetDialoguePageRestartDialogue,

  /// Default is `'Could not load the yarn script.'`.
  required final String widgetDialoguePageCouldNotLoadTheYarnScript,

  /// Default is `'Retry'`.
  required final String widgetDialoguePageRetry,

  /// Default is `'Interactive Novel'`
  required final String widgetLicensePageApplicationName,
});

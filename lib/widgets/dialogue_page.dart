import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';
import '../controllers/dialogue_controller.dart';
import '../models/dialogue_save_data.dart';
import '../utils/dialogue_markup_renderer.dart';
import '../utils/dialogue_page_session.dart';
import '../utils/dialogue_script_loader.dart';
import 'dialogue_chat_view.dart';

/// Loads `__Jenny_Header`, with one or more `.yarn` assets and displays them
/// with [DialogueChatView].
///
/// - Notes on ctor param [key]
///
/// Please do swap widget key along with props updates due to internal
/// implementation limitations. Otherwise most non-primitive props are ignored
/// during update because their identity is possibly unstable and state reset is
/// less tolerable than outdated props.
///
/// - Notes on ctor param [yarnSourcePaths]
///
/// Please do split scripts, don't just load one single over-sized script
/// because that will block main thread (`compute()` cannot help). That can go
/// to a point where OS would ask the user to kill the app or straight kill the
/// app for the user.
///
/// - Notes on ctor param [configureProject]
///
/// Users **Shall NOT** register impure functions with [YarnProject.functions],
/// especially those writes to external environment (compared to dialogue).
/// Because each function in function storage is captured while setting up
/// project, there's no way to prevent them from running after
/// [DialogueController] disposal. Failing to comply with this will result in
/// unintended mutations or OS interactions.
///
/// However, commands can have side effects as you wish, but should always check
/// [DialogueController.isDisposed] before and after every awaits, because
/// disposal cannot cancel in-flight callbacks.
class DialoguePage extends StatefulWidget {
  const new({
    super.key,
    required this.yarnHeaderPath,
    required this.yarnSourcePaths,
    required this.entryNode,
    this.titleOverride,
    this.resumeFrom,
    this.autoAdvance = true,
    this.bubbleAnimationDuration = const Duration(milliseconds: 300),
    this.maxMessages = 500,
    this.configureProject,
    this.markupRenderer = const DialogueMarkupRenderer(),
    this.scriptLoader = const DialogueScriptLoader(),
  });

  final String yarnHeaderPath;
  final List<String> yarnSourcePaths;
  final String entryNode;

  /// Saved dialogue to resume when this page is first created. Restarting the
  /// dialogue starts from [entryNode] instead.
  final DialogueSaveData? resumeFrom;

  /// Override title with given content
  final String? titleOverride;

  /// Whether lines should advance without waiting user to press
  /// "Continue".
  ///
  /// The chat view shows a typing indicator whose delay is derived from the
  /// next line's rendered text size. Auto-advance is suspended while the app
  /// is not in the foreground.
  final bool autoAdvance;

  final Duration bubbleAnimationDuration;
  final int maxMessages;

  /// Optional hook for registering characters, commands, and functions before
  /// the scripts are parsed.
  final ProjectConfigurator? configureProject;

  /// Renderer used for Jenny markup. Pass a custom renderer to add embed
  /// builders (for example, inline images) without changing the chat view.
  final DialogueMarkupRenderer markupRenderer;

  /// Loads the Yarn header and source scripts. Injectable for tests.
  final DialogueScriptLoader scriptLoader;

  @override
  State<DialoguePage> createState() => _DialoguePageState();
}

class _DialoguePageState extends State<DialoguePage> {
  late DialoguePageSession _session;

  @override
  void initState() {
    super.initState();
    _createSession();
  }

  @override
  void didUpdateWidget(covariant DialoguePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // `configureProject`, `resumeFrom`, `scriptLoader` is ignored because their
    // identity is possibly unstable.
    // Callers is however recommended to always swap {super.key} for updated
    // props of this widget.
    final shouldReload =
        oldWidget.yarnHeaderPath != widget.yarnHeaderPath ||
        !listEquals(oldWidget.yarnSourcePaths, widget.yarnSourcePaths) ||
        oldWidget.entryNode != widget.entryNode ||
        oldWidget.maxMessages != widget.maxMessages;
    if (shouldReload) {
      _session.removeListener(_handleSessionChange);
      _session.dispose();
      _createSession();
    }
  }

  void _createSession() {
    _session = DialoguePageSession(
      loader: widget.scriptLoader,
      resumeFrom: widget.resumeFrom,
    );
    _session.addListener(_handleSessionChange);
    unawaited(
      _session.load(
        yarnHeaderPath: widget.yarnHeaderPath,
        yarnSourcePaths: widget.yarnSourcePaths,
        entryNode: widget.entryNode,
        configureProject: widget.configureProject,
        maxMessages: widget.maxMessages,
        notifyStart: false,
      ),
    );
  }

  @override
  void dispose() {
    _session.removeListener(_handleSessionChange);
    _session.dispose();
    super.dispose();
  }

  void _handleSessionChange() {
    if (mounted) {
      setState(() {});
    }
  }

  void _restart() {
    unawaited(
      _session.load(
        yarnHeaderPath: widget.yarnHeaderPath,
        yarnSourcePaths: widget.yarnSourcePaths,
        entryNode: widget.entryNode,
        configureProject: widget.configureProject,
        maxMessages: widget.maxMessages,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final controller = session.controller;
    final theme = Theme.of(context);
    final titleThemeBase = theme.textTheme.titleLarge;
    final titleTheme = titleThemeBase?.copyWith(
      fontSize: (titleThemeBase.fontSize ?? 22) * 0.8,
    );

    return Scaffold(
      appBar: AppBar(
        shape: Border(
          bottom: BorderSide(
            color: switch (theme.appBarTheme.foregroundColor) {
              Color color => color.withAlpha((color.a * 255.0 * 0.125).round().clamp(0, 255)),
              null => theme.colorScheme.onSurface.withAlpha(
                (theme.colorScheme.onSurface.a * 255.0 * 0.125).round().clamp(0, 255),
              ),
            },
            width: 1,
          ),
        ),
        toolbarHeight: kToolbarHeight * 0.8,
        title: switch (widget.titleOverride) {
          String titleOverride => Text(
            titleOverride,
            style: titleTheme,
          ),
          null => switch (controller) {
            DialogueController controller => ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final nodeTitle = controller.currentNodeTitle;
                final nodeDisplayName = controller.currentNodeTags?['displayName'];
                return Text(
                  nodeDisplayName ?? nodeTitle ?? loca.widgetDialoguePageNoTitle,
                  style: titleTheme,
                );
              },
            ),
            null => Text(
              loca.widgetDialoguePageNoTitle,
              style: titleTheme,
            ),
          },
        },
        actions: [
          MenuAnchor(
            builder: (context, controller, child) {
              return IconButton(
                onPressed: () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                },
                tooltip: loca.widgetDialoguePageRestartDialogue,
                icon: const Icon(Icons.refresh),
              );
            },
            menuChildren: [
              MenuItemButton(
                onPressed: session.isLoading ? null : _restart,
                child: Text(
                  loca.widgetDialoguePageRestartDialogue,
                ),
              ),
            ],
          ),
        ],
      ),
      body: _buildBody(
        context,
        controller,
        session.isLoading,
        session.loadError,
        _restart,
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    DialogueController? controller,
    bool isLoading,
    Object? loadError,
    VoidCallback restart,
  ) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (loadError != null) {
      final textTheme = TextTheme.of(context);
      return SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const .all(24),
              child: Column(
                mainAxisSize: .min,
                children: [
                  Text(
                    loca.widgetDialoguePageCouldNotLoadTheYarnScript,
                    style: textTheme.titleMedium,
                    textAlign: .center,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    '$loadError',
                    textAlign: .center,
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: restart,
                    icon: const Icon(Icons.refresh),
                    label: Text(loca.widgetDialoguePageRetry),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return DialogueChatView(
      controller: controller,
      onRestart: restart,
      autoAdvance: widget.autoAdvance,
      bubbleAnimationDuration: widget.bubbleAnimationDuration,
      markupRenderer: widget.markupRenderer,
    );
  }
}

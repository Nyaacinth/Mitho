import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/dialogue_controller.dart';
import '../models/dialogue_save_data/dialogue_save_data.dart';
import '../models/localization_texts_provider.dart';
import '../utils/dialogue_markup/dialogue_markup_renderer.dart';
import 'dialogue_chat_view.dart';

/// Loads `__Jenny_Header`, with one or more `.yarn` assets and displays them
/// with [DialogueChatView].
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
/// Users **Shall NOT** register impure functions, especially those writes to
/// external environment (compared to dialogue). Because each function in
/// function storage is captured while setting up project, there's no way to
/// prevent them from running after [DialogueController] disposal. Failing to
/// comply with this will result in unintended mutations or OS interactions.
///
/// In short, bad things will happen in disposal if you register impure
/// functions or functions writes to external.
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

  @override
  State<DialoguePage> createState() => _DialoguePageState();
}

class _DialoguePageState extends State<DialoguePage> {
  DialogueController? _controller;
  Object? _loadError;
  bool _isLoading = true;
  int _loadGeneration = 0;
  DialogueSaveData? _resumeFrom;

  @override
  void initState() {
    super.initState();
    _resumeFrom = widget.resumeFrom;
    _load();
  }

  @override
  void dispose() {
    _loadGeneration += 1;
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    _controller?.dispose();
    _controller = null;

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final sources = await Future.wait(
        [widget.yarnHeaderPath, ...widget.yarnSourcePaths].map(rootBundle.loadString),
      );
      sources[0] = _parseHeader(sources[0]);
      if (!mounted || generation != _loadGeneration) {
        return;
      }

      final resumeFrom = _resumeFrom;
      final controller = DialogueController(
        yarnSources: sources,
        entryNode: widget.entryNode,
        resumeFrom: resumeFrom,
        configureProject: widget.configureProject,
        maxMessages: widget.maxMessages,
      );
      // Only the initial controller resumes the save. Restarting/replaying
      // the dialogue starts from the entry node, so a broken save cannot trap
      // the player in an error/restart loop.
      _resumeFrom = null;
      setState(() {
        _controller = controller;
        _isLoading = false;
      });
      unawaited(controller.start());
    } catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final titleTheme = TextTheme.of(context).titleLarge;
    final titleStyle = titleTheme?.copyWith(
      fontSize: (titleTheme.fontSize ?? 22) * 0.8,
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: kToolbarHeight * 0.8,
        title: controller == null
            ? Consumer(
                builder: (context, ref, child) {
                  final t = ref.watch(localizationTextsProvider);
                  return Text(
                    widget.titleOverride ?? t.value?.widgetDialoguePageNoTitle ?? '<No Title>',
                    style: titleStyle,
                  );
                },
              )
            : ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  final nodeTitle = controller.currentNodeTitle;
                  final nodeDisplayName = controller.currentNodeTags?['displayName'];
                  return Consumer(
                    builder: (context, ref, child) {
                      final t = ref.watch(localizationTextsProvider);
                      return Text(
                        widget.titleOverride ??
                            nodeDisplayName ??
                            nodeTitle ??
                            t.value?.widgetDialoguePageNoTitle ??
                            '<No Title>',
                        style: titleStyle,
                      );
                    },
                  );
                },
              ),
        actions: [
          Consumer(
            builder: (context, ref, child) {
              final t = ref.watch(localizationTextsProvider);
              return MenuAnchor(
                builder: (context, controller, child) {
                  return IconButton(
                    onPressed: () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    },
                    tooltip: t.value?.widgetDialoguePageRestartDialogue ?? 'Restart Dialogue',
                    icon: const Icon(Icons.refresh),
                  );
                },
                menuChildren: [
                  MenuItemButton(
                    onPressed: _isLoading ? null : _load,
                    child: Text(
                      t.value?.widgetDialoguePageRestartDialogue ?? 'Restart Dialogue',
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: _buildBody(controller),
    );
  }

  Widget _buildBody(DialogueController? controller) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const .all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Consumer(
                builder: (context, ref, child) {
                  final t = ref.watch(localizationTextsProvider);
                  return Text(
                    t.value?.widgetDialoguePageCouldNotLoadTheYarnScript ??
                        'Could not load the yarn script.',
                    style: TextTheme.of(context).titleMedium,
                    textAlign: TextAlign.center,
                  );
                },
              ),
              const SizedBox(height: 8),
              SelectableText(
                '$_loadError',
                textAlign: TextAlign.center,
                style: TextTheme.of(context).bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: Consumer(
                  builder: (context, ref, child) {
                    final t = ref.watch(localizationTextsProvider);
                    return Text(t.value?.widgetDialoguePageRetry ?? 'Retry');
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return DialogueChatView(
      controller: controller,
      onRestart: _load,
      autoAdvance: widget.autoAdvance,
      bubbleAnimationDuration: widget.bubbleAnimationDuration,
      markupRenderer: widget.markupRenderer,
    );
  }
}

String _parseHeader(String headerSource) {
  final re = RegExp(
    r'title\s*:\s*__Jenny_Header\s*'
    r'-{3,}\s*'
    r'(?<content>[\s\S]*?)'
    r'\s*={3,}',
  );

  final m = re.firstMatch(headerSource);
  if (m != null) {
    return m.namedGroup('content')!.trim();
  } else {
    throw ArgumentError('Cannot find valid __Jenny_Header block in specified header file.');
  }
}

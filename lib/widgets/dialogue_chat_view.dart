import 'package:material_ui/material_ui.dart';

import '../controllers/dialogue_controller.dart';
import '../utils/markup/dialogue_markup.dart';
import '../utils/markup/dialogue_markup_renderer.dart';
import '../utils/name_colors.dart';

const _markupParser = DialogueMarkupParser();

/// A chat-like view for a [DialogueController].
///
/// Lines appear in a scrolling history. When Jenny is waiting on a line the
/// view shows a "Continue" button; when it is waiting on a choice set the view
/// shows the available options. Those two interactions are the only things the
/// UI needs to do for a dialogue to progress.
class DialogueChatView extends StatefulWidget {
  const new({
    super.key,
    required this.controller,
    this.onRestart,
    this.markupRenderer = const DialogueMarkupRenderer(),
  });

  final DialogueController controller;

  /// When provided, a replay button is shown after the dialogue finishes.
  final VoidCallback? onRestart;

  /// Renderer used for Jenny markup in lines and options.
  final DialogueMarkupRenderer markupRenderer;

  @override
  State<DialogueChatView> createState() => _DialogueChatViewState();
}

class _DialogueChatViewState extends State<DialogueChatView> {
  final ScrollController _scrollController = ScrollController();
  int _lastMessageCount = 0;
  final nameColorsUtilityDarkMode = NameColors(lightness: 0.58);
  final nameColorsUtilityLightMode = NameColors(lightness: 0.45);

  @override
  void initState() {
    super.initState();
    _lastMessageCount = widget.controller.messages.length;
    widget.controller.addListener(_handleControllerChange);
  }

  @override
  void didUpdateWidget(covariant DialogueChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      widget.controller.addListener(_handleControllerChange);
      _lastMessageCount = widget.controller.messages.length;
      _scrollToBottom();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleControllerChange() {
    if (!mounted) {
      return;
    }
    setState(() {});
    final messageCount = widget.controller.messages.length;
    if (messageCount != _lastMessageCount || widget.controller.isAwaitingChoice) {
      _lastMessageCount = messageCount;
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Column(
      children: [
        Expanded(
          child: controller.messages.isEmpty
              ? const Center(child: Text('(The dialogue is starting...)'))
              : ListView.builder(
                  controller: _scrollController,
                  padding: const .symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount: controller.messages.length,
                  itemBuilder: (context, index) {
                    return _DialogueBubble(
                      message: controller.messages[index],
                      markupRenderer: widget.markupRenderer,
                      nameColorsUtility: switch (Theme.brightnessOf(context)) {
                        .light => nameColorsUtilityLightMode,
                        .dark => nameColorsUtilityDarkMode,
                      },
                    );
                  },
                ),
        ),
        _InteractionPanel(
          controller: controller,
          onRestart: widget.onRestart,
          markupRenderer: widget.markupRenderer,
        ),
      ],
    );
  }
}

class _DialogueBubble extends StatelessWidget {
  const new({
    required this.message,
    required this.markupRenderer,
    this.nameColorsUtility,
  });

  final DialogueMessage message;
  final DialogueMarkupRenderer markupRenderer;
  final NameColors? nameColorsUtility;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPlayer = message.role == DialogueMessageRole.playerChoice;
    final isNarration = message.role == DialogueMessageRole.narration;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;

    final Color background;
    final Color foreground;
    if (isPlayer) {
      background = theme.colorScheme.primaryContainer;
      foreground = theme.colorScheme.onPrimaryContainer;
    } else if (isNarration) {
      background = Colors.transparent;
      foreground = theme.colorScheme.onSurface;
    } else {
      background = theme.colorScheme.surfaceContainerLow;
      foreground = theme.colorScheme.onSurface;
    }

    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      color: foreground,
      fontStyle: isNarration ? FontStyle.italic : null,
    );
    final content = _markupParser.parse(message.text, message.markup);

    return Align(
      alignment: isPlayer ? .centerRight : .centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const .only(bottom: 12),
        padding: const .symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: .only(
            topLeft: const .circular(16),
            topRight: const .circular(16),
            bottomLeft: .circular(isPlayer ? 16 : 4),
            bottomRight: .circular(isPlayer ? 4 : 16),
          ),
        ),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            if (message.speaker != null && !isPlayer) ...[
              Text(
                message.speaker!,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: nameColorsUtility == null
                      ? theme.colorScheme.primary
                      : Color(nameColorsUtility!.of(message.speaker!)),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
            ],
            markupRenderer.build(context, content, style: textStyle),
          ],
        ),
      ),
    );
  }
}

class _InteractionPanel extends StatelessWidget {
  const new({
    required this.controller,
    required this.markupRenderer,
    this.onRestart,
  });

  final DialogueController controller;
  final DialogueMarkupRenderer markupRenderer;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Widget content;

    if (controller.error != null) {
      content = _ErrorPanel(error: controller.error!);
    } else if (controller.isAwaitingChoice) {
      content = Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [
          Text('Choose a response', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          for (final option in controller.choiceOptions)
            Padding(
              padding: const .only(bottom: 6),
              child: OutlinedButton(
                onPressed: option.isAvailable ? () => controller.choose(option.index) : null,
                child: Align(
                  alignment: .centerLeft,
                  child: markupRenderer.build(
                    context,
                    _markupParser.parse(option.text, option.markup),
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (controller.isWaitingForAdvance) {
      content = SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: controller.advance,
          child: const Text('Continue'),
        ),
      );
    } else if (controller.isFinished) {
      content = Row(
        children: [
          Padding(
            padding: const .fromLTRB(10, 0, 10, 0),
            child: Text('The end.', style: theme.textTheme.bodyMedium),
          ),
          if (onRestart != null)
            OutlinedButton.icon(
              onPressed: onRestart,
              icon: const Icon(Icons.replay),
              label: const Text('Replay'),
            ),
        ],
      );
    } else if (controller.isRunning) {
      content = Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Text('...', style: theme.textTheme.bodyMedium),
        ],
      );
    } else {
      content = const SizedBox.shrink();
    }

    final computedSize = MediaQuery.sizeOf(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Align(
          alignment: .bottomStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: computedSize.height * 0.45,
              maxWidth: switch (computedSize.width) {
                <= 600 => computedSize.width,
                <= 900 => computedSize.width * 0.75,
                <= 1200 => computedSize.width * 0.5,
                _ => 600,
              },
            ),
            child: SingleChildScrollView(
              padding: const .fromLTRB(16, 8, 16, 16),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const new({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        Text(
          'Dialogue error',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(
          '$error',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onErrorContainer,
          ),
        ),
      ],
    );
  }
}

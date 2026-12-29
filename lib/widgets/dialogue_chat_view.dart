import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';
import '../controllers/dialogue_controller.dart';
import '../utils/dialogue_bubble_layout.dart';
import '../utils/dialogue_markup.dart';
import '../utils/dialogue_markup_renderer.dart';
import '../utils/dialogue_message_sync.dart';
import '../utils/dialogue_typing_delay.dart';
import '../utils/name_colors_utility.dart';

const _markupParser = DialogueMarkupParser();

/// Unknown lifecycle state (for example in tests) is treated as foreground.
bool _isForegroundState(AppLifecycleState? state) =>
    state == null || state == AppLifecycleState.resumed;

/// A chat-like view for a [DialogueController].
///
/// Lines appear in a scrolling history. When Jenny is waiting on a line the
/// view shows a "Continue" button; when it is waiting on a choice set the view
/// shows the available options. Those two interactions are the only things the
/// UI needs to do for a dialogue to progress.
///
/// When [autoAdvance] is true, lines are advanced automatically. Before each
/// line appears, a typing indicator is shown for a delay derived from the size
/// of the line's rendered text, so the previous line stays readable while the
/// next one is "typed".
///
/// Note 1: All-disabled choice set deadlocks the UI, make sure you have an
/// always available escape option when authoring dialogue.
class DialogueChatView extends StatefulWidget {
  const new({
    super.key,
    required this.controller,
    this.onRestart,
    this.autoAdvance = false,
    this.typingAreaPerSecond = 5000,
    this.minTypingDelay = const Duration(milliseconds: 750),
    this.maxTypingDelay = const Duration(seconds: 5),
    this.markupRenderer = const DialogueMarkupRenderer(),
    this.bubbleAnimationDuration = const Duration(milliseconds: 300),
  }) : assert(typingAreaPerSecond > 0),
       assert(maxTypingDelay >= minTypingDelay);

  final DialogueController controller;

  final Duration bubbleAnimationDuration;

  /// When true, lines are advanced without waiting for a "Continue" press.
  ///
  /// The delay before each line is shown acts as the reading time for the
  /// previous line.
  /// Auto-advance and the typing delay are suspended while the app is not in
  /// the foreground (resumed; or unknown state -> foreground).
  final bool autoAdvance;

  /// Rendered text area, in logical pixels squared, that is "typed" per second.
  ///
  /// Larger values make the typing indicator shorter. Used by [autoAdvance]
  final double typingAreaPerSecond;

  /// Lower bounds applied to the computed typing delay.
  final Duration minTypingDelay;

  /// Upper bounds applied to the computed typing delay.
  final Duration maxTypingDelay;

  /// When provided, a replay button is shown after the dialogue finishes or
  /// stops with an error.
  final VoidCallback? onRestart;

  /// Renderer used for Jenny markup in lines and options.
  final DialogueMarkupRenderer markupRenderer;

  @override
  State<DialogueChatView> createState() => _DialogueChatViewState();
}

class _DialogueChatViewState extends State<DialogueChatView> with WidgetsBindingObserver {
  late final ScrollController _scrollController;
  late final DialogueMessageSync _messageSync;
  late final DialogueTypingDelay _typingDelay;
  late GlobalKey<AnimatedListState> _listKey;
  bool _autoAdvanceScheduled = false;
  bool _followScheduled = false;
  late bool _isForeground;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _messageSync = DialogueMessageSync();
    _isForeground = _isForegroundState(WidgetsBinding.instance.lifecycleState);
    _typingDelay = DialogueTypingDelay(initiallyForeground: _isForeground);
    _listKey = GlobalKey<AnimatedListState>();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_handleControllerChange);
    _typingDelay.cancel();
    _messageSync.reset();
    _autoAdvanceScheduled = false;
    _scheduleInitialMessages();
    _scrollToBottom();
    _applyLineDelay();
  }

  @override
  void didUpdateWidget(covariant DialogueChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      oldWidget.controller.lineDelay = null;
      _typingDelay.cancel();
      _messageSync.reset();
      _autoAdvanceScheduled = false;
      _listKey = GlobalKey<AnimatedListState>();
      widget.controller.addListener(_handleControllerChange);
      _scheduleInitialMessages();
      _scrollToBottom();
      _applyLineDelay();
    } else if (oldWidget.autoAdvance != widget.autoAdvance) {
      _applyLineDelay();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typingDelay.cancel();
    widget.controller.removeListener(_handleControllerChange);
    widget.controller.lineDelay = null;
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = _isForegroundState(state);
    if (_isForeground == foreground) {
      return;
    }
    _isForeground = foreground;
    _typingDelay.setForeground(foreground);
    if (foreground) {
      _maybeAutoAdvance();
    }
  }

  /// Adds (or removes) the line delay used by typing mode.
  ///
  /// The delay needs this view's theme, text scale, and viewport width, so the
  /// controller asks the view for it.
  void _applyLineDelay() {
    widget.controller.lineDelay = widget.autoAdvance ? _waitForTypingDelay : null;
    if (!widget.autoAdvance) {
      _typingDelay.cancel();
    }
    _maybeAutoAdvance();
  }

  Future<void> _waitForTypingDelay(DialogueMessage message) {
    if (!mounted) {
      return Future<void>.value();
    }
    final delay = computeDialogueTypingDelay(
      context: context,
      message: message,
      markupRenderer: widget.markupRenderer,
      typingAreaPerSecond: widget.typingAreaPerSecond,
      minTypingDelay: widget.minTypingDelay,
      maxTypingDelay: widget.maxTypingDelay,
      bubbleAnimationDuration: widget.bubbleAnimationDuration,
    );
    if (!mounted || delay <= Duration.zero) {
      return Future<void>.value();
    }
    return _typingDelay.wait(delay);
  }

  /// Keeps the newest bubble pinned to the bottom while it grows into place.
  ///
  /// New bubbles animate their height, so the maximum scroll extent changes on
  /// every frame of the transition. A single scroll-to-bottom would only reveal
  /// the bubble after the animation finished.
  void _followBottom() {
    if (_followScheduled) {
      return;
    }
    _followScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _followScheduled = false;
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Widget _buildAnimatedBubble(
    BuildContext bubbleContext,
    DialogueMessage message,
    Animation<double> animation, {
    bool followAnimation = false,
  }) {
    return _AnimatedDialogueBubble(
      animation: animation,
      onAnimationTick: followAnimation ? _followBottom : null,
      child: _DialogueBubble(
        message: message,
        markupRenderer: widget.markupRenderer,
        nameColorsUtility: switch (Theme.brightnessOf(bubbleContext)) {
          .light => _nameColorsUtilityLightMode,
          .dark => _nameColorsUtilityDarkMode,
        },
      ),
    );
  }

  bool _syncMessages() {
    final current = widget.controller;
    final result = _messageSync.syncMessage(
      target: current.messages,
      trimmedMessageCount: current.trimmedMessageCount,
    );
    final listState = _listKey.currentState;
    if (listState != null) {
      for (final operation in result.operations) {
        switch (operation) {
          case RemoveDialogueMessage(:final index, :final message):
            listState.removeItem(
              index,
              (bubbleContext, animation) => _buildAnimatedBubble(
                bubbleContext,
                message,
                animation,
              ),
              duration: widget.bubbleAnimationDuration,
            );
          case InsertDialogueMessage(:final index):
            listState.insertItem(
              index,
              duration: widget.bubbleAnimationDuration,
            );
        }
      }
    }
    return result.hasInsertions;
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

  /// Advances the current line once the view has rendered it.
  ///
  /// This is scheduled as a microtask so the bubble is in the log before
  /// the controller moves on. The next line's typing delay is what keeps the
  /// new bubble on screen for the player to read.
  void _maybeAutoAdvance() {
    if (!mounted || !widget.autoAdvance || !_isForeground || _autoAdvanceScheduled) {
      return;
    }
    final targetController = widget.controller;
    if (!targetController.isWaitingForAdvance) {
      return;
    }
    _autoAdvanceScheduled = true;
    scheduleMicrotask(() {
      _autoAdvanceScheduled = false;
      if (!mounted) {
        return;
      }
      if (!widget.autoAdvance ||
          !_isForeground ||
          !identical(targetController, widget.controller)) {
        return;
      }
      if (targetController.isWaitingForAdvance) {
        targetController.advance();
      }
    });
  }

  /// Animates messages that were already present when this view was created.
  ///
  /// The dialogue can deliver its first line before the first frame is built,
  /// so those bubbles start with an empty list and then join it normally.
  void _scheduleInitialMessages() {
    if (widget.controller.messages.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final messagesAdded = _syncMessages();
      setState(() {});
      final latest = widget.controller;
      if (messagesAdded || latest.isTyping) {
        _followBottom();
      }
      _maybeAutoAdvance();
    });
  }

  void _handleControllerChange() {
    if (!mounted) {
      return;
    }
    final current = widget.controller;
    final messagesAdded = _syncMessages();
    setState(() {});
    if (messagesAdded || current.isTyping) {
      _followBottom();
    }
    if (current.isAwaitingChoice) {
      _scrollToBottom();
    }
    _maybeAutoAdvance();
  }

  @override
  Widget build(BuildContext context) {
    final activeController = widget.controller;
    final messages = _messageSync.messages;
    final mediaPadding = MediaQuery.paddingOf(context);
    final hasBottomBar =
        activeController.isTyping ||
        _InteractionPanel.hasContent(activeController, widget.autoAdvance);
    final listPadding = EdgeInsets.fromLTRB(
      16 + mediaPadding.left,
      12,
      16 + mediaPadding.right,
      12 + (hasBottomBar ? 0 : mediaPadding.bottom),
    );
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: .expand,
            children: [
              AnimatedList(
                key: _listKey,
                controller: _scrollController,
                padding: listPadding,
                initialItemCount: messages.length,
                itemBuilder: (context, index, animation) {
                  return _buildAnimatedBubble(
                    context,
                    messages[index],
                    animation,
                    followAnimation: true,
                  );
                },
              ),
              if (messages.isEmpty &&
                  !activeController.isTyping &&
                  !activeController.isAwaitingChoice &&
                  !activeController.isFinished &&
                  activeController.error == null)
                IgnorePointer(
                  child: Center(
                    child: Text(
                      loca.widgetDialogueChatViewTheDialogueIsStarting,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (activeController.isTyping)
          const _TypingIndicatorRow(key: ValueKey('dialogue-typing-indicator')),
        _InteractionPanel(
          controller: activeController,
          onRestart: widget.onRestart,
          autoAdvance: widget.autoAdvance,
          markupRenderer: widget.markupRenderer,
        ),
      ],
    );
  }
}

final _nameColorsUtilityDarkMode = NameColorsUtility(lightness: 0.58);
final _nameColorsUtilityLightMode = NameColorsUtility(lightness: 0.45);

/// Fades and resizes a chat bubble as it enters or leaves the dialogue log.
class _AnimatedDialogueBubble extends StatefulWidget {
  const new({
    required this.animation,
    required this.child,
    this.onAnimationTick,
  });

  final Animation<double> animation;
  final Widget child;

  /// Called on every frame of the transition, used to keep the log scrolled.
  final VoidCallback? onAnimationTick;

  @override
  State<_AnimatedDialogueBubble> createState() => _AnimatedDialogueBubbleState();
}

class _AnimatedDialogueBubbleState extends State<_AnimatedDialogueBubble> {
  late Animation<double> _animation;
  late Animation<double> _fadeAnimation;
  late Animation<double> _sizeAnimation;

  @override
  void initState() {
    super.initState();
    _updateAnimations();
  }

  @override
  void didUpdateWidget(covariant _AnimatedDialogueBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _removeListeners(_animation);
      _updateAnimations();
    }
  }

  @override
  void dispose() {
    _removeListeners(_animation);
    super.dispose();
  }

  void _updateAnimations() {
    final animation = widget.animation;
    _animation = animation;
    _fadeAnimation = animation.drive(CurveTween(curve: Curves.easeOut));
    _sizeAnimation = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    animation.addListener(_handleAnimationTick);
  }

  void _removeListeners(Animation<double> animation) {
    animation.removeListener(_handleAnimationTick);
  }

  void _handleAnimationTick() {
    widget.onAnimationTick?.call();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _sizeAnimation,
      alignment: Alignment.topLeft,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: widget.child,
      ),
    );
  }
}

typedef _DialogueBubblePlayerDisplayOptions = ({bool rightAlignment, bool useDifferentColors});
typedef _DialogueBubbleNarrationDisplayOptions = ({bool italicByDefault});

class _DialogueBubble extends StatelessWidget {
  const new({
    required this.message,
    required this.markupRenderer,
    this.nameColorsUtility,
  });

  final _DialogueBubblePlayerDisplayOptions playerDisplayOptions = const (
    rightAlignment: true,
    useDifferentColors: true,
  );
  final _DialogueBubbleNarrationDisplayOptions narrationDisplayOptions = const (
    italicByDefault: false,
  );

  final DialogueMessage message;
  final DialogueMarkupRenderer markupRenderer;
  final NameColorsUtility? nameColorsUtility;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPlayer = message.role == .playerChoice;
    final isNarration = message.role == .narration;
    final maxWidth = dialogueBubbleMaxWidthFor(MediaQuery.sizeOf(context).width);

    final Color background;
    final Color foreground;
    if (isPlayer && playerDisplayOptions.useDifferentColors) {
      background = theme.colorScheme.primaryContainer;
      foreground = theme.colorScheme.onPrimaryContainer;
    } else {
      background = theme.colorScheme.surfaceContainerLow;
      foreground = theme.colorScheme.onSurface;
    }

    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      color: foreground,
      fontStyle: (isNarration && narrationDisplayOptions.italicByDefault) ? .italic : null,
    );
    final content = _markupParser.parse(message.text, message.markup);

    return Align(
      alignment: (isPlayer && playerDisplayOptions.rightAlignment) ? .centerRight : .centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const .only(bottom: 12),
        padding: const .symmetric(
          horizontal: dialogueBubbleHorizontalPadding,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: .only(
            topLeft: const .circular(16),
            topRight: const .circular(16),
            bottomLeft: .circular(isPlayer ? 16 : 4),
            bottomRight: .circular(isPlayer ? 4 : 16),
          ),
          border: .all(
            color: isPlayer
                ? theme.colorScheme.onPrimaryContainer.withAlpha(
                    (theme.colorScheme.onPrimaryContainer.a * 255.0 * 0.125).round().clamp(0, 255),
                  )
                : theme.colorScheme.onSurface.withAlpha(
                    (theme.colorScheme.onSurface.a * 255.0 * 0.125).round().clamp(0, 255),
                  ),
            width: 1,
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
                  fontWeight: .w600,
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
    required this.autoAdvance,
    this.onRestart,
  });

  final DialogueController controller;
  final DialogueMarkupRenderer markupRenderer;
  final bool autoAdvance;
  final VoidCallback? onRestart;

  /// Whether this panel will render any content (and therefore its own
  /// bottom SafeArea) for the current [controller] state.
  static bool hasContent(DialogueController controller, bool autoAdvance) {
    if (controller.error != null) {
      return true;
    }
    if (controller.isAwaitingChoice) {
      return true;
    }
    if (controller.isWaitingForAdvance) {
      return !autoAdvance;
    }
    if (controller.isTyping) {
      return false;
    }
    return controller.isFinished;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Widget? content;

    if (controller.error != null) {
      content = _ErrorPanel(error: controller.error!, onRestart: onRestart);
    } else if (controller.isAwaitingChoice) {
      int? firstAvailableIndex;
      for (final option in controller.choiceOptions) {
        if (option.isAvailable) {
          firstAvailableIndex = option.index;
          break;
        }
      }
      content = Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: [
          Text(
            loca.widgetDialogueChatViewChoose,
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          for (final option in controller.choiceOptions)
            Padding(
              padding: const .only(bottom: 6),
              child: OutlinedButton(
                autofocus: option.index == firstAvailableIndex,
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
      content = autoAdvance
          ? null
          : SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                autofocus: true,
                onPressed: controller.advance,
                icon: const Icon(Icons.arrow_forward),
                label: Text(loca.widgetDialogueChatViewContinue),
              ),
            );
    } else if (controller.isTyping) {
      // The chat view renders the typing bubble above this panel instead.
      content = null;
    } else if (controller.isFinished) {
      content = Row(
        children: [
          Padding(
            padding: const .fromLTRB(10, 0, 10, 0),
            child: Text(
              loca.widgetDialogueChatViewTheEnd,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (onRestart != null)
            OutlinedButton.icon(
              autofocus: true,
              onPressed: onRestart,
              icon: const Icon(Icons.replay),
              label: Text(loca.widgetDialogueChatViewReplay),
            ),
        ],
      );
    } else if (controller.isRunning) {
      // shall not display anything while the script <<wait ...>>
      // ... and that includes typing bubble
      content = null;
    } else {
      content = null;
    }

    if (content == null) {
      return const SizedBox.shrink();
    }

    final computedSize = MediaQuery.sizeOf(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: Border(
        top: BorderSide(
          color: theme.colorScheme.onSurface.withAlpha(
            (theme.colorScheme.onSurface.a * 255.0 * 0.125).round().clamp(0, 255),
          ),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const .only(top: 4),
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
                  <= 1000 => computedSize.width * 0.5,
                  _ => 500,
                },
              ),
              child: SingleChildScrollView(
                padding: const .fromLTRB(16, 8, 16, 16),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingIndicatorRow extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const .fromLTRB(16, 0, 16, 12),
        child: Align(
          alignment: .centerLeft,
          child: Container(
            padding: const .symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: const .only(
                topLeft: .circular(16),
                topRight: .circular(16),
                bottomLeft: .circular(4),
                bottomRight: .circular(16),
              ),
              border: .all(
                color: theme.colorScheme.onSurface.withAlpha(
                  (theme.colorScheme.onSurface.a * 255.0 * 0.125).round().clamp(0, 255),
                ),
                width: 1,
              ),
            ),
            child: const _TypingDots(),
          ),
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const new();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  static const _dotCount = 3;
  static const _dotSize = 6.0;

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: .min,
          children: [
            for (var index = 0; index < _dotCount; index++)
              Padding(
                padding: .only(left: index == 0 ? 0 : 4),
                child: _buildDot(index, color),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDot(int index, Color color) {
    final phase = (_controller.value + index * 0.16) % 1.0;
    final wave = math.sin(phase * math.pi * 2);
    return Transform.translate(
      offset: Offset(0, -1.5 * (0.5 + 0.5 * wave)),
      child: Opacity(
        opacity: 0.35 + 0.45 * (0.5 + 0.5 * wave),
        child: Container(
          width: _dotSize,
          height: _dotSize,
          decoration: BoxDecoration(color: color, shape: .circle),
        ),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const new({required this.error, this.onRestart});

  final Object error;

  /// Restarts the dialogue from its entry node, so a script error is not a
  /// dead end.
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        Text(
          loca.widgetDialogueChatViewDialogueError,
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
        if (onRestart != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            autofocus: true,
            onPressed: onRestart,
            icon: const Icon(Icons.replay),
            label: Text(
              loca.widgetDialoguePageRestartDialogue,
            ),
          ),
        ],
      ],
    );
  }
}

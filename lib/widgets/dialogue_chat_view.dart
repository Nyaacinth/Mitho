import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../configurable_constants/loca.dart';
import '../controllers/dialogue_controller.dart';
import '../utils/dialogue_markup.dart';
import '../utils/dialogue_markup_renderer.dart';
import '../utils/dialogue_message_sync.dart';
import '../utils/dialogue_typing_delay.dart';
import '../utils/name_colors_utility.dart';

const _markupParser = DialogueMarkupParser();

/// Horizontal padding inside a dialogue bubble, used to measure text with the
/// same width the bubble will give it.
const _bubbleHorizontalPadding = 14.0;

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
class DialogueChatView extends HookWidget {
  const new({
    super.key,
    required this.controller,
    this.onRestart,
    this.autoAdvance = false,
    this.typingAreaPerSecond = 5000,
    this.minTypingDelay = const Duration(milliseconds: 350),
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
  /// [AppLifecycleState.resumed].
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
  Widget build(BuildContext context) {
    final activeController = controller;
    final scrollController = useScrollController();
    final messageSync = useMemoized(DialogueMessageSync.new, const []);
    final initialForeground = _isForegroundState(
      WidgetsBinding.instance.lifecycleState,
    );
    final typingDelay = useMemoized(
      () => DialogueTypingDelay(initiallyForeground: initialForeground),
      const [],
    );
    final listKey = useMemoized(
      () => GlobalKey<AnimatedListState>(),
      [activeController],
    );
    final listKeyRef = useRef(listKey);
    listKeyRef.value = listKey;
    final autoAdvanceScheduled = useRef(false);
    final followScheduled = useRef(false);
    final isForeground = useRef(initialForeground);
    final latestWidget = useRef(this);
    latestWidget.value = this;
    final rebuildSignal = useState(0);

    void rebuild() {
      rebuildSignal.value++;
    }

    Future<void> waitForTypingDelay(DialogueMessage message) {
      if (!context.mounted) {
        return Future<void>.value();
      }
      final current = latestWidget.value;
      final delay = computeDialogueTypingDelay(
        context: context,
        message: message,
        markupRenderer: current.markupRenderer,
        typingAreaPerSecond: current.typingAreaPerSecond,
        minTypingDelay: current.minTypingDelay,
        maxTypingDelay: current.maxTypingDelay,
        bubbleAnimationDuration: current.bubbleAnimationDuration,
      );
      if (!context.mounted || delay <= Duration.zero) {
        return Future<void>.value();
      }
      return typingDelay.wait(delay);
    }

    void handleMessageRemoved() {
      if (!context.mounted) {
        return;
      }
      messageSync.finishRemovalAnimation();
      rebuild();
    }

    /// Keeps the newest bubble pinned to the bottom while it grows into place.
    ///
    /// New bubbles animate their height, so the maximum scroll extent changes on
    /// every frame of the transition. A single scroll-to-bottom would only reveal
    /// the bubble after the animation finished.
    void followBottom() {
      if (followScheduled.value) {
        return;
      }
      followScheduled.value = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        followScheduled.value = false;
        if (!context.mounted || !scrollController.hasClients) {
          return;
        }
        scrollController.jumpTo(scrollController.position.maxScrollExtent);
      });
    }

    Widget buildAnimatedBubble(
      BuildContext bubbleContext,
      DialogueMessage message,
      Animation<double> animation, {
      VoidCallback? onAnimationEnd,
      bool followAnimation = false,
    }) {
      return _AnimatedDialogueBubble(
        animation: animation,
        onAnimationEnd: onAnimationEnd,
        onAnimationTick: followAnimation ? followBottom : null,
        child: _DialogueBubble(
          message: message,
          markupRenderer: latestWidget.value.markupRenderer,
          nameColorsUtility: switch (Theme.brightnessOf(bubbleContext)) {
            .light => _nameColorsUtilityLightMode,
            .dark => _nameColorsUtilityDarkMode,
          },
        ),
      );
    }

    bool syncMessages() {
      final current = latestWidget.value.controller;
      final result = messageSync.syncMessage(
        target: current.messages,
        trimmedMessageCount: current.trimmedMessageCount,
      );
      final listState = listKeyRef.value.currentState;
      if (listState != null) {
        for (final operation in result.operations) {
          switch (operation) {
            case RemoveDialogueMessage(:final index, :final message):
              messageSync.beginRemovalAnimation();
              listState.removeItem(
                index,
                (bubbleContext, animation) => buildAnimatedBubble(
                  bubbleContext,
                  message,
                  animation,
                  onAnimationEnd: handleMessageRemoved,
                ),
                duration: latestWidget.value.bubbleAnimationDuration,
              );
            case InsertDialogueMessage(:final index):
              listState.insertItem(
                index,
                duration: latestWidget.value.bubbleAnimationDuration,
              );
          }
        }
      }
      return result.hasInsertions;
    }

    void scrollToBottom() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted || !scrollController.hasClients) {
          return;
        }
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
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
    void maybeAutoAdvance() {
      final current = latestWidget.value;
      if (!context.mounted ||
          !current.autoAdvance ||
          !isForeground.value ||
          autoAdvanceScheduled.value) {
        return;
      }
      final targetController = current.controller;
      if (!targetController.isWaitingForAdvance) {
        return;
      }
      autoAdvanceScheduled.value = true;
      scheduleMicrotask(() {
        autoAdvanceScheduled.value = false;
        if (!context.mounted) {
          return;
        }
        final latest = latestWidget.value;
        if (!latest.autoAdvance ||
            !isForeground.value ||
            !identical(targetController, latest.controller)) {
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
    void scheduleInitialMessages() {
      final current = latestWidget.value.controller;
      if (current.messages.isEmpty) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) {
          return;
        }
        final messagesAdded = syncMessages();
        rebuild();
        final latest = latestWidget.value.controller;
        if (messagesAdded || latest.isTyping) {
          followBottom();
        }
        maybeAutoAdvance();
      });
    }

    void handleControllerChange() {
      if (!context.mounted) {
        return;
      }
      final current = latestWidget.value.controller;
      final messagesAdded = syncMessages();
      rebuild();
      if (messagesAdded || current.isTyping) {
        followBottom();
      }
      if (current.isAwaitingChoice) {
        scrollToBottom();
      }
      maybeAutoAdvance();
    }

    // Reset the local log and controller-owned delay when the controller
    // changes or the view goes away.
    useEffect(() {
      typingDelay.cancel();
      messageSync.reset();
      autoAdvanceScheduled.value = false;
      scheduleInitialMessages();
      scrollToBottom();
      return () {
        activeController.lineDelay = null;
      };
    }, [activeController]);

    // Keep the controller's typing delay attached to the current configuration.
    useEffect(() {
      activeController.lineDelay = autoAdvance ? waitForTypingDelay : null;
      if (!autoAdvance) {
        typingDelay.cancel();
      }
      maybeAutoAdvance();
      return null;
    }, [activeController, autoAdvance]);

    // Release a pending delay if the view is disposed.
    useEffect(() => typingDelay.cancel, [typingDelay]);

    useOnListenableChange(activeController, handleControllerChange);
    useOnAppLifecycleStateChange((previous, current) {
      final foreground = _isForegroundState(current);
      if (isForeground.value == foreground) {
        return;
      }
      isForeground.value = foreground;
      typingDelay.setForeground(foreground);
      if (foreground) {
        maybeAutoAdvance();
      }
    });

    final messages = messageSync.messages;
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: .expand,
            children: [
              AnimatedList(
                key: listKey,
                controller: scrollController,
                padding: const .symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                initialItemCount: messages.length,
                itemBuilder: (context, index, animation) {
                  return buildAnimatedBubble(
                    context,
                    messages[index],
                    animation,
                    followAnimation: true,
                  );
                },
              ),
              if (messages.isEmpty &&
                  messageSync.removingMessageCount == 0 &&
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
          onRestart: onRestart,
          autoAdvance: autoAdvance,
          markupRenderer: markupRenderer,
        ),
      ],
    );
  }
}

final _nameColorsUtilityDarkMode = NameColorsUtility(lightness: 0.58);
final _nameColorsUtilityLightMode = NameColorsUtility(lightness: 0.45);

typedef _AnimatedBubbleCurves = ({
  Animation<double> fade,
  Animation<double> size,
});

class const _AnimatedBubbleHook({
  required final Animation<double> animation,
  required final VoidCallback? onAnimationEnd,
  required final VoidCallback? onAnimationTick,
}) extends Hook<_AnimatedBubbleCurves> {
  @override
  _AnimatedBubbleHookState createState() => _AnimatedBubbleHookState();
}

class _AnimatedBubbleHookState extends HookState<_AnimatedBubbleCurves, _AnimatedBubbleHook> {
  late Animation<double> _fadeAnimation;
  late Animation<double> _sizeAnimation;

  @override
  void initHook() {
    super.initHook();
    _updateAnimations();
  }

  @override
  void didUpdateHook(_AnimatedBubbleHook oldHook) {
    super.didUpdateHook(oldHook);
    if (oldHook.animation != hook.animation) {
      _removeListeners(oldHook.animation);
      _updateAnimations();
    }
  }

  @override
  void dispose() {
    _removeListeners(hook.animation);
    super.dispose();
  }

  void _updateAnimations() {
    final animation = hook.animation;
    _fadeAnimation = animation.drive(CurveTween(curve: Curves.easeOut));
    _sizeAnimation = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    animation.addListener(_handleAnimationTick);
    animation.addStatusListener(_handleAnimationStatus);
  }

  void _removeListeners(Animation<double> animation) {
    animation.removeListener(_handleAnimationTick);
    animation.removeStatusListener(_handleAnimationStatus);
  }

  void _handleAnimationTick() {
    hook.onAnimationTick?.call();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == .completed || status == .dismissed) {
      hook.onAnimationEnd?.call();
    }
  }

  @override
  _AnimatedBubbleCurves build(BuildContext context) {
    return (fade: _fadeAnimation, size: _sizeAnimation);
  }
}

/// Fades and resizes a chat bubble as it enters or leaves the dialogue log.
class _AnimatedDialogueBubble extends HookWidget {
  const new({
    required this.animation,
    required this.child,
    this.onAnimationEnd,
    this.onAnimationTick,
  });

  final Animation<double> animation;
  final Widget child;

  /// Called once the entry animation finishes or the exit animation ends.
  final VoidCallback? onAnimationEnd;

  /// Called on every frame of the transition, used to keep the log scrolled.
  final VoidCallback? onAnimationTick;

  @override
  Widget build(BuildContext context) {
    final curves = use(
      _AnimatedBubbleHook(
        animation: animation,
        onAnimationEnd: onAnimationEnd,
        onAnimationTick: onAnimationTick,
      ),
    );
    return SizeTransition(
      sizeFactor: curves.size,
      alignment: Alignment.topLeft,
      child: FadeTransition(
        opacity: curves.fade,
        child: child,
      ),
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
  final NameColorsUtility? nameColorsUtility;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPlayer = message.role == .playerChoice;
    final isNarration = message.role == .narration;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;

    final Color background;
    final Color foreground;
    if (isPlayer) {
      background = theme.colorScheme.primaryContainer;
      foreground = theme.colorScheme.onPrimaryContainer;
    } else {
      background = theme.colorScheme.surfaceContainerLow;
      foreground = theme.colorScheme.onSurface;
    }

    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      color: foreground,
      fontStyle: isNarration ? .italic : null,
    );
    final content = _markupParser.parse(message.text, message.markup);

    return Align(
      alignment: isPlayer ? .centerRight : .centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const .only(bottom: 12),
        padding: const .symmetric(horizontal: _bubbleHorizontalPadding, vertical: 10),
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
            ),
            child: const _TypingDots(),
          ),
        ),
      ),
    );
  }
}

class _TypingDots extends HookWidget {
  const new();

  static const _dotCount = 3;
  static const _dotSize = 6.0;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(
      duration: const Duration(milliseconds: 1200),
    );
    useEffect(() {
      controller.repeat();
      return null;
    }, [controller]);

    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: .min,
          children: [
            for (var index = 0; index < _dotCount; index++)
              Padding(
                padding: .only(left: index == 0 ? 0 : 4),
                child: _buildDot(controller, index, color),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDot(
    AnimationController controller,
    int index,
    Color color,
  ) {
    final phase = (controller.value + index * 0.16) % 1.0;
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

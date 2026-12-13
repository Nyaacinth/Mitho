import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/dialogue_controller.dart';
import '../models/localization_texts_provider.dart';
import '../utils/dialogue_markup/dialogue_markup.dart';
import '../utils/dialogue_markup/dialogue_markup_renderer.dart';
import '../utils/name_colors.dart';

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
/// always avaliable escape option when authoring dialogue.
class DialogueChatView extends StatefulWidget {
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
  State<DialogueChatView> createState() => _DialogueChatViewState();
}

class _DialogueChatViewState extends State<DialogueChatView> with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  final List<DialogueMessage> _messages = [];
  GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();
  int _removingMessageCount = 0;
  bool _followScheduled = false;
  bool _autoAdvanceScheduled = false;
  bool _isForeground = true;
  Completer<void>? _typingDelayCompleter;
  Timer? _typingDelayTimer;
  Duration _typingDelayDuration = Duration.zero;
  int? _syncedTrimmedCount;
  final nameColorsUtilityDarkMode = NameColors(lightness: 0.58);
  final nameColorsUtilityLightMode = NameColors(lightness: 0.45);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isForeground = _isForegroundState(WidgetsBinding.instance.lifecycleState);
    widget.controller.addListener(_handleControllerChange);
    _addLineDelay();
    _scheduleInitialMessages();
  }

  @override
  void didUpdateWidget(covariant DialogueChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _cancelTypingDelay();
      oldWidget.controller.removeListener(_handleControllerChange);
      oldWidget.controller.lineDelay = null;
      widget.controller.addListener(_handleControllerChange);
      _messages.clear();
      _listKey = GlobalKey<AnimatedListState>();
      _removingMessageCount = 0;
      _autoAdvanceScheduled = false;
      _syncedTrimmedCount = null;
      _addLineDelay();
      _scheduleInitialMessages();
      _scrollToBottom();
    } else if (oldWidget.autoAdvance != widget.autoAdvance) {
      _addLineDelay();
      _maybeAutoAdvance();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isForeground = _isForegroundState(state);
    if (_isForeground == isForeground) {
      return;
    }
    _isForeground = isForeground;
    if (isForeground) {
      _resumeTypingDelay();
      _maybeAutoAdvance();
    } else {
      _pauseTypingDelay();
    }
  }

  /// Adds (or removes) the line delay used by typing mode.
  ///
  /// The delay needs this view's theme, text scale, and viewport width, so the
  /// controller asks the view for it.
  void _addLineDelay() {
    if (widget.autoAdvance) {
      widget.controller.lineDelay = _waitForTypingDelay;
    } else {
      widget.controller.lineDelay = null;
      _cancelTypingDelay();
    }
  }

  /// Computes how long to keep the next line hidden behind the typing bubble.
  ///
  /// The text is measured with the styling props of this widget instance.
  /// The delay is proportional to the rendered ink area, so longer or wrapped lines take longer
  /// to appear.
  Duration _computeTypingDelay(DialogueMessage message) {
    if (!mounted) {
      return Duration.zero;
    }

    final theme = Theme.of(context);
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      fontStyle: message.role == DialogueMessageRole.narration ? FontStyle.italic : null,
    );
    final content = _markupParser.parse(message.text, message.markup);
    final span = widget.markupRenderer.buildTextSpan(
      context,
      content,
      style: textStyle,
      forMeasurement: true,
    );
    if (span == null) {
      return Duration.zero;
    }

    final size = MediaQuery.sizeOf(context);
    final maxWidth = math.max(
      1.0,
      size.width * 0.78 - _bubbleHorizontalPadding * 2,
    );
    final painter = TextPainter(
      text: span,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);

    // LineMetrics.width is the actual ink width of that line, unlike
    // TextPainter.width which can be the full layout width for wrapped text.
    var area = 0.0;
    for (final line in painter.computeLineMetrics()) {
      area += line.width * line.height;
    }
    painter.dispose();

    final milliseconds = (area / widget.typingAreaPerSecond * 1000).round();
    final readingTime = milliseconds
        .clamp(
          widget.minTypingDelay.inMilliseconds,
          widget.maxTypingDelay.inMilliseconds,
        )
        .toInt();

    // The previous bubble might still be animating into place when this
    // delay starts.
    return widget.bubbleAnimationDuration + Duration(milliseconds: readingTime);
  }

  /// Withholds a line for the computed typing delay.
  ///
  /// The timer is suspended while the app is not resumed or in background to
  /// prevent off-screen auto progressing.
  Future<void> _waitForTypingDelay(DialogueMessage message) {
    final delay = _computeTypingDelay(message);
    if (!mounted || delay <= Duration.zero) {
      return Future<void>.value();
    }

    _cancelTypingDelay();
    final completer = Completer<void>();
    _typingDelayCompleter = completer;
    _typingDelayDuration = delay;
    if (_isForeground) {
      _startTypingDelayTimer();
    }
    return completer.future;
  }

  void _startTypingDelayTimer() {
    if (_typingDelayTimer != null || _typingDelayCompleter == null) {
      return;
    }
    _typingDelayTimer = Timer(_typingDelayDuration, _finishTypingDelay);
  }

  void _finishTypingDelay() {
    _typingDelayTimer = null;
    _typingDelayDuration = Duration.zero;
    final completer = _typingDelayCompleter;
    _typingDelayCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void _pauseTypingDelay() {
    _typingDelayTimer?.cancel();
    _typingDelayTimer = null;
  }

  void _resumeTypingDelay() {
    if (_typingDelayCompleter == null) {
      return;
    }
    _typingDelayTimer?.cancel();
    _typingDelayTimer = null;
    _startTypingDelayTimer();
  }

  /// Releases a pending delay without waiting for it to finish.
  ///
  /// Used when the view is disposed or auto-advance is turned off, so the
  /// controller is not left waiting on a future nobody will complete.
  void _cancelTypingDelay() {
    _typingDelayTimer?.cancel();
    _typingDelayTimer = null;
    _typingDelayDuration = Duration.zero;
    final completer = _typingDelayCompleter;
    _typingDelayCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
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
      if (messagesAdded || widget.controller.isTyping) {
        _followBottom();
      }
      _maybeAutoAdvance();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTypingDelay();
    widget.controller.removeListener(_handleControllerChange);
    widget.controller.lineDelay = null;
    _scrollController.dispose();
    super.dispose();
  }

  void _handleControllerChange() {
    if (!mounted) {
      return;
    }
    final messagesAdded = _syncMessages();
    setState(() {});
    if (messagesAdded || widget.controller.isTyping) {
      _followBottom();
    }
    if (widget.controller.isAwaitingChoice) {
      _scrollToBottom();
    }
    _maybeAutoAdvance();
  }

  /// Advances the current line once the view has rendered it.
  ///
  /// This is scheduled as a microtask so the bubble is in [_messages] before
  /// the controller moves on. The next line's typing delay is what keeps the
  /// new bubble on screen for the player to read.
  void _maybeAutoAdvance() {
    if (!mounted || !widget.autoAdvance || !_isForeground || _autoAdvanceScheduled) {
      return;
    }
    final controller = widget.controller;
    if (!controller.isWaitingForAdvance) {
      return;
    }
    _autoAdvanceScheduled = true;
    scheduleMicrotask(() {
      _autoAdvanceScheduled = false;
      if (!mounted ||
          !widget.autoAdvance ||
          !_isForeground ||
          !identical(controller, widget.controller)) {
        return;
      }
      if (controller.isWaitingForAdvance) {
        controller.advance();
      }
    });
  }

  /// Brings [_messages] in sync with the controller and animates the difference.
  ///
  /// The controller's log only ever appends one message or removes a batch
  /// from the front, so [DialogueController.trimmedMessageCount] lets us apply
  /// that exact delta in O(delta) instead of rescanning the log on every
  /// notification. The identity-based prefix/suffix diff is kept as a
  /// fallback until the first sync (or after the controller is replaced).
  ///
  /// Returns true when at least one message was inserted.
  bool _syncMessages() {
    final controller = widget.controller;
    final target = controller.messages;
    final trimmed = controller.trimmedMessageCount;
    final synced = _syncedTrimmedCount;

    if (synced != null) {
      final leadingRemovals = trimmed - synced;
      final appends = target.length - (_messages.length - leadingRemovals);
      if (leadingRemovals >= 0 && leadingRemovals <= _messages.length && appends >= 0) {
        _syncedTrimmedCount = trimmed;
        if (leadingRemovals == 0 && appends == 0) {
          return false;
        }
        final listState = _listKey.currentState;
        // Remove from the end of the leading range so the earlier indices
        // stay valid for each subsequent removal.
        for (var index = leadingRemovals - 1; index >= 0; index--) {
          final message = _messages.removeAt(index);
          if (listState == null) {
            continue;
          }
          _removingMessageCount++;
          listState.removeItem(
            index,
            (context, animation) => _buildAnimatedBubble(
              context,
              message,
              animation,
              onAnimationEnd: _handleMessageRemoved,
            ),
            duration: widget.bubbleAnimationDuration,
          );
        }
        final start = _messages.length;
        for (var index = start; index < target.length; index++) {
          _messages.add(target[index]);
          listState?.insertItem(index, duration: widget.bubbleAnimationDuration);
        }
        return appends > 0;
      }
    }

    var prefix = 0;
    while (prefix < _messages.length &&
        prefix < target.length &&
        identical(_messages[prefix], target[prefix])) {
      prefix++;
    }

    var suffix = 0;
    while (suffix < _messages.length - prefix &&
        suffix < target.length - prefix &&
        identical(
          _messages[_messages.length - 1 - suffix],
          target[target.length - 1 - suffix],
        )) {
      suffix++;
    }

    if (prefix == _messages.length && prefix == target.length) {
      _syncedTrimmedCount = trimmed;
      return false;
    }

    final listState = _listKey.currentState;

    // Remove from the end of the changed range so the earlier indices stay
    // valid for each subsequent removal.
    for (var index = _messages.length - suffix - 1; index >= prefix; index--) {
      final message = _messages.removeAt(index);
      if (listState == null) {
        continue;
      }
      _removingMessageCount++;
      listState.removeItem(
        index,
        (context, animation) => _buildAnimatedBubble(
          context,
          message,
          animation,
          onAnimationEnd: _handleMessageRemoved,
        ),
        duration: widget.bubbleAnimationDuration,
      );
    }

    for (var index = prefix; index < target.length - suffix; index++) {
      _messages.insert(index, target[index]);
      listState?.insertItem(index, duration: widget.bubbleAnimationDuration);
    }

    _syncedTrimmedCount = trimmed;
    return prefix < target.length - suffix;
  }

  void _handleMessageRemoved() {
    if (!mounted) {
      return;
    }
    setState(() {
      if (_removingMessageCount > 0) {
        _removingMessageCount--;
      }
    });
  }

  Widget _buildAnimatedBubble(
    BuildContext context,
    DialogueMessage message,
    Animation<double> animation, {
    VoidCallback? onAnimationEnd,
    bool followAnimation = false,
  }) {
    return _AnimatedDialogueBubble(
      animation: animation,
      onAnimationEnd: onAnimationEnd,
      onAnimationTick: followAnimation ? _followBottom : null,
      child: _DialogueBubble(
        message: message,
        markupRenderer: widget.markupRenderer,
        nameColorsUtility: switch (Theme.brightnessOf(context)) {
          .light => nameColorsUtilityLightMode,
          .dark => nameColorsUtilityDarkMode,
        },
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: .expand,
            children: [
              AnimatedList(
                key: _listKey,
                controller: _scrollController,
                padding: const .symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                initialItemCount: _messages.length,
                itemBuilder: (context, index, animation) {
                  return _buildAnimatedBubble(
                    context,
                    _messages[index],
                    animation,
                    followAnimation: true,
                  );
                },
              ),
              if (_messages.isEmpty &&
                  _removingMessageCount == 0 &&
                  !controller.isTyping &&
                  !controller.isAwaitingChoice &&
                  !controller.isFinished &&
                  controller.error == null)
                IgnorePointer(
                  child: Center(
                    child: Consumer(
                      builder: (context, ref, child) {
                        final t = ref.watch(localizationTextsProvider);
                        return Text(
                          t.value?.widgetDialogueChatViewTheDialogueIsStarting ??
                              '(The dialogue is starting...)',
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (controller.isTyping)
          const _TypingIndicatorRow(key: ValueKey('dialogue-typing-indicator')),
        _InteractionPanel(
          controller: controller,
          onRestart: widget.onRestart,
          autoAdvance: widget.autoAdvance,
          markupRenderer: widget.markupRenderer,
        ),
      ],
    );
  }
}

/// Fades and resizes a chat bubble as it enters or leaves the dialogue log.
class _AnimatedDialogueBubble extends StatefulWidget {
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
      _animation.removeListener(_handleAnimationTick);
      _animation.removeStatusListener(_handleAnimationStatus);
      _updateAnimations();
    }
  }

  @override
  void dispose() {
    _animation.removeListener(_handleAnimationTick);
    _animation.removeStatusListener(_handleAnimationStatus);
    super.dispose();
  }

  void _updateAnimations() {
    _animation = widget.animation;
    _fadeAnimation = _animation.drive(CurveTween(curve: Curves.easeOut));
    _sizeAnimation = _animation.drive(CurveTween(curve: Curves.easeOutCubic));
    _animation.addListener(_handleAnimationTick);
    _animation.addStatusListener(_handleAnimationStatus);
  }

  void _handleAnimationTick() {
    widget.onAnimationTick?.call();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == .completed || status == .dismissed) {
      widget.onAnimationEnd?.call();
    }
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
          Consumer(
            builder: (context, ref, child) {
              final t = ref.watch(localizationTextsProvider);
              return Text(
                t.value?.widgetDialogueChatViewChoose ?? 'Choose...',
                style: theme.textTheme.labelLarge,
              );
            },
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
                label: Consumer(
                  builder: (context, ref, child) {
                    final t = ref.watch(localizationTextsProvider);
                    return Text(t.value?.widgetDialogueChatViewContinue ?? 'Continue');
                  },
                ),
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
            child: Consumer(
              builder: (context, ref, child) {
                final t = ref.watch(localizationTextsProvider);
                return Text(
                  t.value?.widgetDialogueChatViewTheEnd ?? 'The end.',
                  style: theme.textTheme.bodyMedium,
                );
              },
            ),
          ),
          if (onRestart != null)
            OutlinedButton.icon(
              autofocus: true,
              onPressed: onRestart,
              icon: const Icon(Icons.replay),
              label: Consumer(
                builder: (context, ref, child) {
                  final t = ref.watch(localizationTextsProvider);
                  return Text(t.value?.widgetDialogueChatViewReplay ?? 'Replay');
                },
              ),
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
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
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
        Consumer(
          builder: (context, ref, child) {
            final t = ref.watch(localizationTextsProvider);
            return Text(
              t.value?.widgetDialogueChatViewDialogueError ?? 'Dialogue error',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            );
          },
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
            label: Consumer(
              builder: (context, ref, child) {
                final t = ref.watch(localizationTextsProvider);
                return Text(
                  t.value?.widgetDialoguePageRestartDialogue ?? 'Restart Dialogue',
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

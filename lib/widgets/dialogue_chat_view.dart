import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/dialogue_controller.dart';
import '../models/localization_texts_provider.dart';
import '../utils/dialogue_markup/dialogue_markup.dart';
import '../utils/dialogue_markup/dialogue_markup_renderer.dart';
import '../utils/name_colors.dart';

const _markupParser = DialogueMarkupParser();

/// A chat-like view for a [DialogueController].
///
/// Lines appear in a scrolling history. When Jenny is waiting on a line the
/// view shows a "Continue" button; when it is waiting on a choice set the view
/// shows the available options. Those two interactions are the only things the
/// UI needs to do for a dialogue to progress.
///
/// Note 1: All-disabled choice set deadlocks the UI, make sure you have an
/// always avaliable escape option when authoring dialogue.
class DialogueChatView extends StatefulWidget {
  const new({
    super.key,
    required this.controller,
    this.onRestart,
    this.markupRenderer = const DialogueMarkupRenderer(),
    this.bubbleAnimationDuration = const Duration(milliseconds: 300),
  });

  final DialogueController controller;

  final Duration bubbleAnimationDuration;

  /// When provided, a replay button is shown after the dialogue finishes.
  final VoidCallback? onRestart;

  /// Renderer used for Jenny markup in lines and options.
  final DialogueMarkupRenderer markupRenderer;

  @override
  State<DialogueChatView> createState() => _DialogueChatViewState();
}

class _DialogueChatViewState extends State<DialogueChatView> {
  final ScrollController _scrollController = ScrollController();
  final List<DialogueMessage> _messages = [];
  GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();
  int _removingMessageCount = 0;
  bool _followScheduled = false;
  int? _syncedTrimmedCount;
  final nameColorsUtilityDarkMode = NameColors(lightness: 0.58);
  final nameColorsUtilityLightMode = NameColors(lightness: 0.45);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleControllerChange);
    _scheduleInitialMessages();
  }

  @override
  void didUpdateWidget(covariant DialogueChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChange);
      widget.controller.addListener(_handleControllerChange);
      _messages.clear();
      _listKey = GlobalKey<AnimatedListState>();
      _removingMessageCount = 0;
      _syncedTrimmedCount = null;
      _scheduleInitialMessages();
      _scrollToBottom();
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
      if (messagesAdded) {
        _followBottom();
      }
    });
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
    final messagesAdded = _syncMessages();
    setState(() {});
    if (messagesAdded) {
      _followBottom();
    }
    if (widget.controller.isAwaitingChoice) {
      _scrollToBottom();
    }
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
              if (_messages.isEmpty && _removingMessageCount == 0)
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
        _InteractionPanel(
          controller: controller,
          onRestart: widget.onRestart,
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
      content = SizedBox(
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
      content = Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1),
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
      ],
    );
  }
}

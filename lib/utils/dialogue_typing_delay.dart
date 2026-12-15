import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controllers/dialogue_controller.dart';
import 'dialogue_markup.dart';
import 'dialogue_markup_renderer.dart';

const _markupParser = DialogueMarkupParser();

/// Horizontal padding inside a dialogue bubble, used to measure text with the
/// same width the bubble will give it.
const _bubbleHorizontalPadding = 14.0;

/// Computes how long to keep the next line hidden behind the typing bubble.
///
/// The delay is proportional to the rendered ink area, so longer or wrapped
/// lines take longer to appear. The text is measured with the current theme,
/// text scale, and viewport width.
Duration computeDialogueTypingDelay({
  required BuildContext context,
  required DialogueMessage message,
  required DialogueMarkupRenderer markupRenderer,
  required double typingAreaPerSecond,
  required Duration minTypingDelay,
  required Duration maxTypingDelay,
  required Duration bubbleAnimationDuration,
}) {
  final textTheme = TextTheme.of(context);
  final textStyle = textTheme.bodyMedium?.copyWith(
    fontStyle: message.role == .narration ? .italic : null,
  );
  final content = _markupParser.parse(message.text, message.markup);
  final span = markupRenderer.buildTextSpan(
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

  final milliseconds = (area / typingAreaPerSecond * 1000).round();
  final readingTime = milliseconds
      .clamp(
        minTypingDelay.inMilliseconds,
        maxTypingDelay.inMilliseconds,
      )
      .toInt();

  // The previous bubble might still be animating into place when this
  // delay starts.
  return bubbleAnimationDuration + Duration(milliseconds: readingTime);
}

typedef DialogueTimerFactory = Timer Function(
  Duration duration,
  void Function() callback,
);

/// Owns the timer/completer state used to pause and resume a typing delay.
///
/// The delay may be suspended while the app is backgrounded. Resuming restarts
/// the full delay, matching the previous chat view behavior.
class DialogueTypingDelay {
  DialogueTypingDelay({
    bool initiallyForeground = true,
    DialogueTimerFactory? timerFactory,
  }) : _isForeground = initiallyForeground,
       _timerFactory = timerFactory ?? Timer.new;

  final DialogueTimerFactory _timerFactory;

  Completer<void>? _completer;
  Timer? _timer;
  Duration _duration = Duration.zero;
  bool _isForeground;

  /// Whether a delay future is currently pending.
  bool get isPending => _completer != null;

  /// Whether the delay timer is currently running.
  bool get hasActiveTimer => _timer != null;

  /// Whether the delay is allowed to run.
  bool get isForeground => _isForeground;

  /// Waits for [duration] unless cancelled or paused by the app lifecycle.
  ///
  /// A non-positive duration resolves immediately and leaves any previous
  /// pending delay untouched, matching the original view behavior.
  Future<void> wait(Duration duration) {
    if (duration <= Duration.zero) {
      return Future<void>.value();
    }

    cancel();
    final completer = Completer<void>();
    _completer = completer;
    _duration = duration;
    if (_isForeground) {
      _startTimer();
    }
    return completer.future;
  }

  /// Pauses or resumes pending work when the app foreground state changes.
  void setForeground(bool isForeground) {
    if (_isForeground == isForeground) {
      return;
    }
    _isForeground = isForeground;
    if (isForeground) {
      resume();
    } else {
      pause();
    }
  }

  /// Stops the timer without completing the pending future.
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  /// Restarts the timer for the pending delay, if there is one.
  void resume() {
    if (_completer == null) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    _startTimer();
  }

  /// Releases a pending delay without waiting for it to finish.
  ///
  /// Used when the view is disposed or auto-advance is turned off, so the
  /// controller is not left waiting on a future nobody will complete.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _duration = Duration.zero;
    final completer = _completer;
    _completer = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void _startTimer() {
    if (_timer != null || _completer == null) {
      return;
    }
    _timer = _timerFactory(_duration, _finish);
  }

  void _finish() {
    _timer = null;
    _duration = Duration.zero;
    final completer = _completer;
    _completer = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }
}

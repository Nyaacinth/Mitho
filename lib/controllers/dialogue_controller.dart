import 'dart:async';
import 'dart:collection' show UnmodifiableListView;
import 'dart:developer' show debugger;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:jenny/jenny.dart';

import '../models/dialogue_save_data.dart';
import '../utils/dialogue_markup.dart';

/// States that who is responsible for a message shown in a dialogue log.
enum DialogueMessageRole {
  /// Text without a speaker, for example a description of the scene.
  narration,

  /// A line spoken by one of the characters.
  character,

  /// An option that the player selected from a choice set.
  playerChoice,
}

/// An snapshot of a single line of dialogue.
///
/// Jenny may re-evaluate a [DialogueLine] when the same node is run again, so
/// chat views should keep a snapshot instead of holding on to the live line.
class const DialogueMessage({
  required final String text,
  required final DialogueMessageRole role,
  final String? speaker,
  final List<String> tags = const [],
  final List<DialogueMarkupSpan> markup = const [],
});

/// A selectable option belonging to the currently displayed choice set.
class const DialogueChoiceOption({
  /// Index of this option in the choice set delivered by Jenny.
  required final int index,
  required final String text,
  required final bool isAvailable,
  final String? speaker,
  final List<String> tags = const [],
  final List<DialogueMarkupSpan> markup = const [],
});

typedef ProjectConfigurator = void Function(
  YarnProject project,
  DialogueController controller,
);

/// Waits before a line is appended to the dialogue log.
///
/// The future may stay pending for as long as the presentation needs; the
/// chat view uses that to pause a typing delay while the app is backgrounded.
/// See [DialogueController.lineDelay].
typedef DialogueLineDelay = Future<void> Function(DialogueMessage message);

/// Drives a Jenny dialogue and exposes its state as plain values for Flutter.
///
/// The controller is itself a [DialogueView]: Jenny sends it lines and choice
/// sets, and the controller waits for [advance] / [choose] to be called by the
/// UI before telling the runner to continue. All of the dialogue execution
/// is handled by Jenny.
class DialogueController extends ChangeNotifier with DialogueView {
  new({
    required List<String> yarnSources,
    required this.entryNode,
    this.resumeFrom,
    this.configureProject,
    this.strictCharacterNames = true,
    this.maxMessages = 500,
  }) : assert(maxMessages > 0),
       _yarnSources = List.unmodifiable(yarnSources);

  final List<String> _yarnSources;

  /// The node used when no saved dialogue is being continued.
  final String entryNode;

  /// Saved dialogue to resume instead of starting from [entryNode].
  final DialogueSaveData? resumeFrom;

  /// Optional hook for declaring characters, commands, and functions before
  /// the scripts are parsed.
  ///
  /// Important: functions shall be pure compute functions without side effects,
  /// or only read external information without writing to external. Failing to
  /// comply would likely cause unintended external mutations after disposal.
  final ProjectConfigurator? configureProject;

  final bool strictCharacterNames;

  /// Number of recent messages kept in the log. Older ones are dropped in
  /// batches; the chat view animates those removals (off-screen, since it is
  /// pinned to the bottom) and keeps its own diff bounded by this value.
  final int maxMessages;

  /// Optional presentation delay applied just before a line is appended.
  ///
  /// The line is withheld while the returned future is pending, [isTyping] is
  /// true, and the line is not yet in [messages]. Chat views can use that to
  /// show a "typing" indicator and keep the line hidden until the delay is
  /// over. Suspending the future (for example while the app is backgrounded)
  /// suspends the dialogue without losing the line.
  ///
  /// This must be set before the line is delivered: a line that is delivered
  /// while this is `null` is appended without any delay. In particular,
  /// [start] must not run before the view providing the delay has mounted, a
  /// view that mounts in a later frame is too late. The chat view owns the
  /// value and clears it when it is disposed.
  DialogueLineDelay? lineDelay;

  YarnProject? _project;
  final List<DialogueMessage> _messages = [];
  int _trimmedMessageCount = 0;
  List<DialogueChoiceOption> _choiceOptions = const [];
  List<DialogueOption> _dialogueOptions = const [];

  Completer<bool>? _lineCompleter;
  Completer<int?>? _choiceCompleter;
  final Completer<void> _disposalSignal = Completer<void>();

  bool _hasStarted = false;
  bool _isRunning = false;
  bool _isTyping = false;
  bool _isWaitingForAdvance = false;
  bool _isAwaitingChoice = false;
  bool _isFinished = false;
  bool _disposed = false;
  Object? _error;
  final List<_NodeFrame> _nodeStack = [];
  String? _currentNodeTitle;
  Map<String, String>? _currentNodeTags;

  /// Recent dialogue lines and selected options, in the order they occurred.
  ///
  /// The log is capped at [maxMessages]; see [trimmedMessageCount].
  ///
  /// For performance's sake, [messages] can temporarily exceeds [maxMessages]
  /// count, by default that's somewhere near 10% of maxMessages,
  /// e.g. 500 -> ~50 tolerance.
  List<DialogueMessage> get messages => UnmodifiableListView(_messages);

  /// Total number of messages dropped from the front of the log by trimming.
  ///
  /// The only mutations of the log are appending one message and removing a
  /// batch from the front, so the chat view can use this count to apply the
  /// exact delta instead of rescanning the whole log.
  int get trimmedMessageCount => _trimmedMessageCount;

  /// The options of the current choice set, or an empty list.
  List<DialogueChoiceOption> get choiceOptions => _choiceOptions;

  /// The node that Jenny is currently executing.
  String? get currentNodeTitle => _currentNodeTitle;

  /// The display name of the current executing node.
  Map<String, String>? get currentNodeTags {
    final current = _currentNodeTags;
    if (current != null) {
      return Map.unmodifiable(current);
    } else {
      return null;
    }
  }

  /// True while the dialogue runner is executing.
  bool get isRunning => _isRunning;

  /// True while a line is being "typed" before it is added to [messages].
  ///
  /// This is only ever true when a [lineDelay] is added.
  bool get isTyping => _isTyping;

  /// True when the dialogue is paused on a line and waiting for the player.
  bool get isWaitingForAdvance => _isWaitingForAdvance;

  /// True when the dialogue is waiting for a choice selection.
  bool get isAwaitingChoice => _isAwaitingChoice;

  /// True once the dialogue has run to completion.
  bool get isFinished => _isFinished;

  /// The error that stopped the dialogue, if any.
  Object? get error => _error;

  /// True once [dispose] has been called.
  ///
  /// Long-running command callbacks should check this before (and after
  /// each `await`) performing side effects such as writing a save.
  bool get isDisposed => _disposed;

  /// The parsed project, available after [start] finishes parsing the scripts.
  ///
  /// This can be used to inspect variables once the dialogue has finished.
  YarnProject? get project => _project;

  /// Parses the scripts and starts the dialogue.
  ///
  /// A controller can only be started once. Create a new controller to replay
  /// the dialogue with fresh variables.
  ///
  /// Only call this once the view that provides [lineDelay] has mounted.
  /// Lines delivered before then are presented without the delay.
  /// [DialoguePageSession.load] waits for that.
  Future<void> start() async {
    if (_hasStarted || _disposed) {
      return;
    }
    _hasStarted = true;
    _error = null;

    try {
      final project = YarnProject()..strictCharacterNames = strictCharacterNames;
      configureProject?.call(project, this);
      for (final source in _yarnSources) {
        project.parse(source);
        // Yield to the event loop between files so the loading UI can still
        // paint while a large story is being parsed on this isolate.
        await Future<void>.delayed(Duration.zero);
        if (_disposed) {
          throw const _DialogueCancelled();
        }
      }
      _project = project;

      final resume = resumeFrom;
      if (resume != null) {
        for (final entry in resume.variables.entries) {
          project.variables.setVariable(entry.key, entry.value);
        }
      }

      final runner = DialogueRunner(
        yarnProject: project,
        dialogueViews: <DialogueView>[this],
      );

      _isRunning = true;
      _notify();
      // Race the runner against disposal. Making start() still returns promptly
      // instead of dangling forever.
      await Future.any<void>([
        runner.startDialogue(resume?.nodeTitle ?? entryNode),
        _disposalSignal.future,
      ]);
    } on _DialogueCancelled {
      // There is nothing to report on a controller nobody listens to anymore.
      // Disposal may unwind the runner via [_DialogueCancelled] when a callback
      // is called. In other cases, the runner would be starved instead, see the
      // concrete implementation in [dispose].
      // [start] shall still returns promptly even after disposal.
    } catch (error) {
      if (!_disposed) {
        _error = error;
      }
    } finally {
      _isRunning = false;
      _isTyping = false;
      _isWaitingForAdvance = false;
      _isAwaitingChoice = false;
      _lineCompleter = null;
      _choiceCompleter = null;
      _choiceOptions = const [];
      _dialogueOptions = const [];
      if (_error == null && !_disposed) {
        _isFinished = true;
      }
      _notify();
    }
  }

  /// Lets the dialogue move on from the current line.
  ///
  /// Does nothing unless a line is currently waiting for the player.
  void advance() {
    final completer = _lineCompleter;
    if (completer == null || completer.isCompleted) {
      return;
    }
    _isWaitingForAdvance = false;
    completer.complete(true);
    _notify();
  }

  /// Selects the option at [index] from the current choice set.
  ///
  /// Disabled options cannot be selected.
  void choose(int index) {
    final completer = _choiceCompleter;
    if (completer == null || completer.isCompleted) {
      return;
    }
    if (index < 0 || index >= _dialogueOptions.length) {
      return;
    }
    if (!_dialogueOptions[index].isAvailable) {
      return;
    }

    _isAwaitingChoice = false;
    _choiceCompleter = null;
    _choiceOptions = const [];
    completer.complete(index);
    _notify();
  }

  @override
  Future<bool> onLineStart(DialogueLine line) {
    // Jenny's line pipeline registers the returned future without an error
    // handler, must throw synchronously.
    if (_disposed) {
      throw const _DialogueCancelled();
    }
    return _presentLine(line);
  }

  Future<bool> _presentLine(DialogueLine line) async {
    final message = DialogueMessage(
      text: line.text,
      role: line.character == null ? .narration : .character,
      speaker: line.character?.name,
      tags: List.unmodifiable(line.tags),
      markup: _markupSnapshot(line.attributes),
    );

    final delay = lineDelay;
    if (delay != null) {
      _isTyping = true;
      _notify();
      // Race against disposal so a view that goes away cannot keep the dialogue
      // alive while its delay future is suspended. Presentation failures must
      // not stop the dialogue (and must not leave Jenny's runner waiting on a
      // future that will never complete), so they are reported and ignored.
      try {
        await Future.any<void>([
          Future<void>.sync(() => delay(message)),
          _disposalSignal.future,
        ]);
      } catch (error, stackTrace) {
        if (!_disposed) {
          if (kDebugMode) debugger(message: 'Error would be swallowed in production: $error');
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'mitho',
              context: ErrorDescription(
                'while waiting for a dialogue line delay',
              ),
            ),
          );
        }
      }
      _isTyping = false;
      if (_disposed) {
        return Completer<bool>().future;
      }
    }

    _addMessage(message);

    final completer = Completer<bool>();
    _lineCompleter = completer;
    _isWaitingForAdvance = true;
    _notify();

    final result = await completer.future;
    if (_lineCompleter == completer) {
      _lineCompleter = null;
    }
    if (_disposed) {
      return Completer<bool>().future;
    }
    _isWaitingForAdvance = false;
    _notify();
    return result;
  }

  @override
  Future<int?> onChoiceStart(DialogueChoice choice) {
    if (_disposed) {
      throw const _DialogueCancelled();
    }

    _dialogueOptions = List.unmodifiable(choice.options);
    _choiceOptions = List.unmodifiable([
      for (var i = 0; i < choice.options.length; i++)
        DialogueChoiceOption(
          index: i,
          text: choice.options[i].text,
          isAvailable: choice.options[i].isAvailable,
          speaker: choice.options[i].character?.name,
          tags: List.unmodifiable(choice.options[i].tags),
          markup: _markupSnapshot(choice.options[i].attributes),
        ),
    ]);
    _isAwaitingChoice = true;

    final completer = Completer<int?>();
    _choiceCompleter = completer;
    _notify();
    return completer.future;
  }

  @override
  void onChoiceFinish(DialogueOption option) {
    if (_disposed) {
      throw const _DialogueCancelled();
    }

    _isAwaitingChoice = false;
    _choiceCompleter = null;
    _choiceOptions = const [];
    _dialogueOptions = const [];
    _addMessage(
      DialogueMessage(
        text: option.text,
        role: .playerChoice,
        speaker: option.character?.name,
        tags: List.unmodifiable(option.tags),
        markup: _markupSnapshot(option.attributes),
      ),
    );
    _notify();
  }

  @override
  void onNodeStart(Node node) {
    if (_disposed) {
      throw const _DialogueCancelled();
    }
    _nodeStack.add(_NodeFrame(node.title, {...node.tags}));
    _updateCurrentNode();
    _notify();
  }

  @override
  void onNodeFinish(Node node) {
    if (_disposed) {
      throw const _DialogueCancelled();
    }
    final finishedTags = {...node.tags};
    final index = _nodeStack.lastIndexWhere((frame) => frame.title == node.title);
    if (index >= 0) {
      _nodeStack.removeRange(index, _nodeStack.length);
    }
    if (_nodeStack.isNotEmpty) {
      _updateCurrentNode();
    } else {
      _currentNodeTitle = node.title;
      _currentNodeTags = finishedTags;
    }
    _notify();
  }

  @override
  void onDialogueFinish() {
    _isFinished = true;
    _notify();
  }

  @override
  void onCommand(UserDefinedCommand command) {
    if (_disposed) {
      throw const _DialogueCancelled();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _isTyping = false;
    lineDelay = null;

    final project = _project;
    if (project != null) {
      project.commands.clear();
      project.random = math.Random();
      // Impure functions cannot be handled, because it's captured while project
      // setup, we can only inform users to not write impure functions,
      // especially those writing to external.

      // Also: slow commands on the fly (awaiting something) could still run
      // its remaining parts, we have no way to deal with that. Bad luck if you
      // encountered this and has came here for solutions. Maybe adjust the
      // scripts timing or re-implement the slow command, you shall check for
      // [DialogueController.isDisposed] before and after every awaits. Or you could
      // separate the dialogue side effects and external side effects.
    }
    if (!_disposalSignal.isCompleted) {
      _disposalSignal.complete();
    }
    _lineCompleter = null;
    _choiceCompleter = null;

    // Shall not make lines or choices or any other stuffs progress after
    // disposal, to starve runner, because we cannot actually halt it.

    // start() function may be called later, starvation will cause it to hang
    // forever before this change. So we race the runner against disposal to
    // hopefully make that future still finishes after disposal to keep other
    // part of the project function normally.

    super.dispose();
  }

  void _updateCurrentNode() {
    if (_nodeStack.isEmpty) {
      _currentNodeTitle = null;
      _currentNodeTags = null;
      return;
    }
    final frame = _nodeStack.last;
    _currentNodeTitle = frame.title;
    _currentNodeTags = frame.tags;
  }

  void _addMessage(DialogueMessage message) {
    _messages.add(message);
    // Trim in batches so most controller notifications are append-only (the
    // chat view has an O(delta) fast path for those) and removal animations
    // happen rarely. With maxMessages = 500 the slack is 51 messages.
    final slack = maxMessages ~/ 10 + 1;
    if (_messages.length > maxMessages + slack) {
      final removed = _messages.length - maxMessages;
      _messages.removeRange(0, removed);
      _trimmedMessageCount += removed;
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  List<DialogueMarkupSpan> _markupSnapshot(List<MarkupAttribute> attributes) {
    return List.unmodifiable(
      attributes.map(DialogueMarkupSpan.fromAttribute),
    );
  }
}

/// Internal signal used to unwind Jenny's runner after [DialogueController]
/// has been disposed. It is swallowed by [DialogueController.start]. It could
/// be thrown from callbacks or parse loops.
final class _DialogueCancelled implements Exception {
  const _DialogueCancelled();
}

class _NodeFrame {
  const _NodeFrame(this.title, this.tags);

  final String title;
  final Map<String, String> tags;
}

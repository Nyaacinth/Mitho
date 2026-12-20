import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../controllers/dialogue_controller.dart';
import '../models/dialogue_save_data.dart';
import 'dialogue_script_loader.dart';

/// Loads dialogue scripts and owns the [DialogueController] created for them.
///
/// Loading can be restarted; stale in-flight loads are ignored by generation.
///
/// A ready controller is started only after the frame that follows the
/// notification of [controller], see [load].
///
/// [resumeFrom] would be consumed by the first controller.
class DialoguePageSession extends ChangeNotifier {
  new({
    required this.loader,
    DialogueSaveData? resumeFrom,
  }) {
    _resumeFrom = resumeFrom;
  }

  final DialogueScriptLoader loader;

  DialogueController? _controller;
  Object? _loadError;
  bool _isLoading = true;
  int _generation = 0;
  bool _disposed = false;
  DialogueSaveData? _resumeFrom;

  DialogueController? get controller => _controller;

  Object? get loadError => _loadError;

  bool get isLoading => _isLoading;

  Future<void> load({
    required String yarnHeaderPath,
    required List<String> yarnSourcePaths,
    required String entryNode,
    ProjectConfigurator? configureProject,
    int maxMessages = 500,
    bool notifyStart = true,
  }) async {
    final generation = ++_generation;
    _controller?.dispose();
    _controller = null;
    _isLoading = true;
    _loadError = null;
    if (notifyStart) {
      _notify();
    }
    if (_disposed) {
      return;
    }

    try {
      final scripts = await loader.load(
        headerPath: yarnHeaderPath,
        sourcePaths: yarnSourcePaths,
      );
      if (_disposed || generation != _generation) {
        return;
      }

      final resumeFrom = _resumeFrom;
      final controller = DialogueController(
        yarnSources: scripts.sources,
        entryNode: entryNode,
        resumeFrom: resumeFrom,
        configureProject: configureProject,
        maxMessages: maxMessages,
      );
      // Only the initial controller resumes the save. Restarting/replaying
      // the dialogue starts from the entry node, so a broken save cannot trap
      // the player in an error/restart loop.
      _resumeFrom = null;
      _controller = controller;
      _isLoading = false;
      _notify();
      // The notification above makes the page mount its DialogueChatView in
      // the next frame, and that view installs [DialogueController.lineDelay]
      // while mounting. Starting in the same task would deliver the first
      // line before the view can present it, so the first line would skip the
      // typing indicator that every other line gets. The parse loop only
      // yields on zero-delay timers, which run before that frame. So wait for
      // the frame, and only then start.
      await SchedulerBinding.instance.endOfFrame;
      // Restarted or disposed while waiting: this controller was already
      // disposed by [load] or [dispose], leave it alone.
      if (_disposed || !identical(_controller, controller)) {
        return;
      }
      unawaited(controller.start());
    } catch (error) {
      if (_disposed || generation != _generation) {
        return;
      }
      _loadError = error;
      _isLoading = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation += 1;
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}

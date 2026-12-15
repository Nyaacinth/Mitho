import 'dart:collection' show UnmodifiableListView;

import 'package:flutter/foundation.dart';

import '../controllers/dialogue_controller.dart';

/// A single change to apply to an animated message log.
sealed class const DialogueMessageSyncOperation();

/// Removes the message at [index].
final class const RemoveDialogueMessage(
  final int index,
  final DialogueMessage message,
) extends DialogueMessageSyncOperation;

/// Inserts the message at [index].
final class const InsertDialogueMessage(final int index) extends DialogueMessageSyncOperation;

/// The operations needed to bring a message log in sync with a controller.
@immutable
class const DialogueMessageSyncResult({
  required final List<DialogueMessageSyncOperation> operations,
  required final bool hasInsertions,
});

/// Keeps a local message list in sync with a [DialogueController].
///
/// This owns the incremental diffing and trimming logic used by the chat view.
/// It only computes operations; applying animations to an [AnimatedList] is the
/// caller's responsibility.
class DialogueMessageSync {
  DialogueMessageSync();

  final List<DialogueMessage> _messages = [];
  int? _syncedTrimmedCount;
  int _removingMessageCount = 0;

  /// Current messages in display order.
  List<DialogueMessage> get messages => UnmodifiableListView(_messages);

  /// Number of removals whose exit animation is still running.
  int get removingMessageCount => _removingMessageCount;

  /// Clears all local state, used when the controller is replaced.
  void reset() {
    _messages.clear();
    _syncedTrimmedCount = null;
    _removingMessageCount = 0;
  }

  /// Records the start of a removal animation.
  void beginRemovalAnimation() {
    _removingMessageCount++;
  }

  /// Records the end of a removal animation.
  void finishRemovalAnimation() {
    if (_removingMessageCount > 0) {
      _removingMessageCount--;
    }
  }

  /// Syncs the local log with [target] and returns the operations to apply.
  ///
  /// The controller's log only ever appends one message or removes a batch
  /// from the front, so [trimmedMessageCount] lets us apply that exact delta in
  /// O(delta) instead of rescanning the log on every notification. The
  /// identity-based prefix/suffix diff is kept as a fallback until the first
  /// sync (or after the controller is replaced).
  DialogueMessageSyncResult sync({
    required List<DialogueMessage> target,
    required int trimmedMessageCount,
  }) {
    final synced = _syncedTrimmedCount;
    if (synced != null) {
      final leadingRemovals = trimmedMessageCount - synced;
      final appends = target.length - (_messages.length - leadingRemovals);
      if (leadingRemovals >= 0 && leadingRemovals <= _messages.length && appends >= 0) {
        _syncedTrimmedCount = trimmedMessageCount;
        if (leadingRemovals == 0 && appends == 0) {
          return _emptyResult;
        }

        final operations = <DialogueMessageSyncOperation>[];
        // Remove from the end of the leading range so the earlier indices
        // stay valid for each subsequent removal.
        for (var index = leadingRemovals - 1; index >= 0; index--) {
          final message = _messages.removeAt(index);
          operations.add(RemoveDialogueMessage(index, message));
        }

        final start = _messages.length;
        for (var index = start; index < target.length; index++) {
          _messages.add(target[index]);
          operations.add(InsertDialogueMessage(index));
        }
        return DialogueMessageSyncResult(
          operations: List.unmodifiable(operations),
          hasInsertions: appends > 0,
        );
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
      _syncedTrimmedCount = trimmedMessageCount;
      return _emptyResult;
    }

    final operations = <DialogueMessageSyncOperation>[];

    // Remove from the end of the changed range so the earlier indices stay
    // valid for each subsequent removal.
    for (var index = _messages.length - suffix - 1; index >= prefix; index--) {
      final message = _messages.removeAt(index);
      operations.add(RemoveDialogueMessage(index, message));
    }

    for (var index = prefix; index < target.length - suffix; index++) {
      _messages.insert(index, target[index]);
      operations.add(InsertDialogueMessage(index));
    }

    _syncedTrimmedCount = trimmedMessageCount;
    return DialogueMessageSyncResult(
      operations: List.unmodifiable(operations),
      hasInsertions: prefix < target.length - suffix,
    );
  }
}

const _emptyResult = DialogueMessageSyncResult(
  operations: [],
  hasInsertions: false,
);

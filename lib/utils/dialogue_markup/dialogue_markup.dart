import 'package:flutter/foundation.dart';
import 'package:jenny/jenny.dart';

/// A snapshot of one Jenny markup attribute.
///
/// Jenny stores markup as ranges over the evaluated line text. Taking a
/// snapshot here keeps a chat message stable even if the same line is later
/// evaluated again in another dialogue run.
@immutable
class const DialogueMarkupSpan({
  required final String name,
  required final int start,
  required final int end,
  final Map<String, Object?> parameters = const {},
}) {
  factory fromAttribute(MarkupAttribute attribute) {
    return .new(
      name: attribute.name,
      start: attribute.start,
      end: attribute.end,
      parameters: Map<String, Object?>.unmodifiable(attribute.parameters),
    );
  }
}

/// A piece of dialogue content after markup has been parsed.
sealed class const DialogueContentNode();

/// Text with the markup spans that are active over this run of characters.
final class const DialogueTextNode({
  required final String text,

  /// Active markup for this text, ordered from outermost to innermost.
  final List<DialogueMarkupSpan> markup = const [],
}) extends DialogueContentNode;

/// A zero-width markup tag.
///
/// Also used for extension points such as inline images. The default
/// renderer ignores zero-width/embeds it has no builder for.
final class const DialogueZeroWidthNode({
  required final String name,
  final Map<String, Object?> parameters = const {},
}) extends DialogueContentNode;

/// Parsed, renderable dialogue content.
@immutable
class const DialogueContent(
  final List<DialogueContentNode> nodes,
) {
  bool get isEmpty => nodes.isEmpty;
}

/// Converts Jenny markup attributes into a flat sequence of text runs and
/// zero-width embeds.
///
/// The parser does not know how tags are rendered. Thus keeps the door open
/// for other renderers, block-level content, or non-Flutter output later.
class const DialogueMarkupParser() {
  DialogueContent parseLine(DialogueLine line) {
    return parse(
      line.text,
      [
        for (final attribute in line.attributes) DialogueMarkupSpan.fromAttribute(attribute),
      ],
    );
  }

  DialogueContent parse(String text, List<DialogueMarkupSpan> markup) {
    final entries = <_MarkupEntry>[];
    for (var index = 0; index < markup.length; index++) {
      final span = markup[index];
      if (span.start < 0 || span.end > text.length || span.start > span.end) {
        continue;
      }
      entries.add(_MarkupEntry(span, index));
    }

    if (entries.isEmpty) {
      return DialogueContent([
        if (text.isNotEmpty) DialogueTextNode(text: text),
      ]);
    }

    final positions = <int>{0, text.length};
    for (final entry in entries) {
      positions
        ..add(entry.span.start)
        ..add(entry.span.end);
    }
    final sortedPositions = positions.toList()..sort();

    final nodes = <DialogueContentNode>[];
    for (var i = 0; i < sortedPositions.length; i++) {
      final position = sortedPositions[i];

      // Emit zero-width tags before the text that starts at this position.
      for (final entry in entries) {
        final span = entry.span;
        if (span.start == span.end && span.start == position) {
          nodes.add(
            DialogueZeroWidthNode(name: span.name, parameters: span.parameters),
          );
        }
      }

      if (i == sortedPositions.length - 1) {
        continue;
      }
      final next = sortedPositions[i + 1];
      if (next <= position) {
        continue;
      }

      final active = <_MarkupEntry>[
        for (final entry in entries)
          if (entry.span.start <= position && entry.span.end >= next) entry,
      ]..sort(_compareEntries);

      nodes.add(
        DialogueTextNode(
          text: text.substring(position, next),
          markup: List<DialogueMarkupSpan>.unmodifiable(
            active.map((entry) => entry.span),
          ),
        ),
      );
    }

    return DialogueContent(List<DialogueContentNode>.unmodifiable(nodes));
  }
}

class const _MarkupEntry(final DialogueMarkupSpan span, final int index);

int _compareEntries(_MarkupEntry a, _MarkupEntry b) {
  final byStart = a.span.start.compareTo(b.span.start);
  if (byStart != 0) {
    return byStart;
  }
  final byEnd = b.span.end.compareTo(a.span.end);
  if (byEnd != 0) {
    return byEnd;
  }
  // Jenny emits inner tags before outer tags. When ranges are identical,
  // later attributes are the outer ones and must be applied first.
  return b.index.compareTo(a.index);
}

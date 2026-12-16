import 'dart:convert' show jsonDecode;

import 'dialogue_save_exception.dart';

/// A serializable snapshot of a dialogue in progress.
///
/// [variables] only accepts values Jenny can store [String], [num], and
/// [bool].
final class DialogueSaveData {
  new({
    required Map<String, Object?> variables,
    required String nodeTitle,
    required this.welcomeBackMessage,
  }) : schemaVersion = currentSchemaVersion,
       variables = _validateVariables(variables),
       nodeTitle = _validateNodeTitle(nodeTitle);

  /// The version of the on-disk format written by this app.
  static const currentSchemaVersion = 1;

  final int schemaVersion;

  /// Global Jenny variables, including node visit counts (`@NodeName`).
  final Map<String, Object> variables;

  /// The node to resume from. This must be a valid node title in the project.
  ///
  /// Saved [nodeTitle] is only checked for non-emptiness, causing DialogueError
  /// to be shown. Hopefully player would choose to restart after a few tries.
  final String nodeTitle;

  /// Message authored by the Yarn script and shown when the save is loaded.
  final String welcomeBackMessage;

  /// Decodes save data from a JSON string.
  ///
  /// Throws [DialogueSaveCorruptedException] when [source] is not valid JSON
  /// or does not contain a JSON object.
  ///
  /// Throws [DialogueSaveIncompatibleException] for unsupported schema
  /// versions and [DialogueSaveFormatException] for invalid fields.
  factory fromJsonString(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error, stackTrace) {
      throw DialogueSaveCorruptedException(
        'Save data is not valid JSON.',
        error,
        stackTrace,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const DialogueSaveCorruptedException(
        'Save data must be a JSON object.',
      );
    }
    return .fromJson(decoded);
  }

  /// Decodes save data from an already-decoded JSON object.
  factory fromJson(Map<String, dynamic> json) {
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion is! int) {
      throw const DialogueSaveFormatException(
        'schemaVersion',
        'Expected an integer.',
      );
    }
    if (schemaVersion != currentSchemaVersion) {
      throw DialogueSaveIncompatibleException(
        'Unsupported save format version $schemaVersion '
        '(expected $currentSchemaVersion).',
      );
    }

    final rawVariables = json['variables'];
    if (rawVariables is! Map<String, dynamic>) {
      throw const DialogueSaveFormatException(
        'variables',
        'Expected an object.',
      );
    }

    final nodeTitle = json['nodeTitle'];
    if (nodeTitle is! String) {
      throw const DialogueSaveFormatException(
        'nodeTitle',
        'Expected a string.',
      );
    }

    final welcomeBackMessage = json['welcomeBackMessage'];
    if (welcomeBackMessage is! String) {
      throw const DialogueSaveFormatException(
        'welcomeBackMessage',
        'Expected a string.',
      );
    }

    return .new(
      variables: rawVariables,
      nodeTitle: nodeTitle,
      welcomeBackMessage: welcomeBackMessage,
    );
  }

  /// Converts this save into a JSON-compatible map.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schemaVersion': schemaVersion,
      'variables': Map<String, Object>.from(variables),
      'nodeTitle': nodeTitle,
      'welcomeBackMessage': welcomeBackMessage,
    };
  }

  static Map<String, Object> _validateVariables(
    Map<String, Object?> variables,
  ) {
    final validated = <String, Object>{};
    for (final entry in variables.entries) {
      final value = entry.value;
      if (value is String || value is num || value is bool) {
        if (value is num && !value.isFinite) {
          throw DialogueSaveFormatException(
            'variables.${entry.key}',
            'Non-finite numbers cannot be saved.',
          );
        }
        validated[entry.key] = value!;
      } else {
        throw DialogueSaveFormatException(
          'variables.${entry.key}',
          'Unsupported value type ${value.runtimeType}. '
              'Jenny variables must be String, num, or bool.',
        );
      }
    }
    return Map<String, Object>.unmodifiable(validated);
  }

  static String _validateNodeTitle(String nodeTitle) {
    if (nodeTitle.isEmpty) {
      throw const DialogueSaveFormatException(
        'nodeTitle',
        'Expected a non-empty string.',
      );
    }
    return nodeTitle;
  }
}

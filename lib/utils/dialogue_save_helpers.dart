import 'dart:developer' show debugger;

import 'package:flutter/foundation.dart';

import '../models/dialogue_save_exception.dart';
import '../models/dialogue_save_store.dart';

/// Clears the save slot before starting a dialogue over.
///
/// Starting over is still better than being stuck on a bad save, so save
/// exceptions are ignored. Unexpected errors are reported and do not prevent
/// starting over either.
Future<void> clearSaveForStartOver(DialogueSaveStore? store) async {
  if (store == null) {
    return;
  }
  try {
    await store.clear();
  } on DialogueSaveException {
    // Starting over is still better than being stuck on a bad save.
  } catch (error, stackTrace) {
    if (kDebugMode) debugger(message: 'Error would be swallowed in production: $error');
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'mitho',
        context: ErrorDescription(
          'while clearing the save slot before starting over',
        ),
      ),
    );
  }
}

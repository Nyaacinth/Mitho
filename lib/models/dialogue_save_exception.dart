/// Errors that can occur while encoding, decoding, or persisting save data.
sealed class const DialogueSaveException(
  /// Description of the failure.
  final String message, [

  /// The underlying error, when one caused this exception.
  final Object? cause,

  /// The stack trace of the underlying error, when available.
  final StackTrace? stackTrace,
]) implements Exception {
  @override
  String toString() {
    final buffer = StringBuffer('$runtimeType: $message');
    if (cause != null) {
      buffer.write(' (caused by: $cause)');
    }
    return buffer.toString();
  }
}

/// The stored value exists but cannot be interpreted as save data.
final class const DialogueSaveCorruptedException(
  super.message, [
  super.cause,
  super.stackTrace,
]) extends DialogueSaveException;

/// The save data is structurally valid but not supported by this app version.
final class const DialogueSaveIncompatibleException(
  super.message, [
  super.cause,
  super.stackTrace,
]) extends DialogueSaveException;

/// A field in the save data has an invalid value.
final class DialogueSaveFormatException extends DialogueSaveException {
  const new(
    this.field,
    String message, [
    Object? cause,
    StackTrace? stackTrace,
  ]) : super(message, cause, stackTrace);

  /// The JSON field or path that failed validation.
  final String field;

  @override
  String toString() {
    final buffer = StringBuffer('$runtimeType: $field: $message');
    if (cause != null) {
      buffer.write(' (caused by: $cause)');
    }
    return buffer.toString();
  }
}

/// The save data could not be read from or written to persistent storage.
final class const DialogueSaveStorageException(
  super.message, [
  super.cause,
  super.stackTrace,
]) extends DialogueSaveException;

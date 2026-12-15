import 'package:flutter/services.dart' show rootBundle;

typedef DialogueStringLoader = Future<String> Function(String key);

/// The parsed scripts passed to [DialogueController].
class const DialogueScripts({required final List<String> sources});

/// Loads the Yarn header and source scripts.
///
/// The header file is stripped down to the contents of its `__Jenny_Header`
/// block before it is passed to Jenny.
class DialogueScriptLoader {
  const DialogueScriptLoader({this.loadString});

  final DialogueStringLoader? loadString;

  Future<String> _load(String key) {
    return (loadString ?? rootBundle.loadString)(key);
  }

  Future<DialogueScripts> load({
    required String headerPath,
    required List<String> sourcePaths,
  }) async {
    final sources = await Future.wait(
      [headerPath, ...sourcePaths].map(_load),
    );
    sources[0] = parseJennyHeader(sources[0]);
    return DialogueScripts(sources: List<String>.unmodifiable(sources));
  }
}

/// Extracts the contents of the `__Jenny_Header` Yarn node.
///
/// The upstream Yarn tooling needs this wrapper node to accept top-level
/// declarations, while Jenny expects those declarations without a node header.
String parseJennyHeader(String headerSource) {
  final re = RegExp(
    r'title\s*:\s*__Jenny_Header\s*'
    r'-{3,}\s*'
    r'(?<content>[\s\S]*?)'
    r'\s*={3,}',
  );

  final m = re.firstMatch(headerSource);
  if (m != null) {
    return m.namedGroup('content')!.trim();
  }
  throw ArgumentError(
    'Cannot find valid __Jenny_Header block in specified header file.',
  );
}

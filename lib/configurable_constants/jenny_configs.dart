const jennyConfigs = JennyConfigs(
  yarnHeaderPath: 'assets/dialogue/@header.yarn',
  yarnSourcePaths: ['assets/dialogue/@main.yarn'],
  entryNode: 'Start',
);

/// Jenny runtime configs
class const JennyConfigs({
  /// `__Jenny_Header` container, only the contents inside `__Jenny_Header`
  /// would be used.
  required final String yarnHeaderPath,

  /// Other Yarn Spinner scripts.
  required final List<String> yarnSourcePaths,

  /// Yarn Spinner starting point.
  required final String entryNode,
});

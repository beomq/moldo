enum AppEnvironment {
  prod,
  mock,
  test;

  static AppEnvironment parse(String value) {
    return switch (value) {
      'prod' => AppEnvironment.prod,
      'mock' => AppEnvironment.mock,
      'test' => AppEnvironment.test,
      _ => throw const FormatException(
          'Unsupported ENV value. Expected one of: prod, mock, test.',
        ),
    };
  }

  bool get usesFirebase => this == AppEnvironment.prod;

  void requireSupportedBuild({required bool isRelease}) {
    if (isRelease && this != AppEnvironment.prod) {
      throw StateError('Release builds require ENV=prod.');
    }
  }
}

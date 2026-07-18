import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/app_environment.dart';

void main() {
  group('AppEnvironment', () {
    test('parses only the exhaustive supported values', () {
      expect(AppEnvironment.parse('prod'), AppEnvironment.prod);
      expect(AppEnvironment.parse('mock'), AppEnvironment.mock);
      expect(AppEnvironment.parse('test'), AppEnvironment.test);

      for (final value in <String>['', 'Prod', 'dev', 'production', ' prod ']) {
        expect(
          () => AppEnvironment.parse(value),
          throwsA(isA<FormatException>()),
          reason: '"$value" must not silently select an environment',
        );
      }
    });

    test('release builds reject mock and test environments', () {
      expect(
        () => AppEnvironment.mock.requireSupportedBuild(isRelease: true),
        throwsStateError,
      );
      expect(
        () => AppEnvironment.test.requireSupportedBuild(isRelease: true),
        throwsStateError,
      );
      expect(
        () => AppEnvironment.prod.requireSupportedBuild(isRelease: true),
        returnsNormally,
      );
    });

    test('debug builds allow every declared environment', () {
      for (final environment in AppEnvironment.values) {
        expect(
          () => environment.requireSupportedBuild(isRelease: false),
          returnsNormally,
        );
      }
    });
  });
}

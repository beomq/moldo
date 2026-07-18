import 'package:sentry_flutter/sentry_flutter.dart';

/// Sentry 래퍼. main.dart에서 초기화 후 전역 사용.
class SentryService {
  static Future<void> init({
    required String dsn,
    required String environment,
    required String release,
  }) async {
    await SentryFlutter.init(
      (options) {
        options.dsn = dsn;
        options.environment = environment;
        options.release = release;
        options.tracesSampleRate = 0.1;
        options.attachScreenshot = false;
      },
    );
  }

  static void addBreadcrumb({
    required String message,
    required String category,
    Map<String, dynamic>? data,
  }) {
    Sentry.addBreadcrumb(
      Breadcrumb(
        message: message,
        category: category,
        data: data,
        timestamp: DateTime.now(),
      ),
    );
  }

  static Future<void> captureException(
    dynamic exception, {
    StackTrace? stackTrace,
    String? hint,
  }) async {
    await Sentry.captureException(exception, stackTrace: stackTrace);
  }
}

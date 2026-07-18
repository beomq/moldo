import 'dart:convert';
import 'dart:io';

void main(List<String> arguments) {
  try {
    final options = _Options.parse(arguments);
    final artifact = File(options.aab);
    if (FileSystemEntity.typeSync(artifact.path) != FileSystemEntityType.file ||
        artifact.lengthSync() == 0) {
      throw const _VerificationException('Android artifact is missing');
    }
    final expected = _normalizeDigest(options.expectedSha256);
    _verifyJarSignature(artifact.path);
    final certificate = _readCertificate(artifact.path);
    if (certificate.isDebug) {
      throw const _VerificationException(
        'Android artifact uses a debug certificate',
      );
    }
    if (certificate.sha256 != expected) {
      throw const _VerificationException(
        'Android artifact certificate SHA-256 mismatch',
      );
    }
    stdout.writeln(
      jsonEncode(<String, Object>{
        'ok': true,
        'artifact': artifact.absolute.path,
        'certificateSha256': _redactDigest(certificate.sha256),
      }),
    );
  } on _VerificationException catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  } on ProcessException {
    stderr.writeln('Android artifact verification tool is unavailable');
    exitCode = 69;
  } catch (_) {
    stderr.writeln('Android artifact verification failed');
    exitCode = 70;
  }
}

void _verifyJarSignature(String artifact) {
  final result = Process.runSync('jarsigner', <String>[
    '-J-Duser.language=en',
    '-J-Duser.country=US',
    '-verify',
    '-verbose',
    '-certs',
    artifact,
  ]);
  final output = '${result.stdout}\n${result.stderr}';
  if (result.exitCode != 0 ||
      !output.contains('jar verified.') ||
      output.contains('This jar contains unsigned entries')) {
    throw const _VerificationException(
      'Android artifact signature verification failed',
    );
  }
}

_Certificate _readCertificate(String artifact) {
  final result = Process.runSync('keytool', <String>[
    '-J-Duser.language=en',
    '-J-Duser.country=US',
    '-printcert',
    '-jarfile',
    artifact,
  ]);
  if (result.exitCode != 0) {
    throw const _VerificationException(
      'Android artifact certificate is missing',
    );
  }
  final output = result.stdout as String;
  final fingerprints = RegExp(
    r'^\s*SHA256:\s*([0-9A-Fa-f:]+)\s*$',
    multiLine: true,
  )
      .allMatches(output)
      .map((match) => _normalizeDigest(match.group(1)!))
      .toSet();
  if (fingerprints.length != 1) {
    throw const _VerificationException(
      'Android artifact must have exactly one signing identity',
    );
  }
  final owners = RegExp(
    r'^Owner:\s*(.+)$',
    multiLine: true,
  ).allMatches(output).map((match) => match.group(1)!).toList();
  if (owners.length != 1) {
    throw const _VerificationException(
      'Android artifact must have exactly one signing identity',
    );
  }
  return _Certificate(
    sha256: fingerprints.single,
    isDebug: RegExp(
      r'(^|,)\s*CN=Android Debug(,|$)',
      caseSensitive: false,
    ).hasMatch(owners.single),
  );
}

String _normalizeDigest(String value) {
  final normalized = value.replaceAll(':', '').toUpperCase();
  if (!RegExp(r'^[0-9A-F]{64}$').hasMatch(normalized)) {
    throw const _VerificationException(
      'Expected Android certificate SHA-256 is invalid',
    );
  }
  return normalized;
}

String _redactDigest(String digest) =>
    '${digest.substring(0, 8)}...${digest.substring(digest.length - 8)}';

final class _Certificate {
  const _Certificate({required this.sha256, required this.isDebug});

  final String sha256;
  final bool isDebug;
}

final class _Options {
  const _Options({required this.aab, required this.expectedSha256});

  final String aab;
  final String expectedSha256;

  static _Options parse(List<String> arguments) {
    if (arguments.length != 4 ||
        arguments[0] != '--aab' ||
        arguments[2] != '--expected-sha256' ||
        arguments[1].isEmpty ||
        arguments[3].isEmpty) {
      throw const _VerificationException(
        'usage: verify_android_artifact.dart '
        '--aab PATH --expected-sha256 HEX',
      );
    }
    return _Options(aab: arguments[1], expectedSha256: arguments[3]);
  }
}

final class _VerificationException implements Exception {
  const _VerificationException(this.message);

  final String message;
}

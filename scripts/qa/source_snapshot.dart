import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

const _approvedOwnershipSha256 =
    '85143e6e5afe00c2e1124f4eaf82021260513606b38f2151ab88f6873f8e5e64';
const _canonicalOwnership =
    '.omo/plans/moldo-release-readiness-audit-owned-ranges.yaml';
const _canonicalPlan = '.omo/plans/moldo-release-readiness-audit.md';
const _productCheckpoint = 'b1b9398';
const _requiredCaptureHead = 'bb49da3412872c115c1f9457aef017f2b4a97ea1';
const _baselineVersion = 5;

Future<void> main(List<String> arguments) async {
  try {
    final invocation = _Invocation.parse(arguments);
    if (invocation.help) {
      stdout.write(_usage);
      return;
    }

    final result = switch (invocation.command) {
      'validate-ownership' => await _validateOwnershipCommand(invocation),
      'capture' => await _captureCommand(invocation),
      'export' => await _exportCommand(invocation),
      'verify-patch' => await _verifyPatchCommand(invocation),
      'apply-patch' => await _applyPatchCommand(invocation),
      _ => throw _SnapshotFailure(
          'unknown_command',
          'Unknown command: ${invocation.command}',
        ),
    };
    stdout.writeln(jsonEncode(<String, Object?>{'ok': true, ...result}));
  } on _SnapshotFailure catch (error) {
    stderr.writeln(jsonEncode(<String, Object?>{
      'ok': false,
      'error': error.code,
      'message': error.message,
    }));
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln(jsonEncode(<String, Object?>{
      'ok': false,
      'error': 'malformed_input',
      'message': error.message,
    }));
    exitCode = 1;
  } catch (error) {
    stderr.writeln(jsonEncode(<String, Object?>{
      'ok': false,
      'error': 'internal_error',
      'message': error.toString(),
    }));
    exitCode = 1;
  }
}

const _usage = '''
Usage: dart run scripts/qa/source_snapshot.dart <command> [options]

Commands:
  validate-ownership --root DIR --ownership FILE [--expected-sha256 HEX]
  capture --root DIR --output DIR --ownership FILE [--expected-sha256 HEX]
  export --baseline DIR --output DIR [--patch FILE ...]
  verify-patch --baseline DIR --candidate DIR --ownership FILE --task ID --output FILE
  apply-patch --root DIR --baseline DIR --patch FILE
''';

final class _SnapshotFailure implements Exception {
  const _SnapshotFailure(this.code, this.message);

  final String code;
  final String message;
}

final class _Invocation {
  _Invocation(this.command, this.options, {this.help = false});

  factory _Invocation.parse(List<String> arguments) {
    if (arguments.isEmpty || arguments.singleOrNull == '--help') {
      return _Invocation('', <String, List<String>>{}, help: true);
    }
    if (arguments.first.startsWith('-')) {
      throw const _SnapshotFailure(
        'usage_error',
        'A command must be the first argument.',
      );
    }

    final command = arguments.first;
    final allowed = switch (command) {
      'validate-ownership' => <String>{
          '--root',
          '--ownership',
          '--expected-sha256',
        },
      'capture' => <String>{
          '--root',
          '--output',
          '--ownership',
          '--expected-sha256',
        },
      'export' => <String>{'--baseline', '--output', '--patch'},
      'verify-patch' => <String>{
          '--baseline',
          '--candidate',
          '--ownership',
          '--task',
          '--output',
        },
      'apply-patch' => <String>{'--root', '--baseline', '--patch'},
      _ =>
        throw _SnapshotFailure('unknown_command', 'Unknown command: $command'),
    };

    final options = <String, List<String>>{};
    for (var index = 1; index < arguments.length; index += 2) {
      final option = arguments[index];
      if (!allowed.contains(option)) {
        throw _SnapshotFailure('unknown_argument', 'Unknown argument: $option');
      }
      if (index + 1 >= arguments.length ||
          arguments[index + 1].startsWith('--')) {
        throw _SnapshotFailure('usage_error', 'Missing value for $option');
      }
      if (option != '--patch' && options.containsKey(option)) {
        throw _SnapshotFailure('usage_error', 'Duplicate argument: $option');
      }
      options.putIfAbsent(option, () => <String>[]).add(arguments[index + 1]);
    }

    final required = switch (command) {
      'validate-ownership' => <String>{'--root', '--ownership'},
      'capture' => <String>{'--root', '--output', '--ownership'},
      'export' => <String>{'--baseline', '--output'},
      'verify-patch' => <String>{
          '--baseline',
          '--candidate',
          '--ownership',
          '--task',
          '--output',
        },
      'apply-patch' => <String>{'--root', '--baseline', '--patch'},
      _ => const <String>{},
    };
    final missing = required.where((option) => !options.containsKey(option));
    if (missing.isNotEmpty) {
      throw _SnapshotFailure(
        'usage_error',
        'Missing required argument(s): ${missing.join(', ')}',
      );
    }
    return _Invocation(command, options);
  }

  final String command;
  final Map<String, List<String>> options;
  final bool help;

  String one(String name) => options[name]!.single;

  String? optional(String name) => options[name]?.singleOrNull;

  List<String> many(String name) => options[name] ?? const <String>[];
}

extension<T> on List<T> {
  T? get singleOrNull => length == 1 ? single : null;
}

Future<Map<String, Object?>> _validateOwnershipCommand(
  _Invocation invocation,
) async {
  final root = _directory(invocation.one('--root'));
  final ownershipFile = _fileFromRoot(root, invocation.one('--ownership'));
  var expected = invocation.optional('--expected-sha256');
  if (p.normalize(p.relative(ownershipFile.path, from: root.path)) ==
      _canonicalOwnership) {
    if (expected != null && expected != _approvedOwnershipSha256) {
      throw const _SnapshotFailure(
        'immutable_manifest',
        'The canonical ownership digest cannot be overridden.',
      );
    }
    expected = _approvedOwnershipSha256;
  }
  final ownership = _Ownership.load(
    ownershipFile,
    expectedSha256: expected,
  );
  ownership.validateAgainst(root);
  return <String, Object?>{
    'command': 'validate-ownership',
    'tasks': ownership.tasks.length,
    'sha256': ownership.sha256,
  };
}

Future<Map<String, Object?>> _captureCommand(_Invocation invocation) async {
  final root = _directory(invocation.one('--root'));
  final output = _absoluteFromRoot(root, invocation.one('--output'));
  final ownershipFile = _fileFromRoot(root, invocation.one('--ownership'));
  var expected = invocation.optional('--expected-sha256');
  if (expected == null &&
      p.normalize(p.relative(ownershipFile.path, from: root.path)) ==
          _canonicalOwnership) {
    expected = _approvedOwnershipSha256;
  }
  if (p.normalize(p.relative(ownershipFile.path, from: root.path)) ==
          _canonicalOwnership &&
      expected != _approvedOwnershipSha256) {
    throw const _SnapshotFailure(
      'immutable_manifest',
      'The canonical ownership digest cannot be overridden.',
    );
  }
  final ownershipPath = _ownedPath(
    p.posix.joinAll(p.split(p.relative(ownershipFile.path, from: root.path))),
    'ownership path',
  );

  if (FileSystemEntity.typeSync(output.path) != FileSystemEntityType.notFound) {
    throw _SnapshotFailure(
      'output_exists',
      'Capture output already exists: ${output.path}',
    );
  }

  final lock = _RepoLock.acquire(root);
  try {
    final git = _Git(root);
    final head = (await git.text(<String>['rev-parse', 'HEAD'])).trim();
    final ownership = _Ownership.load(
      ownershipFile,
      expectedSha256: expected,
    );
    ownership.validateAgainst(root);
    final ownershipBytes = ownershipFile.readAsBytesSync();
    if (_sha256(ownershipBytes) != ownership.sha256) {
      throw const _SnapshotFailure(
        'live_mutation',
        'Ownership manifest changed during capture validation.',
      );
    }
    final planFile = _safeFile(root, ownership.planPath);
    if (!planFile.existsSync()) {
      throw _SnapshotFailure(
        'missing_plan',
        'Ownership plan is missing: ${ownership.planPath}',
      );
    }
    final planBytes = planFile.readAsBytesSync();
    final checkpoint =
        ownershipPath == _canonicalOwnership ? _productCheckpoint : head;
    if (ownershipPath == _canonicalOwnership &&
        (ownership.planPath != _canonicalPlan ||
            head != _requiredCaptureHead)) {
      throw const _SnapshotFailure(
        'stale_checkpoint',
        'Canonical source capture must bind the approved plan and checkpoint.',
      );
    }
    final inventory = await _CaptureInventory.collect(root, ownership, git);
    final entries = inventory.entries;
    final temporary = Directory(
      '${output.path}.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
    );
    temporary.createSync(recursive: true);
    try {
      final filesRoot = Directory(p.join(temporary.path, 'files'))
        ..createSync();
      for (final entry in entries) {
        _copyEntry(root, filesRoot, entry);
      }

      final trackedPatch = await git.bytes(<String>[
        'diff',
        '--binary',
        '--full-index',
        'HEAD',
        '--',
      ]);
      File(p.join(temporary.path, 'head-to-baseline.git.patch'))
          .writeAsBytesSync(
        trackedPatch,
        flush: true,
      );
      final headPatch = File(p.join(temporary.path, 'head-to-baseline.patch'));
      _writeJson(
        headPatch,
        <String, Object?>{
          'schema_version': 1,
          'head': head,
          'tracked_git_patch_sha256': _sha256(trackedPatch),
          'untracked': entries
              .where((entry) => !entry.tracked)
              .map((entry) => <String, Object?>{
                    ...entry.toJson(),
                    'content_base64': base64Encode(
                      _entityBytes(
                        _safeEntity(root, entry.path).path,
                        entry.entityType,
                      ),
                    ),
                  })
              .toList(),
        },
      );

      final protected = await _captureProtectedHunks(git, entries);
      final protectedRanges = <String, List<_LineRange>>{
        for (final entry in protected.entries)
          entry.key: entry.value
              .map(
                (range) => _LineRange(range['start']!, range['count']!),
              )
              .toList(),
      };
      final protectedFile =
          File(p.join(temporary.path, 'protected-hunks.json'));
      _writeJson(
        protectedFile,
        <String, Object?>{
          'schema_version': 1,
          'paths': _protectedHunksToJson(protectedRanges),
        },
      );
      File(p.join(temporary.path, 'ownership.yaml'))
          .writeAsBytesSync(ownershipBytes, flush: true);
      final inventoryBytes = _inventoryNul(entries);
      File(p.join(temporary.path, 'inventory.nul'))
          .writeAsBytesSync(inventoryBytes, flush: true);

      final sourceChecksum = _sourceChecksum(entries);
      final inventoryDigest = _sha256(inventoryBytes);
      final acceptedChain = _emptyAcceptedChain;
      final protectedDigest = _sha256(protectedFile.readAsBytesSync());
      final classificationsDigest =
          _pathClassificationsDigest(inventory.classifications);
      final headGitPatchDigest = _sha256(trackedPatch);
      final headPatchDigest = _sha256(headPatch.readAsBytesSync());
      final captureDigest = _captureDigest(
        head: head,
        checkpoint: checkpoint,
        planPath: ownership.planPath,
        planSha256: _sha256(planBytes),
        ownershipSha256: ownership.sha256,
        ownershipPath: ownershipPath,
        inventoryNulSha256: inventoryDigest,
        sourceChecksum: sourceChecksum,
        pathClassificationsSha256: classificationsDigest,
        protectedHunksSha256: protectedDigest,
        headGitPatchSha256: headGitPatchDigest,
        headPatchSha256: headPatchDigest,
        acceptedChainSha256: acceptedChain,
      );
      final stableInventory =
          await _CaptureInventory.collect(root, ownership, git);
      if (!inventory.sameAs(stableInventory) ||
          (await git.text(<String>['rev-parse', 'HEAD'])).trim() != head ||
          !_bytesEqual(ownershipBytes, ownershipFile.readAsBytesSync()) ||
          !_bytesEqual(planBytes, planFile.readAsBytesSync())) {
        throw const _SnapshotFailure(
          'live_mutation',
          'Source inventory changed during capture.',
        );
      }
      final manifest = File(p.join(temporary.path, 'manifest.json'));
      _writeJson(
        manifest,
        <String, Object?>{
          'schema_version': 2,
          'baseline_version': _baselineVersion,
          'head': head,
          'checkpoint': checkpoint,
          'plan_path': ownership.planPath,
          'plan_sha256': _sha256(planBytes),
          'ownership_path': ownershipPath,
          'ownership_sha256': ownership.sha256,
          'source_checksum': sourceChecksum,
          'inventory_nul_sha256': inventoryDigest,
          'path_classifications_sha256': classificationsDigest,
          'path_classifications':
              inventory.classifications.map((entry) => entry.toJson()).toList(),
          'accepted_chain_sha256': acceptedChain,
          'protected_hunks_sha256': protectedDigest,
          'head_to_baseline_git_patch_sha256': headGitPatchDigest,
          'head_to_baseline_patch_sha256': headPatchDigest,
          'capture_digest': captureDigest,
          'ignored_plan_owned': inventory.ignoredPlanOwned,
          'nested_repositories': inventory.nestedRepositories,
          'nested_git_policy':
              'recursive tracked and nonignored untracked bytes; nested .git metadata excluded',
          'files': entries.map((entry) => entry.toJson()).toList(),
        },
      );
      final finalInventory =
          await _CaptureInventory.collect(root, ownership, git);
      if (!inventory.sameAs(finalInventory) ||
          !_bytesEqual(ownershipBytes, ownershipFile.readAsBytesSync()) ||
          !_bytesEqual(planBytes, planFile.readAsBytesSync())) {
        manifest.deleteSync();
        throw const _SnapshotFailure(
          'live_mutation',
          'Source inventory changed before capture publication.',
        );
      }
      output.parent.createSync(recursive: true);
      temporary.renameSync(output.path);
      return <String, Object?>{
        'command': 'capture',
        'files': entries.length,
        'source_checksum': sourceChecksum,
        'capture_digest': captureDigest,
        'accepted_chain_sha256': acceptedChain,
        'ownership_sha256': ownership.sha256,
        'path_classifications_sha256': classificationsDigest,
      };
    } catch (_) {
      if (temporary.existsSync()) {
        temporary.deleteSync(recursive: true);
      }
      rethrow;
    }
  } finally {
    lock.close();
  }
}

Future<Map<String, Object?>> _exportCommand(_Invocation invocation) async {
  final baseline = _SnapshotView.load(_directory(invocation.one('--baseline')));
  final output = Directory(p.absolute(invocation.one('--output')));
  if (FileSystemEntity.typeSync(output.path) != FileSystemEntityType.notFound) {
    throw _SnapshotFailure(
      'output_exists',
      'Export output already exists: ${output.path}',
    );
  }
  final temporary = Directory(
      '${output.path}.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}');
  temporary.createSync(recursive: true);
  try {
    for (final entry in baseline.entries) {
      _copyEntry(baseline.filesRoot, temporary, entry);
    }

    var checksum = baseline.sourceChecksum;
    var acceptedChain = baseline.acceptedChainSha256;
    var protectedHunks = baseline.protectedHunks;
    var protectedHunksSha256 = baseline.protectedHunksSha256;
    final trackedByPath = <String, bool>{
      for (final entry in baseline.entries) entry.path: entry.tracked,
    };
    final accepted = <String>[];
    for (final patchPath in invocation.many('--patch')) {
      final patch = _VerifiedPatch.load(File(p.absolute(patchPath)));
      if (patch.ownershipSha256 != baseline.ownershipSha256) {
        throw const _SnapshotFailure(
          'ownership_digest_mismatch',
          'Patch ownership digest does not match the frozen baseline.',
        );
      }
      if (patch.preimageManifestSha256 != checksum) {
        throw _SnapshotFailure(
          'patch_order_mismatch',
          'Patch ${patch.taskId} does not follow the current export state.',
        );
      }
      if (patch.baselineCaptureDigest != baseline.baselineCaptureDigest ||
          patch.ownershipPath != baseline.ownershipPath) {
        throw const _SnapshotFailure(
          'provenance_mismatch',
          'Patch provenance does not match the frozen baseline.',
        );
      }
      if (patch.preimageChainSha256 != acceptedChain) {
        throw const _SnapshotFailure(
          'patch_order_mismatch',
          'Patch accepted-chain preimage does not match.',
        );
      }
      if (patch.protectedHunksSha256 != protectedHunksSha256 ||
          !_protectedHunksEqual(
            patch.protectedHunks,
            protectedHunks,
          )) {
        throw const _SnapshotFailure(
          'protected_hunks_mismatch',
          'Patch protected-hunk map does not match the frozen baseline.',
        );
      }
      _assertPatchPreimages(temporary, patch);
      protectedHunks = _advanceProtectedHunks(
        temporary,
        patch,
        protectedHunks,
      );
      protectedHunksSha256 = _protectedHunksDigest(protectedHunks);
      _applyChangesWithoutTransaction(temporary, patch.changes);
      for (final change in patch.changes) {
        if (change.resultSha256 == null) {
          trackedByPath.remove(change.path);
        } else {
          trackedByPath.putIfAbsent(change.path, () => false);
        }
      }
      final actual = _checksumFromExpectedResult(patch);
      if (actual != patch.resultManifestSha256) {
        throw const _SnapshotFailure(
          'malformed_patch',
          'Patch result manifest checksum is inconsistent.',
        );
      }
      checksum = patch.resultManifestSha256;
      final patchDigest =
          _sha256(File(p.absolute(patchPath)).readAsBytesSync());
      acceptedChain = _extendAcceptedChain(acceptedChain, patchDigest);
      accepted.add(patchDigest);
    }

    final entries = _entriesFromDirectory(
      temporary,
      trackedByPath: trackedByPath,
    );
    final actualChecksum = _sourceChecksum(entries);
    if (actualChecksum != checksum) {
      throw _SnapshotFailure(
        'manifest_mismatch',
        'Exported source checksum $actualChecksum did not match $checksum.',
      );
    }
    final classificationsByPath = <String, _PathClassification>{
      for (final classification in baseline.pathClassifications)
        classification.path: classification,
    };
    final entriesByPath = <String, _FileEntry>{
      for (final entry in entries) entry.path: entry,
    };
    classificationsByPath.removeWhere((path, classification) =>
        _isSnapshotSourceClass(classification.kind) &&
        !entriesByPath.containsKey(path));
    for (final entry in entries) {
      final previous = classificationsByPath[entry.path];
      classificationsByPath[entry.path] = _PathClassification(
        path: entry.path,
        kind: previous?.kind ?? _ownedSourceClass,
        sha256: entry.sha256,
        size: entry.size,
        mode: entry.mode,
        tracked: entry.tracked,
        entityType: entry.entityType,
      );
    }
    final pathClassifications = classificationsByPath.values.toList()
      ..sort((left, right) => left.path.compareTo(right.path));
    final pathClassificationsSha256 =
        _pathClassificationsDigest(pathClassifications);
    _writeJson(
      File(p.join(temporary.path, '.source-snapshot.json')),
      <String, Object?>{
        'schema_version': 2,
        'baseline_version': _baselineVersion,
        'head': baseline.head,
        'checkpoint': baseline.checkpoint,
        'plan_path': baseline.planPath,
        'plan_sha256': baseline.planSha256,
        'ownership_path': baseline.ownershipPath,
        'ownership_sha256': baseline.ownershipSha256,
        'baseline_capture_digest': baseline.baselineCaptureDigest,
        'source_checksum': checksum,
        'inventory_nul_sha256': _sha256(_inventoryNul(entries)),
        'path_classifications_sha256': pathClassificationsSha256,
        'path_classifications':
            pathClassifications.map((entry) => entry.toJson()).toList(),
        'accepted_chain_sha256': acceptedChain,
        'accepted_patch_sha256': accepted,
        'protected_hunks_sha256': protectedHunksSha256,
        'protected_hunks': _protectedHunksToJson(protectedHunks),
        'files': entries.map((entry) => entry.toJson()).toList(),
      },
    );
    output.parent.createSync(recursive: true);
    temporary.renameSync(output.path);
    return <String, Object?>{
      'command': 'export',
      'files': entries.length,
      'patches': accepted.length,
      'source_checksum': checksum,
      'accepted_chain_sha256': acceptedChain,
    };
  } catch (_) {
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
    rethrow;
  }
}

Future<Map<String, Object?>> _verifyPatchCommand(_Invocation invocation) async {
  final baseline = _SnapshotView.load(_directory(invocation.one('--baseline')));
  final candidate = _directory(invocation.one('--candidate'));
  final ownershipFile = File(p.absolute(invocation.one('--ownership')));
  if (!ownershipFile.existsSync()) {
    throw const _SnapshotFailure(
      'missing_ownership',
      'Ownership manifest does not exist.',
    );
  }
  final ownershipBytes = ownershipFile.readAsBytesSync();
  final ownershipDigest = _sha256(ownershipBytes);
  if (ownershipDigest != baseline.ownershipSha256) {
    throw const _SnapshotFailure(
      'ownership_digest_mismatch',
      'Ownership manifest differs from the frozen capture.',
    );
  }
  final ownership = _Ownership.load(
    ownershipFile,
    expectedSha256: baseline.ownershipSha256,
  );
  final taskId = invocation.one('--task');
  final task = ownership.tasks[taskId];
  if (task == null) {
    throw _SnapshotFailure('unknown_task', 'Unknown task: $taskId');
  }

  final candidateEntries = _entriesFromDirectory(candidate);
  final candidateByPath = <String, _FileEntry>{
    for (final entry in candidateEntries) entry.path: entry,
  };
  final baselineByPath = <String, _FileEntry>{
    for (final entry in baseline.entries) entry.path: entry,
  };
  final allPaths = <String>{...baselineByPath.keys, ...candidateByPath.keys}
      .toList()
    ..sort();
  final changes = <_PatchChange>[];
  for (final path in allPaths) {
    final before = baselineByPath[path];
    final after = candidateByPath[path];
    if (before?.sha256 == after?.sha256 && before?.mode == after?.mode) {
      continue;
    }
    _rejectForbiddenOrchestrationPatchPath(path);
    if (path == baseline.ownershipPath) {
      throw const _SnapshotFailure(
        'immutable_manifest',
        'The frozen ownership manifest cannot be changed by a task patch.',
      );
    }
    final rule = task.ruleFor(path, existedAtBaseline: before != null);
    if (rule == null) {
      throw _SnapshotFailure(
        'path_not_owned',
        'Task $taskId does not own $path.',
      );
    }
    if (before != null && rule.selector != null) {
      if (after != null && before.entityType != after.entityType) {
        throw _SnapshotFailure(
          'out_of_range_change',
          'Entity type change to $path exceeds its selected range.',
        );
      }
      if (after != null && before.mode != after.mode) {
        final ranges = _selectorIntervals(
          baseline.file(path),
          rule.selector!,
        ).map((range) => range.toLines(baseline.file(path).readAsBytesSync()));
        if (!_coversWholeFile(
            ranges.toList(), baseline.file(path).readAsBytesSync())) {
          throw _SnapshotFailure(
            'out_of_range_change',
            'Mode change to $path exceeds its selected range.',
          );
        }
      }
      _verifySelectedChange(
        path: path,
        before: baseline.file(path),
        after: after == null ? null : _safeFile(candidate, path),
        selector: rule.selector!,
        protectedHunks: baseline.protectedHunks[path] ?? const <_LineRange>[],
      );
    }
    changes.add(_PatchChange(
      path: path,
      preimageSha256: before?.sha256,
      resultSha256: after?.sha256,
      mode: after?.mode,
      contentBase64: after == null
          ? null
          : base64Encode(_entityBytes(
              _safeEntity(candidate, path).path,
              after.entityType,
            )),
      entityType: after?.entityType,
    ));
  }
  if (changes.isEmpty) {
    throw const _SnapshotFailure(
        'empty_patch', 'No source changes were found.');
  }

  final resultChecksum = _sourceChecksum(candidateEntries);
  final patch = <String, Object?>{
    'schema_version': 1,
    'task_id': taskId,
    'ownership_sha256': ownership.sha256,
    'ownership_path': baseline.ownershipPath,
    'baseline_capture_digest': baseline.baselineCaptureDigest,
    'preimage_manifest_sha256': baseline.sourceChecksum,
    'preimage_chain_sha256': baseline.acceptedChainSha256,
    'result_manifest_sha256': resultChecksum,
    'protected_hunks_sha256': baseline.protectedHunksSha256,
    'protected_hunks': _protectedHunksToJson(baseline.protectedHunks),
    'preimages': baseline.entries.map((entry) => entry.toJson()).toList(),
    'changes': changes.map((change) => change.toJson()).toList(),
  };
  final output = File(p.absolute(invocation.one('--output')));
  _writeJsonAtomic(output, patch);
  return <String, Object?>{
    'command': 'verify-patch',
    'task': taskId,
    'changes': changes.length,
    'preimage_manifest_sha256': baseline.sourceChecksum,
    'result_manifest_sha256': resultChecksum,
  };
}

Future<Map<String, Object?>> _applyPatchCommand(_Invocation invocation) async {
  final root = _directory(invocation.one('--root'));
  final patchFile = File(p.absolute(invocation.one('--patch')));
  final patchArtifactBytes = patchFile.readAsBytesSync();
  final patch = _VerifiedPatch.load(patchFile);
  final baseline = _SnapshotView.load(_directory(invocation.one('--baseline')));
  _validatePatchAgainstTrustedBaseline(patch, baseline);
  _rejectForbiddenOrchestrationPatchPaths(patch.changes);
  final patchArtifactSha256 = _sha256(patchArtifactBytes);
  if (!_bytesEqual(patchArtifactBytes, patchFile.readAsBytesSync())) {
    throw const _SnapshotFailure(
      'live_mutation',
      'Patch artifact changed while it was being loaded.',
    );
  }
  final lock = _RepoLock.acquire(root);
  final journal =
      File(p.join(lock.gitDirectory.path, 'source-snapshot-journal.json'));
  final records = <_TransactionRecord>[];
  final preservedOrchestrationPaths = <String>{};
  var committed = 0;
  try {
    _recoverInterruptedTransaction(root, journal);
    preservedOrchestrationPaths.addAll(
      _assertPatchPreimages(root, patch, baseline: baseline),
    );
    _validatePatchForApply(root, patch);
    final transactionId = '$pid-${DateTime.now().microsecondsSinceEpoch}';
    for (final change in patch.changes) {
      final destination = _safeEntity(root, change.path).path;
      final directory = p.dirname(destination);
      final basename = p.basename(destination);
      final staged = p.join(
        directory,
        '.$basename.source-snapshot-stage-$transactionId',
      );
      final backup = p.join(
        directory,
        '.$basename.source-snapshot-backup-$transactionId',
      );
      if (_entityType(staged) != null || _entityType(backup) != null) {
        throw const _SnapshotFailure(
          'transaction_collision',
          'A transaction staging path already exists.',
        );
      }
      if (change.resultSha256 != null) {
        final bytes = change.resultBytes;
        if (_sha256(bytes) != change.resultSha256) {
          throw _SnapshotFailure(
            'malformed_patch',
            'Result payload hash mismatch for ${change.path}.',
          );
        }
        _writeEntity(staged, change.entityType!, bytes, change.mode!);
      }
      records.add(_TransactionRecord(
        path: change.path,
        destination: destination,
        staged: staged,
        backup: backup,
        hadPreimage: change.preimageSha256 != null,
      ));
    }
    _writeTransactionJournal(journal, records, committed, null);
    preservedOrchestrationPaths.addAll(
      _assertPatchPreimages(root, patch, baseline: baseline),
    );
    final failAfter = int.tryParse(
      Platform.environment['SOURCE_SNAPSHOT_FAIL_AFTER_RENAMES'] ?? '',
    );
    for (var index = 0; index < patch.changes.length; index++) {
      preservedOrchestrationPaths.addAll(
        _assertPatchPreimages(
          root,
          patch,
          baseline: baseline,
          ignoredPaths:
              patch.changes.take(index).map((change) => change.path).toSet(),
        ),
      );
      final change = patch.changes[index];
      final record = records[index];
      _writeTransactionJournal(journal, records, committed, index);
      if (record.hadPreimage) {
        _renameEntity(record.destination, record.backup);
      }
      if (change.resultSha256 != null) {
        _renameEntity(record.staged, record.destination);
      }
      if (Platform.environment['SOURCE_SNAPSHOT_CRASH_POINT'] ==
          'after_destination_rename_before_journal') {
        exit(86);
      }
      committed++;
      _writeTransactionJournal(journal, records, committed, null);
      if (failAfter != null && committed >= failAfter) {
        throw const _SnapshotFailure(
          'injected_interruption',
          'Apply interruption was injected after an atomic rename.',
        );
      }
    }

    for (final change in patch.changes) {
      final destination = _safeEntity(root, change.path).path;
      if (change.resultSha256 == null) {
        if (_entityType(destination) != null) {
          throw _SnapshotFailure(
            'apply_verification_failed',
            'Deleted path still exists: ${change.path}.',
          );
        }
      } else if (_entityType(destination) != change.entityType ||
          _sha256(_entityBytes(destination, change.entityType!)) !=
              change.resultSha256 ||
          change.entityType == 'file' &&
              File(destination).statSync().mode & 0xFFF != change.mode) {
        throw _SnapshotFailure(
          'apply_verification_failed',
          'Applied bytes did not match for ${change.path}.',
        );
      }
    }
    final receipt = File(p.join(
      lock.gitDirectory.path,
      'source-snapshot-receipts',
      '$patchArtifactSha256.json',
    ));
    _writeJsonAtomic(receipt, <String, Object?>{
      'schema_version': 1,
      'task_id': patch.taskId,
      'patch_sha256': patchArtifactSha256,
      'baseline_capture_digest': patch.baselineCaptureDigest,
      'preimage_manifest_sha256': patch.preimageManifestSha256,
      'result_manifest_sha256': patch.resultManifestSha256,
      'preserved_orchestration_paths': preservedOrchestrationPaths.toList()
        ..sort(),
      'completed_at_utc': DateTime.now().toUtc().toIso8601String(),
    });
    _writeTransactionJournal(
      journal,
      records,
      committed,
      null,
      complete: true,
    );
    for (final record in records) {
      _deleteEntity(record.backup);
      _deleteEntity(record.staged);
    }
    if (journal.existsSync()) {
      journal.deleteSync();
    }
    return <String, Object?>{
      'command': 'apply-patch',
      'task': patch.taskId,
      'changes': patch.changes.length,
      'result_manifest_sha256': patch.resultManifestSha256,
      'receipt': receipt.path,
      'preserved_orchestration_paths': preservedOrchestrationPaths.toList()
        ..sort(),
    };
  } catch (_) {
    if (journal.existsSync()) {
      _recoverInterruptedTransaction(root, journal);
    } else {
      _rollbackTransaction(records, committed, null);
    }
    rethrow;
  } finally {
    lock.close();
  }
}

final class _Ownership {
  _Ownership(this.sha256, this.planPath, this.tasks);

  factory _Ownership.load(File file, {String? expectedSha256}) {
    if (!file.existsSync()) {
      throw _SnapshotFailure(
        'missing_ownership',
        'Ownership manifest does not exist: ${file.path}',
      );
    }
    final bytes = file.readAsBytesSync();
    final digest = _sha256(bytes);
    if (expectedSha256 != null && digest != expectedSha256) {
      throw _SnapshotFailure(
        'ownership_digest_mismatch',
        'Ownership digest $digest does not match the approved digest.',
      );
    }
    final source = utf8.decode(bytes, allowMalformed: false);
    _rejectUnsupportedYamlTags(source);
    _rejectDuplicateYamlKeys(source);
    final Object? parsed;
    try {
      parsed = loadYaml(source);
    } catch (error) {
      throw _SnapshotFailure(
          'malformed_yaml', 'Invalid ownership YAML: $error');
    }
    final root = _stringMap(parsed, 'ownership root');
    _onlyKeys(
      root,
      const <String>{'schema_version', 'plan', 'policy', 'tasks'},
      'ownership root',
    );
    if (root['schema_version'] != 1) {
      throw const _SnapshotFailure(
        'unsupported_schema',
        'Ownership schema_version must be 1.',
      );
    }
    final planPath = _ownedPath(root['plan'], 'ownership plan');
    final policy = _stringMap(root['policy'], 'policy');
    _onlyKeys(
      policy,
      const <String>{
        'forbid_globs',
        'forbid_ellipsis',
        'existing_selector_types',
        'new_path_types',
        'anchors',
      },
      'policy',
    );
    if (policy['forbid_globs'] != true || policy['forbid_ellipsis'] != true) {
      throw const _SnapshotFailure(
        'invalid_policy',
        'Ownership policy must forbid globs and ellipses.',
      );
    }
    final selectorTypes = _stringList(
      policy['existing_selector_types'],
      'policy existing_selector_types',
    );
    final newPathTypes =
        _stringList(policy['new_path_types'], 'policy new_path_types');
    final anchors = _stringMap(policy['anchors'], 'policy anchors');
    if (!_sameStringSet(selectorTypes, _selectorKeys) ||
        !_sameStringSet(newPathTypes, const <String>{
          'new_files',
          'new_files_under',
          'prior_task_files',
        }) ||
        anchors['BOF'] != 'byte_offset_0' ||
        anchors['EOF'] != 'byte_length_at_capture' ||
        anchors.length != 2) {
      throw const _SnapshotFailure(
        'invalid_policy',
        'Ownership policy selector, path, and anchor types must be canonical.',
      );
    }
    final tasksMap = _stringMap(root['tasks'], 'tasks');
    if (tasksMap.isEmpty) {
      throw const _SnapshotFailure(
        'empty_tasks',
        'Ownership manifest must contain at least one task.',
      );
    }
    final tasks = <String, _OwnershipTask>{};
    for (final entry in tasksMap.entries) {
      if (!RegExp(r'^\d+$').hasMatch(entry.key)) {
        throw _SnapshotFailure(
            'invalid_task_id', 'Invalid task id: ${entry.key}');
      }
      tasks[entry.key] = _OwnershipTask.parse(entry.key, entry.value);
    }
    final taskNumbers = tasks.keys.map(int.parse).toList()..sort();
    for (var index = 0; index < taskNumbers.length; index++) {
      if (taskNumbers[index] != index + 1) {
        throw const _SnapshotFailure(
          'task_count_mismatch',
          'Ownership task ids must be contiguous from 1.',
        );
      }
    }
    for (final task in tasks.values) {
      for (final prior in task.priorFiles) {
        final priorNumber = int.tryParse(prior.fromTask);
        final taskNumber = int.tryParse(task.id);
        if (priorNumber == null ||
            taskNumber == null ||
            priorNumber >= taskNumber ||
            !tasks.containsKey(prior.fromTask)) {
          throw _SnapshotFailure(
            'broken_prior_task_reference',
            'Task ${task.id} has invalid prior task ${prior.fromTask}.',
          );
        }
        if (!tasks[prior.fromTask]!.creates(prior.path)) {
          throw _SnapshotFailure(
            'broken_prior_task_reference',
            'Task ${prior.fromTask} does not create ${prior.path}.',
          );
        }
      }
    }
    return _Ownership(digest, planPath, tasks);
  }

  final String sha256;
  final String planPath;
  final Map<String, _OwnershipTask> tasks;

  Iterable<String> get exactReferencedPaths sync* {
    for (final task in tasks.values) {
      yield* task.existing.map((entry) => entry.path);
      yield* task.newFiles;
      yield* task.priorFiles.map((entry) => entry.path);
    }
  }

  void validateAgainst(Directory root) {
    for (final task in tasks.values) {
      for (final existing in task.existing) {
        final file = _safeFile(root, existing.path);
        if (!file.existsSync()) {
          throw _SnapshotFailure(
            'missing_existing_path',
            'Existing ownership path is missing: ${existing.path}',
          );
        }
        _selectorIntervals(file, existing.selector);
      }
    }
  }
}

final class _OwnershipTask {
  _OwnershipTask({
    required this.id,
    required this.existing,
    required this.newFiles,
    required this.newFilesUnder,
    required this.priorFiles,
  });

  factory _OwnershipTask.parse(String id, Object? value) {
    final map = _stringMap(value, 'task $id');
    _onlyKeys(
      map,
      const <String>{
        'existing',
        'new_files',
        'new_files_under',
        'prior_task_files',
      },
      'task $id',
    );
    final existing = _objectList(map['existing'], 'task $id existing')
        .map((entry) => _OwnedExisting.parse(entry, 'task $id existing'))
        .toList();
    final newFiles = _pathList(map['new_files'], 'task $id new_files');
    final newFilesUnder =
        _pathList(map['new_files_under'], 'task $id new_files_under')
            .map((path) => path.endsWith('/') ? path : '$path/')
            .toList();
    final priorFiles = _objectList(
      map['prior_task_files'],
      'task $id prior_task_files',
    )
        .map((entry) => _PriorFile.parse(entry, 'task $id prior_task_files'))
        .toList();
    if (existing.isEmpty &&
        newFiles.isEmpty &&
        newFilesUnder.isEmpty &&
        priorFiles.isEmpty) {
      throw _SnapshotFailure('empty_task', 'Task $id owns no paths.');
    }
    final exactPaths = <String>[
      ...existing.map((entry) => entry.path),
      ...newFiles,
      ...priorFiles.map((entry) => entry.path),
    ];
    if (exactPaths.toSet().length != exactPaths.length ||
        newFilesUnder.toSet().length != newFilesUnder.length) {
      throw _SnapshotFailure(
        'duplicate_path',
        'Task $id contains a duplicate owned path.',
      );
    }
    for (final prefix in newFilesUnder) {
      if (exactPaths.any((path) => path.startsWith(prefix)) ||
          newFilesUnder.any(
            (other) => other != prefix && other.startsWith(prefix),
          )) {
        throw _SnapshotFailure(
          'overlapping_path',
          'Task $id contains overlapping owned path prefixes.',
        );
      }
    }
    return _OwnershipTask(
      id: id,
      existing: existing,
      newFiles: newFiles,
      newFilesUnder: newFilesUnder,
      priorFiles: priorFiles,
    );
  }

  final String id;
  final List<_OwnedExisting> existing;
  final List<String> newFiles;
  final List<String> newFilesUnder;
  final List<_PriorFile> priorFiles;

  bool creates(String path) =>
      newFiles.contains(path) || newFilesUnder.any(path.startsWith);

  _PathRule? ruleFor(String path, {required bool existedAtBaseline}) {
    for (final item in existing) {
      if (item.path == path) {
        return _PathRule(item.selector);
      }
    }
    for (final item in priorFiles) {
      if (item.path == path) {
        return _PathRule(item.selector);
      }
    }
    if (newFiles.contains(path) || newFilesUnder.any(path.startsWith)) {
      if (existedAtBaseline && !priorFiles.any((item) => item.path == path)) {
        return null;
      }
      return const _PathRule(null);
    }
    return null;
  }
}

final class _PathRule {
  const _PathRule(this.selector);

  final _Selector? selector;
}

final class _OwnedExisting {
  _OwnedExisting(this.path, this.selector);

  factory _OwnedExisting.parse(Object? value, String context) {
    final map = _stringMap(value, context);
    _onlyKeys(map, <String>{'path', ..._selectorKeys}, context);
    final path = _ownedPath(map['path'], '$context path');
    return _OwnedExisting(path, _Selector.parse(map, context));
  }

  final String path;
  final _Selector selector;
}

final class _PriorFile {
  _PriorFile(this.path, this.fromTask, this.selector);

  factory _PriorFile.parse(Object? value, String context) {
    final map = _stringMap(value, context);
    _onlyKeys(map, <String>{'path', 'from_task', ..._selectorKeys}, context);
    final path = _ownedPath(map['path'], '$context path');
    final fromTask = map['from_task'];
    if (fromTask is! String || fromTask.isEmpty) {
      throw _SnapshotFailure(
        'invalid_prior_task_reference',
        '$context requires a string from_task.',
      );
    }
    return _PriorFile(path, fromTask, _Selector.parse(map, context));
  }

  final String path;
  final String fromTask;
  final _Selector selector;
}

const _selectorKeys = <String>{
  'ast_symbols',
  'yaml_keys',
  'json_pointers',
  'plist_keys',
  'anchors',
};

final class _Selector {
  _Selector(this.kind, this.value);

  factory _Selector.parse(Map<String, Object?> map, String context) {
    final present = _selectorKeys.where(map.containsKey).toList();
    if (present.length != 1) {
      throw _SnapshotFailure(
        'invalid_selector',
        '$context must contain exactly one selector type.',
      );
    }
    final kind = present.single;
    if (kind == 'anchors') {
      final anchors = _stringMap(map[kind], '$context anchors');
      _onlyKeys(anchors, const <String>{'start', 'end'}, '$context anchors');
      if (anchors.length != 2 ||
          anchors['start'] is! String ||
          anchors['end'] is! String) {
        throw _SnapshotFailure(
          'invalid_selector',
          '$context anchors require string start and end.',
        );
      }
      return _Selector(kind, anchors);
    }
    final values = kind == 'json_pointers'
        ? _stringListAllowEmpty(map[kind], '$context $kind')
        : _stringList(map[kind], '$context $kind');
    if (values.isEmpty) {
      throw _SnapshotFailure(
        'invalid_selector',
        '$context $kind cannot be empty.',
      );
    }
    if (values.toSet().length != values.length) {
      throw _SnapshotFailure(
        'duplicate_selector',
        '$context $kind contains a duplicate selector.',
      );
    }
    return _Selector(kind, values);
  }

  final String kind;
  final Object value;
}

void _rejectDuplicateYamlKeys(String source) {
  final seen = <String, Set<String>>{};
  final stack = <({int indent, String key})>[];
  final sequenceIndexes = <int, int>{};
  for (final rawLine in const LineSplitter().convert(source)) {
    if (rawLine.trim().isEmpty || rawLine.trimLeft().startsWith('#')) continue;
    final indent = rawLine.length - rawLine.trimLeft().length;
    var content = rawLine.trimLeft();
    if (content.startsWith('- ')) {
      sequenceIndexes[indent] = (sequenceIndexes[indent] ?? -1) + 1;
      content = content.substring(2);
    }
    while (stack.isNotEmpty && stack.last.indent >= indent) {
      stack.removeLast();
    }
    sequenceIndexes.removeWhere((level, _) => level > indent);
    final keyMatch = RegExp(
      r'''^(?:["']([^"']+)["']|([^:#{}]+))\s*:''',
    ).firstMatch(content);
    if (keyMatch != null) {
      final key = (keyMatch.group(1) ?? keyMatch.group(2)!).trim();
      final parent = <String>[
        for (final item in stack) item.key,
        for (final entry in sequenceIndexes.entries)
          '${entry.key}[${entry.value}]',
      ].join('/');
      final keys = seen.putIfAbsent(parent, () => <String>{});
      if (!keys.add(key)) {
        throw _SnapshotFailure(
          parent == 'tasks' ? 'duplicate_task_id' : 'duplicate_yaml_key',
          'Duplicate YAML key $key under $parent.',
        );
      }
      final remainder = content.substring(keyMatch.end).trim();
      if (remainder.isEmpty) stack.add((indent: indent, key: key));
    }
    for (final inline in RegExp(r'\{([^{}]*)\}').allMatches(content)) {
      final inlineKeys = <String>{};
      for (final part in inline.group(1)!.split(',')) {
        final match = RegExp(
          r'''^\s*(?:["']([^"']+)["']|([^:]+))\s*:''',
        ).firstMatch(part);
        if (match == null) continue;
        final key = (match.group(1) ?? match.group(2)!).trim();
        if (!inlineKeys.add(key)) {
          throw _SnapshotFailure(
            'duplicate_yaml_key',
            'Duplicate inline YAML key $key.',
          );
        }
      }
    }
  }
}

void _rejectUnsupportedYamlTags(String source) {
  for (final rawLine in const LineSplitter().convert(source)) {
    final content = _yamlContentBeforeComment(rawLine);
    if (RegExp(r'(^|[\s\[\]{},:])![!A-Za-z0-9_]').hasMatch(content)) {
      throw const _SnapshotFailure(
        'unsupported_yaml_tag',
        'Ownership YAML tags are forbidden.',
      );
    }
  }
}

String _yamlContentBeforeComment(String line) {
  var singleQuoted = false;
  var doubleQuoted = false;
  var escaped = false;
  for (var index = 0; index < line.length; index++) {
    final character = line[index];
    if (doubleQuoted && escaped) {
      escaped = false;
      continue;
    }
    if (doubleQuoted && character == r'\') {
      escaped = true;
    } else if (!doubleQuoted && character == "'") {
      singleQuoted = !singleQuoted;
    } else if (!singleQuoted && character == '"') {
      doubleQuoted = !doubleQuoted;
    } else if (!singleQuoted && !doubleQuoted && character == '#') {
      return line.substring(0, index);
    }
  }
  return line;
}

bool _sameStringSet(List<String> values, Set<String> expected) =>
    values.length == expected.length && values.toSet().containsAll(expected);

List<_ByteRange> _selectorIntervals(File file, _Selector selector) {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw _SnapshotFailure(
      'unsupported_selector_entity',
      'Structured selectors require a regular file: ${file.path}',
    );
  }
  final bytes = file.readAsBytesSync();
  final text = utf8.decode(bytes, allowMalformed: false);
  final ranges = switch (selector.kind) {
    'anchors' => _anchorRanges(text, selector.value as Map<String, Object?>),
    'ast_symbols' => _astRanges(
        file.path,
        text,
        selector.value as List<String>,
      ),
    'yaml_keys' => _yamlRanges(text, selector.value as List<String>),
    'json_pointers' => _jsonRanges(text, selector.value as List<String>),
    'plist_keys' => _plistRanges(text, selector.value as List<String>),
    _ => throw _SnapshotFailure(
        'invalid_selector',
        'Unsupported selector: ${selector.kind}',
      ),
  };
  if (ranges.isEmpty) {
    throw _SnapshotFailure(
      'unresolved_selector',
      'No selector ranges resolved in ${file.path}.',
    );
  }
  return ranges
      .map(
        (range) => _ByteRange(
          utf8.encode(text.substring(0, range.start)).length,
          utf8.encode(text.substring(0, range.end)).length,
        ),
      )
      .toList();
}

List<_ByteRange> _anchorRanges(
  String text,
  Map<String, Object?> anchors,
) {
  final startToken = anchors['start']! as String;
  final endToken = anchors['end']! as String;
  final start = startToken == 'BOF' ? 0 : text.indexOf(startToken);
  if (start < 0) {
    throw _SnapshotFailure(
      'unresolved_anchor',
      'Start anchor was not found: $startToken',
    );
  }
  final end = endToken == 'EOF'
      ? text.length
      : text.indexOf(
          endToken, start + (startToken == 'BOF' ? 0 : startToken.length));
  if (end < 0) {
    throw _SnapshotFailure(
      'unresolved_anchor',
      'End anchor was not found: $endToken',
    );
  }
  final inclusiveEnd = endToken == 'EOF' ? end : end + endToken.length;
  if (inclusiveEnd < start) {
    throw const _SnapshotFailure(
      'invalid_anchor_order',
      'End anchor occurs before start anchor.',
    );
  }
  return <_ByteRange>[_ByteRange(start, inclusiveEnd)];
}

List<_ByteRange> _astRanges(String path, String text, List<String> symbols) {
  if (!path.endsWith('.dart')) {
    return _genericDeclarationRanges(text, symbols);
  }
  final parsed =
      parseString(content: text, path: path, throwIfDiagnostics: false);
  final found = <String, _ByteRange>{};
  for (final declaration in parsed.unit.declarations) {
    if (declaration is FunctionDeclaration) {
      found[declaration.name.lexeme] =
          _ByteRange(declaration.offset, declaration.end);
    } else if (declaration is ClassDeclaration) {
      final className = declaration.name.lexeme;
      found[className] = _ByteRange(declaration.offset, declaration.end);
      for (final member in declaration.members) {
        if (member is MethodDeclaration) {
          found['$className.${member.name.lexeme}'] =
              _ByteRange(member.offset, member.end);
        }
      }
    } else if (declaration is EnumDeclaration) {
      found[declaration.name.lexeme] =
          _ByteRange(declaration.offset, declaration.end);
    } else if (declaration is MixinDeclaration) {
      found[declaration.name.lexeme] =
          _ByteRange(declaration.offset, declaration.end);
    }
  }
  return symbols.map((symbol) {
    final range = found[symbol];
    if (range == null) {
      throw _SnapshotFailure(
        'unresolved_ast_symbol',
        'AST symbol $symbol was not found in $path.',
      );
    }
    return range;
  }).toList();
}

List<_ByteRange> _genericDeclarationRanges(String text, List<String> symbols) {
  return symbols.map((symbol) {
    final bare = symbol.split('.').last;
    final match = RegExp(
      '(?:class|struct|enum|protocol|func)\\s+${RegExp.escape(bare)}\\b',
    ).firstMatch(text);
    if (match == null) {
      throw _SnapshotFailure(
        'unresolved_ast_symbol',
        'Structured symbol $symbol was not found.',
      );
    }
    final brace = text.indexOf('{', match.end);
    if (brace < 0) {
      return _ByteRange(match.start, match.end);
    }
    return _ByteRange(
        match.start, _matchingDelimiter(text, brace, '{', '}') + 1);
  }).toList();
}

List<_ByteRange> _yamlRanges(String text, List<String> keys) {
  try {
    loadYaml(text);
  } catch (error) {
    throw _SnapshotFailure('malformed_yaml', 'Invalid selected YAML: $error');
  }
  final lines = _linesWithOffsets(text);
  return keys.map((key) {
    final segments = key.split('.');
    var minimumIndent = -1;
    var startIndex = -1;
    var searchFrom = 0;
    for (final segment in segments) {
      var found = -1;
      for (var index = searchFrom; index < lines.length; index++) {
        final line = lines[index].text;
        final indent = line.length - line.trimLeft().length;
        if (indent <= minimumIndent && startIndex >= 0) {
          break;
        }
        if (RegExp('^\\s{${minimumIndent + 1},}${RegExp.escape(segment)}\\s*:')
            .hasMatch(line)) {
          found = index;
          minimumIndent = indent;
          break;
        }
      }
      if (found < 0) {
        if (segments.length == 1) {
          final commented = lines.indexWhere(
            (line) => RegExp(
              '^\\s*#\\s*${RegExp.escape(segment)}\\s*:',
            ).hasMatch(line.text),
          );
          if (commented >= 0) {
            startIndex = commented;
            minimumIndent = lines[commented].text.length -
                lines[commented].text.trimLeft().length;
            searchFrom = commented + 1;
            continue;
          }
        }
        throw _SnapshotFailure(
          'unresolved_yaml_key',
          'YAML key $key was not found.',
        );
      }
      startIndex = found;
      searchFrom = found + 1;
    }
    var endIndex = lines.length;
    for (var index = startIndex + 1; index < lines.length; index++) {
      final line = lines[index].text;
      if (line.trim().isEmpty) {
        continue;
      }
      final indent = line.length - line.trimLeft().length;
      if (indent <= minimumIndent) {
        endIndex = index;
        break;
      }
    }
    return _ByteRange(
      lines[startIndex].start,
      endIndex == lines.length ? text.length : lines[endIndex].start,
    );
  }).toList();
}

List<_ByteRange> _jsonRanges(String text, List<String> pointers) {
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (error) {
    throw _SnapshotFailure('malformed_json', 'Invalid selected JSON: $error');
  }
  return pointers.map((pointer) {
    if (pointer.isEmpty) {
      return _ByteRange(0, text.length);
    }
    if (!pointer.startsWith('/')) {
      throw _SnapshotFailure(
          'invalid_json_pointer', 'Invalid JSON pointer: $pointer');
    }
    Object? current = decoded;
    var searchFrom = 0;
    _ByteRange? range;
    for (final encoded in pointer.substring(1).split('/')) {
      final segment = encoded.replaceAll('~1', '/').replaceAll('~0', '~');
      if (current is Map<String, dynamic> && current.containsKey(segment)) {
        current = current[segment];
      } else if (current is List<Object?>) {
        final index = int.tryParse(segment);
        if (index == null || index < 0 || index >= current.length) {
          throw _SnapshotFailure(
            'unresolved_json_pointer',
            'JSON pointer was not found: $pointer',
          );
        }
        current = current[index];
      } else {
        throw _SnapshotFailure(
          'unresolved_json_pointer',
          'JSON pointer was not found: $pointer',
        );
      }
      final keyToken = jsonEncode(segment);
      final keyOffset = text.indexOf(keyToken, searchFrom);
      if (keyOffset < 0) {
        throw _SnapshotFailure(
          'unresolved_json_pointer',
          'JSON pointer text was not found: $pointer',
        );
      }
      final colon = text.indexOf(':', keyOffset + keyToken.length);
      final valueStart = _skipWhitespace(text, colon + 1);
      final valueEnd = _jsonValueEnd(text, valueStart);
      range = _ByteRange(keyOffset, valueEnd);
      searchFrom = valueStart;
    }
    return range!;
  }).toList();
}

List<_ByteRange> _plistRanges(String text, List<String> keys) {
  return keys.map((key) {
    if (key == 'ROOT') {
      return _ByteRange(0, text.length);
    }
    final token = '<key>${RegExp.escape(key)}</key>';
    final match = RegExp(token).firstMatch(text);
    if (match == null) {
      throw _SnapshotFailure(
        'unresolved_plist_key',
        'Plist key $key was not found.',
      );
    }
    final valueStart = _skipWhitespace(text, match.end);
    final valueEnd = _xmlElementEnd(text, valueStart);
    return _ByteRange(match.start, valueEnd);
  }).toList();
}

void _verifySelectedChange({
  required String path,
  required File before,
  required File? after,
  required _Selector selector,
  required List<_LineRange> protectedHunks,
}) {
  final beforeBytes = before.readAsBytesSync();
  final beforeRanges = _selectorIntervals(before, selector)
      .map((range) => range.toLines(beforeBytes))
      .toList();
  if (after == null) {
    if (!_coversWholeFile(beforeRanges, beforeBytes)) {
      throw _SnapshotFailure(
        'out_of_range_change',
        'Deleting $path exceeds its selected range.',
      );
    }
    return;
  }
  final afterBytes = after.readAsBytesSync();
  final afterRanges = _selectorIntervals(after, selector)
      .map((range) => range.toLines(afterBytes))
      .toList();
  final hunks = _diffHunks(before, after);
  for (final hunk in hunks) {
    final oldAllowed = _rangeContained(hunk.oldRange, beforeRanges);
    final newAllowed = _rangeContained(hunk.newRange, afterRanges);
    if (!oldAllowed || !newAllowed) {
      final touchesProtected = protectedHunks.any(hunk.oldRange.intersects);
      throw _SnapshotFailure(
        touchesProtected ? 'protected_user_hunk' : 'out_of_range_change',
        'Change to $path is outside the frozen selector.',
      );
    }
  }
}

List<_DiffHunk> _diffHunks(File before, File after) {
  final result = Process.runSync(
    'git',
    <String>[
      'diff',
      '--no-index',
      '--unified=0',
      '--no-ext-diff',
      '--',
      before.path,
      after.path,
    ],
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  if (result.exitCode != 0 && result.exitCode != 1) {
    throw _SnapshotFailure(
      'git_failed',
      'git diff failed with exit ${result.exitCode}: ${result.stderr}',
    );
  }
  final output = result.stdout! as String;
  final hunks = <_DiffHunk>[];
  final expression =
      RegExp(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@', multiLine: true);
  for (final match in expression.allMatches(output)) {
    hunks.add(_DiffHunk(
      _LineRange(
        int.parse(match.group(1)!),
        int.parse(match.group(2) ?? '1'),
      ),
      _LineRange(
        int.parse(match.group(3)!),
        int.parse(match.group(4) ?? '1'),
      ),
    ));
  }
  if (hunks.isEmpty &&
      !_bytesEqual(before.readAsBytesSync(), after.readAsBytesSync())) {
    return <_DiffHunk>[
      _DiffHunk(
        _LineRange(1, _lineCount(before.readAsBytesSync())),
        _LineRange(1, _lineCount(after.readAsBytesSync())),
      ),
    ];
  }
  return hunks;
}

Future<Map<String, List<Map<String, int>>>> _captureProtectedHunks(
  _Git git,
  List<_FileEntry> entries,
) async {
  final protected = <String, List<Map<String, int>>>{};
  final entriesByPath = <String, _FileEntry>{
    for (final entry in entries) entry.path: entry,
  };
  final modifiedPaths = _splitNull(await git.bytes(<String>[
    'diff',
    '--name-only',
    '-z',
    'HEAD',
    '--',
  ]));
  for (final path in modifiedPaths) {
    final entry = entriesByPath[path];
    if (entry == null) continue;
    final result = await git.text(<String>[
      'diff',
      '--unified=0',
      '--no-ext-diff',
      'HEAD',
      '--',
      path,
    ]);
    for (final line in const LineSplitter().convert(result)) {
      if (line.startsWith('@@ ')) {
        final match = RegExp(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@')
            .firstMatch(line);
        if (match != null) {
          protected.putIfAbsent(path, () => <Map<String, int>>[]).add(
            <String, int>{
              'start': int.parse(match.group(3)!).clamp(1, 0x7FFFFFFF),
              'count': int.parse(match.group(4) ?? '1'),
            },
          );
        }
      }
    }
    if (!protected.containsKey(path)) {
      protected[path] = <Map<String, int>>[
        <String, int>{
          'start': 1,
          'count': _lineCount(_entityBytes(
            _safeEntity(git.root, path).path,
            entry.entityType,
          )),
        },
      ];
    }
  }
  for (final entry in entries.where((entry) => !entry.tracked)) {
    protected[entry.path] = <Map<String, int>>[
      <String, int>{
        'start': 1,
        'count': _lineCount(_entityBytes(
          _safeEntity(git.root, entry.path).path,
          entry.entityType,
        )),
      },
    ];
  }
  return protected;
}

const _ownedSourceClass = 'owned-source';
const _protectedUserClass = 'protected-user';
const _secretLocalClass = 'secret-local';
const _generatedClass = 'generated';
const _evidenceClass = 'evidence';
const _unrelatedProjectClass = 'unrelated-project';

const _pathClasses = <String>{
  _ownedSourceClass,
  _protectedUserClass,
  _secretLocalClass,
  _generatedClass,
  _evidenceClass,
  _unrelatedProjectClass,
};

bool _isSnapshotSourceClass(String value) =>
    value == _ownedSourceClass || value == _protectedUserClass;

String? _excludedPathClass(String path) {
  final normalized = path.replaceAll('\\', '/');
  if (normalized == 'android/app/src/main/res/values/strings.xml') {
    return _secretLocalClass;
  }
  if (normalized == 'cmux-remote' || normalized.startsWith('cmux-remote/')) {
    return _unrelatedProjectClass;
  }
  if (normalized == '.omo/evidence' ||
      normalized.startsWith('.omo/evidence/')) {
    return _evidenceClass;
  }
  const generatedRoots = <String>[
    '.git/',
    '.dart_tool/',
    '.idea/',
    '.vscode/',
    '.omc/',
    'build/',
    'coverage/',
    'node_modules/',
    'functions/node_modules/',
    'ios/Pods/',
    'ios/.symlinks/',
    'android/.gradle/',
    'android/app/.cxx/',
  ];
  if (normalized == 'analyze_out.txt' || normalized == 'test_out.txt') {
    return _generatedClass;
  }
  if (normalized == '.source-snapshot.json' ||
      normalized.startsWith('.source-snapshot-transaction-')) {
    return _generatedClass;
  }
  if (generatedRoots.any(normalized.startsWith) ||
      normalized.split('/').any((segment) => segment == '.DS_Store')) {
    return _generatedClass;
  }
  return null;
}

final class _PathClassification {
  _PathClassification({
    required this.path,
    required this.kind,
    required this.sha256,
    required this.size,
    required this.mode,
    required this.tracked,
    required this.entityType,
  });

  factory _PathClassification.fromJson(Object? value) {
    final map = _stringMap(value, 'path classification');
    _onlyKeys(
      map,
      const <String>{
        'path',
        'class',
        'sha256',
        'size',
        'mode',
        'tracked',
        'entity_type',
      },
      'path classification',
    );
    final kind = _requiredString(map, 'class');
    final tracked = map['tracked'];
    final entityType = _requiredString(map, 'entity_type');
    if (!_pathClasses.contains(kind) ||
        tracked is! bool ||
        entityType != 'file' && entityType != 'symlink') {
      throw const _SnapshotFailure(
        'malformed_manifest',
        'Path classification fields are invalid.',
      );
    }
    return _PathClassification(
      path: _ownedPath(map['path'], 'path classification path'),
      kind: kind,
      sha256: _requiredString(map, 'sha256'),
      size: _requiredInt(map, 'size'),
      mode: _requiredInt(map, 'mode'),
      tracked: tracked,
      entityType: entityType,
    );
  }

  final String path;
  final String kind;
  final String sha256;
  final int size;
  final int mode;
  final bool tracked;
  final String entityType;

  Map<String, Object?> toJson() => <String, Object?>{
        'path': path,
        'class': kind,
        'sha256': sha256,
        'size': size,
        'mode': mode,
        'tracked': tracked,
        'entity_type': entityType,
      };
}

final class _CaptureInventory {
  _CaptureInventory({
    required this.entries,
    required this.classifications,
    required this.ignoredPlanOwned,
    required this.nestedRepositories,
  });

  static Future<_CaptureInventory> collect(
    Directory root,
    _Ownership ownership,
    _Git git,
  ) async {
    final tracked = _splitNull(
      await git.bytes(<String>['ls-files', '-z', '--cached']),
    ).toSet();
    final dirty = _splitNull(await git.bytes(<String>[
      'diff',
      '--name-only',
      '-z',
      'HEAD',
      '--',
    ]))
        .toSet();
    final rawPaths = _splitNull(
      await git.bytes(<String>[
        'ls-files',
        '-z',
        '--cached',
        '--others',
        '--exclude-standard',
      ]),
    ).toSet();
    final paths = <String>{};
    final nestedRepositories = <Map<String, Object?>>[];
    for (final rawPath in rawPaths) {
      final path = rawPath.endsWith('/')
          ? rawPath.substring(0, rawPath.length - 1)
          : rawPath;
      final absolute = _safeEntity(root, path).path;
      final type = FileSystemEntity.typeSync(absolute, followLinks: false);
      if (type != FileSystemEntityType.directory) {
        paths.add(path);
        continue;
      }
      final nestedGitMarker = p.join(absolute, '.git');
      if (FileSystemEntity.typeSync(nestedGitMarker, followLinks: false) !=
          FileSystemEntityType.notFound) {
        final nestedRoot = Directory(absolute);
        final nestedGit = _Git(nestedRoot);
        final nestedHead =
            (await nestedGit.text(<String>['rev-parse', 'HEAD'])).trim();
        final nestedPaths = _splitNull(
          await nestedGit.bytes(<String>[
            'ls-files',
            '-z',
            '--cached',
            '--others',
            '--exclude-standard',
          ]),
        );
        for (final nestedPath in nestedPaths) {
          final combined = p.posix.join(path, nestedPath);
          if (FileSystemEntity.typeSync(
                _safeEntity(root, combined).path,
                followLinks: false,
              ) !=
              FileSystemEntityType.directory) {
            paths.add(combined);
          }
        }
        nestedRepositories.add(<String, Object?>{
          'path': path,
          'head': nestedHead,
          'files': nestedPaths.length,
        });
      } else {
        for (final entity in Directory(absolute)
            .listSync(recursive: true, followLinks: false)) {
          if (entity is File || entity is Link) {
            paths.add(p.posix.joinAll(
              p.split(p.relative(entity.path, from: root.path)),
            ));
            continue;
          }
          if (entity is! Directory) {
            throw _SnapshotFailure(
              'unclassified_path',
              'Unsupported path cannot be classified: ${entity.path}',
            );
          }
        }
      }
    }

    final planOwned = ownership.exactReferencedPaths.toSet();
    final ignoredPlanOwned = <String>[];
    for (final path in planOwned) {
      final absolute = _safeEntity(root, path).path;
      final type = FileSystemEntity.typeSync(absolute, followLinks: false);
      if (type != FileSystemEntityType.file &&
          type != FileSystemEntityType.link) {
        continue;
      }
      if (paths.add(path)) ignoredPlanOwned.add(path);
    }
    ignoredPlanOwned.sort();
    nestedRepositories.sort(
      (left, right) =>
          (left['path']! as String).compareTo(right['path']! as String),
    );

    final entries = <_FileEntry>[];
    final classifications = <_PathClassification>[];
    final sortedPaths = paths.toList()..sort();
    for (final path in sortedPaths) {
      final entity = _safeEntity(root, path);
      final entityType = _entityType(entity.path);
      if (entityType == null) {
        throw _SnapshotFailure(
          'unclassified_path',
          'Missing path cannot be classified: $path',
        );
      }
      final bytes = _entityBytes(entity.path, entityType);
      final mode =
          entityType == 'file' ? File(entity.path).statSync().mode & 0xFFF : 0;
      final isTracked = tracked.contains(path);
      final kind = _excludedPathClass(path) ??
          (planOwned.contains(path) || isTracked && !dirty.contains(path)
              ? _ownedSourceClass
              : _protectedUserClass);
      if (!_pathClasses.contains(kind)) {
        throw _SnapshotFailure(
          'unclassified_path',
          'Path has no approved classification: $path',
        );
      }
      final classification = _PathClassification(
        path: path,
        kind: kind,
        sha256: _sha256(bytes),
        size: bytes.length,
        mode: mode,
        tracked: isTracked,
        entityType: entityType,
      );
      classifications.add(classification);
      if (_isSnapshotSourceClass(kind)) {
        entries.add(_FileEntry(
          path: path,
          sha256: classification.sha256,
          size: classification.size,
          mode: classification.mode,
          tracked: classification.tracked,
          entityType: classification.entityType,
        ));
      }
    }
    return _CaptureInventory(
      entries: entries,
      classifications: classifications,
      ignoredPlanOwned: ignoredPlanOwned,
      nestedRepositories: nestedRepositories,
    );
  }

  final List<_FileEntry> entries;
  final List<_PathClassification> classifications;
  final List<String> ignoredPlanOwned;
  final List<Map<String, Object?>> nestedRepositories;

  bool sameAs(_CaptureInventory other) {
    if (ignoredPlanOwned.join('\u0000') !=
            other.ignoredPlanOwned.join('\u0000') ||
        jsonEncode(nestedRepositories) !=
            jsonEncode(other.nestedRepositories) ||
        entries.length != other.entries.length ||
        classifications.length != other.classifications.length) {
      return false;
    }
    for (var index = 0; index < entries.length; index++) {
      final left = entries[index];
      final right = other.entries[index];
      if (jsonEncode(left.toJson()) != jsonEncode(right.toJson())) return false;
    }
    for (var index = 0; index < classifications.length; index++) {
      final left = classifications[index];
      final right = other.classifications[index];
      if (jsonEncode(left.toJson()) != jsonEncode(right.toJson())) return false;
    }
    return true;
  }
}

final class _SnapshotView {
  _SnapshotView({
    required this.root,
    required this.filesRoot,
    required this.head,
    required this.checkpoint,
    required this.planPath,
    required this.planSha256,
    required this.ownershipPath,
    required this.ownershipSha256,
    required this.baselineCaptureDigest,
    required this.sourceChecksum,
    required this.acceptedChainSha256,
    required this.entries,
    required this.pathClassificationsSha256,
    required this.pathClassifications,
    required this.protectedHunksSha256,
    required this.protectedHunks,
  });

  factory _SnapshotView.load(Directory root) {
    final captureManifest = File(p.join(root.path, 'manifest.json'));
    final exportManifest = File(p.join(root.path, '.source-snapshot.json'));
    final manifestFile =
        captureManifest.existsSync() ? captureManifest : exportManifest;
    if (!manifestFile.existsSync()) {
      throw _SnapshotFailure(
        'missing_snapshot_manifest',
        'Snapshot manifest is missing under ${root.path}.',
      );
    }
    final map = _jsonMap(manifestFile, 'snapshot manifest');
    final isCapture = captureManifest.existsSync();
    if (map['schema_version'] != 2 ||
        map['baseline_version'] != _baselineVersion) {
      throw const _SnapshotFailure(
        'stale_baseline',
        'Only source baseline v5 manifests are accepted.',
      );
    }
    _onlyKeys(
      map,
      isCapture
          ? const <String>{
              'schema_version',
              'baseline_version',
              'head',
              'checkpoint',
              'plan_path',
              'plan_sha256',
              'ownership_path',
              'ownership_sha256',
              'source_checksum',
              'inventory_nul_sha256',
              'path_classifications_sha256',
              'path_classifications',
              'accepted_chain_sha256',
              'protected_hunks_sha256',
              'head_to_baseline_git_patch_sha256',
              'head_to_baseline_patch_sha256',
              'capture_digest',
              'ignored_plan_owned',
              'nested_repositories',
              'nested_git_policy',
              'files',
            }
          : const <String>{
              'schema_version',
              'baseline_version',
              'head',
              'checkpoint',
              'plan_path',
              'plan_sha256',
              'ownership_path',
              'ownership_sha256',
              'baseline_capture_digest',
              'source_checksum',
              'inventory_nul_sha256',
              'path_classifications_sha256',
              'path_classifications',
              'accepted_chain_sha256',
              'accepted_patch_sha256',
              'protected_hunks_sha256',
              'protected_hunks',
              'files',
            },
      'snapshot manifest',
    );
    final head = _requiredString(map, 'head');
    final checkpoint = _requiredString(map, 'checkpoint');
    final planPath = _ownedPath(map['plan_path'], 'snapshot plan_path');
    final planSha256 = _requiredString(map, 'plan_sha256');
    final ownershipPath = _ownedPath(
      map['ownership_path'],
      'snapshot ownership_path',
    );
    final ownershipSha256 = _requiredString(map, 'ownership_sha256');
    final baselineCaptureDigest = _requiredString(
      map,
      isCapture ? 'capture_digest' : 'baseline_capture_digest',
    );
    final sourceChecksum = _requiredString(map, 'source_checksum');
    final inventoryNulSha256 = _requiredString(map, 'inventory_nul_sha256');
    final acceptedChainSha256 = _requiredString(map, 'accepted_chain_sha256');
    final pathClassificationsSha256 =
        _requiredString(map, 'path_classifications_sha256');
    final pathClassifications =
        _objectList(map['path_classifications'], 'path classifications')
            .map(_PathClassification.fromJson)
            .toList()
          ..sort((left, right) => left.path.compareTo(right.path));
    if (pathClassifications.isEmpty ||
        _pathClassificationsDigest(pathClassifications) !=
            pathClassificationsSha256) {
      throw const _SnapshotFailure(
        'classification_mismatch',
        'Snapshot path classifications are invalid.',
      );
    }
    final classificationsByPath = <String, _PathClassification>{};
    for (final classification in pathClassifications) {
      if (classificationsByPath.containsKey(classification.path)) {
        throw const _SnapshotFailure(
          'classification_mismatch',
          'Snapshot contains duplicate path classifications.',
        );
      }
      classificationsByPath[classification.path] = classification;
    }
    if (ownershipPath == _canonicalOwnership &&
        (ownershipSha256 != _approvedOwnershipSha256 ||
            planPath != _canonicalPlan ||
            checkpoint != _productCheckpoint ||
            head != _requiredCaptureHead)) {
      throw const _SnapshotFailure(
        'stale_baseline',
        'Canonical snapshot does not bind the approved v5 provenance.',
      );
    }
    final entries = _objectList(map['files'], 'snapshot files')
        .map(_FileEntry.fromJson)
        .toList()
      ..sort((left, right) => left.path.compareTo(right.path));
    final entriesByPath = <String, _FileEntry>{};
    for (final entry in entries) {
      if (entriesByPath.containsKey(entry.path)) {
        throw const _SnapshotFailure(
          'snapshot_manifest_mismatch',
          'Snapshot contains duplicate file entries.',
        );
      }
      final classification = classificationsByPath[entry.path];
      if (classification == null ||
          !_isSnapshotSourceClass(classification.kind) ||
          classification.sha256 != entry.sha256 ||
          classification.size != entry.size ||
          classification.mode != entry.mode ||
          classification.tracked != entry.tracked ||
          classification.entityType != entry.entityType) {
        throw const _SnapshotFailure(
          'classification_mismatch',
          'Snapshot file entries do not match their classifications.',
        );
      }
      entriesByPath[entry.path] = entry;
    }
    if (pathClassifications.any((classification) =>
        _isSnapshotSourceClass(classification.kind) &&
        !entriesByPath.containsKey(classification.path))) {
      throw const _SnapshotFailure(
        'classification_mismatch',
        'Snapshot omits an included classified path.',
      );
    }
    if (_sourceChecksum(entries) != sourceChecksum) {
      throw const _SnapshotFailure(
        'snapshot_manifest_mismatch',
        'Snapshot file manifest checksum is invalid.',
      );
    }
    final filesRoot = isCapture ? Directory(p.join(root.path, 'files')) : root;
    for (final entry in entries) {
      final entity = _safeEntity(filesRoot, entry.path);
      final entityType = _entityType(entity.path);
      final bytes = entityType == null
          ? const <int>[]
          : _entityBytes(entity.path, entityType);
      if (entityType != entry.entityType ||
          _sha256(bytes) != entry.sha256 ||
          bytes.length != entry.size ||
          entityType == 'file' &&
              File(entity.path).statSync().mode & 0xFFF != entry.mode) {
        throw _SnapshotFailure(
          'snapshot_bytes_mismatch',
          'Snapshot bytes do not match for ${entry.path}.',
        );
      }
    }
    final Map<String, List<_LineRange>> protected;
    final String protectedHunksSha256;
    if (isCapture) {
      final protectedFile = File(p.join(root.path, 'protected-hunks.json'));
      if (!protectedFile.existsSync()) {
        throw const _SnapshotFailure(
          'missing_protected_hunks',
          'Capture protected-hunks.json is missing.',
        );
      }
      protectedHunksSha256 = _requiredString(
        map,
        'protected_hunks_sha256',
      );
      if (_sha256(protectedFile.readAsBytesSync()) != protectedHunksSha256) {
        throw const _SnapshotFailure(
          'protected_hunks_mismatch',
          'Capture protected-hunks.json digest is invalid.',
        );
      }
      final protectedMap = _jsonMap(protectedFile, 'protected hunks');
      _expectSchemaOne(protectedMap, 'protected hunks');
      protected = _protectedHunksFromJson(protectedMap['paths']);
      final inventoryFile = File(p.join(root.path, 'inventory.nul'));
      final ownershipFile = File(p.join(root.path, 'ownership.yaml'));
      final headGitPatch =
          File(p.join(root.path, 'head-to-baseline.git.patch'));
      final headPatch = File(p.join(root.path, 'head-to-baseline.patch'));
      for (final artifact in <File>[
        inventoryFile,
        ownershipFile,
        headGitPatch,
        headPatch,
      ]) {
        if (!artifact.existsSync()) {
          throw _SnapshotFailure(
            'missing_provenance_artifact',
            'Capture artifact is missing: ${p.basename(artifact.path)}',
          );
        }
      }
      if (_sha256(inventoryFile.readAsBytesSync()) != inventoryNulSha256 ||
          !_bytesEqual(
              inventoryFile.readAsBytesSync(), _inventoryNul(entries))) {
        throw const _SnapshotFailure(
          'inventory_mismatch',
          'Capture NUL inventory digest or bytes are invalid.',
        );
      }
      if (_sha256(ownershipFile.readAsBytesSync()) != ownershipSha256 ||
          _sha256(headGitPatch.readAsBytesSync()) !=
              _requiredString(map, 'head_to_baseline_git_patch_sha256') ||
          _sha256(headPatch.readAsBytesSync()) !=
              _requiredString(map, 'head_to_baseline_patch_sha256')) {
        throw const _SnapshotFailure(
          'provenance_mismatch',
          'Capture provenance artifact digest is invalid.',
        );
      }
      final recomputedCaptureDigest = _captureDigest(
        head: head,
        checkpoint: checkpoint,
        planPath: planPath,
        planSha256: planSha256,
        ownershipSha256: ownershipSha256,
        ownershipPath: ownershipPath,
        inventoryNulSha256: inventoryNulSha256,
        sourceChecksum: sourceChecksum,
        pathClassificationsSha256: pathClassificationsSha256,
        protectedHunksSha256: protectedHunksSha256,
        headGitPatchSha256:
            _requiredString(map, 'head_to_baseline_git_patch_sha256'),
        headPatchSha256: _requiredString(map, 'head_to_baseline_patch_sha256'),
        acceptedChainSha256: acceptedChainSha256,
      );
      if (recomputedCaptureDigest != baselineCaptureDigest) {
        throw const _SnapshotFailure(
          'provenance_mismatch',
          'Capture digest is invalid.',
        );
      }
    } else {
      protectedHunksSha256 = _requiredString(map, 'protected_hunks_sha256');
      protected = _protectedHunksFromJson(map['protected_hunks']);
      if (_protectedHunksDigest(protected) != protectedHunksSha256) {
        throw const _SnapshotFailure(
          'protected_hunks_mismatch',
          'Exported protected-hunk map digest is invalid.',
        );
      }
      if (_sha256(_inventoryNul(entries)) != inventoryNulSha256) {
        throw const _SnapshotFailure(
          'inventory_mismatch',
          'Exported NUL inventory digest is invalid.',
        );
      }
    }
    return _SnapshotView(
      root: root,
      filesRoot: filesRoot,
      head: head,
      checkpoint: checkpoint,
      planPath: planPath,
      planSha256: planSha256,
      ownershipPath: ownershipPath,
      ownershipSha256: ownershipSha256,
      baselineCaptureDigest: baselineCaptureDigest,
      sourceChecksum: sourceChecksum,
      acceptedChainSha256: acceptedChainSha256,
      entries: entries,
      pathClassificationsSha256: pathClassificationsSha256,
      pathClassifications: pathClassifications,
      protectedHunksSha256: protectedHunksSha256,
      protectedHunks: protected,
    );
  }

  final Directory root;
  final Directory filesRoot;
  final String head;
  final String checkpoint;
  final String planPath;
  final String planSha256;
  final String ownershipPath;
  final String ownershipSha256;
  final String baselineCaptureDigest;
  final String sourceChecksum;
  final String acceptedChainSha256;
  final List<_FileEntry> entries;
  final String pathClassificationsSha256;
  final List<_PathClassification> pathClassifications;
  final String protectedHunksSha256;
  final Map<String, List<_LineRange>> protectedHunks;

  File file(String path) => _safeFile(filesRoot, path);
}

final class _FileEntry {
  _FileEntry({
    required this.path,
    required this.sha256,
    required this.size,
    required this.mode,
    required this.tracked,
    required this.entityType,
  });

  factory _FileEntry.fromJson(Object? value) {
    final map = _stringMap(value, 'file entry');
    final path = _ownedPath(map['path'], 'file entry path');
    final sha256 = _requiredString(map, 'sha256');
    final size = _requiredInt(map, 'size');
    final mode = _requiredInt(map, 'mode');
    final tracked = map['tracked'];
    final entityType = _requiredString(map, 'entity_type');
    if (tracked is! bool || entityType != 'file' && entityType != 'symlink') {
      throw const _SnapshotFailure(
        'malformed_manifest',
        'File entry tracked/type fields are invalid.',
      );
    }
    return _FileEntry(
      path: path,
      sha256: sha256,
      size: size,
      mode: mode,
      tracked: tracked,
      entityType: entityType,
    );
  }

  final String path;
  final String sha256;
  final int size;
  final int mode;
  final bool tracked;
  final String entityType;

  Map<String, Object?> toJson() => <String, Object?>{
        'path': path,
        'sha256': sha256,
        'size': size,
        'mode': mode,
        'tracked': tracked,
        'entity_type': entityType,
      };
}

final class _PatchChange {
  _PatchChange({
    required this.path,
    required this.preimageSha256,
    required this.resultSha256,
    required this.mode,
    required this.contentBase64,
    required this.entityType,
  });

  factory _PatchChange.fromJson(Object? value) {
    final map = _stringMap(value, 'patch change');
    final path = _ownedPath(map['path'], 'patch path');
    final preimage = map['preimage_sha256'];
    final result = map['result_sha256'];
    final mode = map['mode'];
    final content = map['content_base64'];
    final entityType = map['entity_type'];
    if (preimage != null && preimage is! String ||
        result != null && result is! String ||
        mode != null && mode is! int ||
        content != null && content is! String ||
        entityType != null && entityType != 'file' && entityType != 'symlink') {
      throw const _SnapshotFailure(
        'malformed_patch',
        'Patch change fields have invalid types.',
      );
    }
    if ((result == null) != (content == null) ||
        (result == null) != (mode == null) ||
        (result == null) != (entityType == null)) {
      throw const _SnapshotFailure(
        'malformed_patch',
        'Patch result hash, mode, and payload must be present together.',
      );
    }
    return _PatchChange(
      path: path,
      preimageSha256: preimage as String?,
      resultSha256: result as String?,
      mode: mode as int?,
      contentBase64: content as String?,
      entityType: entityType as String?,
    );
  }

  final String path;
  final String? preimageSha256;
  final String? resultSha256;
  final int? mode;
  final String? contentBase64;
  final String? entityType;

  Uint8List get resultBytes {
    try {
      return base64Decode(contentBase64!);
    } on FormatException {
      throw _SnapshotFailure(
        'malformed_patch',
        'Invalid base64 payload for $path.',
      );
    }
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'path': path,
        'preimage_sha256': preimageSha256,
        'result_sha256': resultSha256,
        'mode': mode,
        'content_base64': contentBase64,
        'entity_type': entityType,
      };
}

final class _VerifiedPatch {
  _VerifiedPatch({
    required this.taskId,
    required this.ownershipSha256,
    required this.ownershipPath,
    required this.baselineCaptureDigest,
    required this.preimageManifestSha256,
    required this.preimageChainSha256,
    required this.resultManifestSha256,
    required this.protectedHunksSha256,
    required this.protectedHunks,
    required this.preimages,
    required this.changes,
  });

  factory _VerifiedPatch.load(File file) {
    if (!file.existsSync()) {
      throw _SnapshotFailure(
          'missing_patch', 'Patch does not exist: ${file.path}');
    }
    final map = _jsonMap(file, 'verified patch');
    _expectSchemaOne(map, 'verified patch');
    _onlyKeys(
      map,
      const <String>{
        'schema_version',
        'task_id',
        'ownership_sha256',
        'ownership_path',
        'baseline_capture_digest',
        'preimage_manifest_sha256',
        'preimage_chain_sha256',
        'result_manifest_sha256',
        'protected_hunks_sha256',
        'protected_hunks',
        'preimages',
        'changes',
      },
      'verified patch',
    );
    final changes = _objectList(map['changes'], 'patch changes')
        .map(_PatchChange.fromJson)
        .toList();
    if (changes.isEmpty) {
      throw const _SnapshotFailure('malformed_patch', 'Patch has no changes.');
    }
    final paths = <String>{};
    for (final change in changes) {
      if (!paths.add(change.path)) {
        throw _SnapshotFailure(
          'malformed_patch',
          'Duplicate patch path: ${change.path}',
        );
      }
    }
    final preimages = _objectList(map['preimages'], 'patch preimages')
        .map(_FileEntry.fromJson)
        .toList();
    final preimagePaths = <String>{};
    for (final entry in preimages) {
      if (!preimagePaths.add(entry.path)) {
        throw _SnapshotFailure(
          'malformed_patch',
          'Duplicate patch preimage path: ${entry.path}',
        );
      }
    }
    final protectedHunks = _protectedHunksFromJson(map['protected_hunks']);
    final protectedHunksSha256 = _requiredString(map, 'protected_hunks_sha256');
    if (_protectedHunksDigest(protectedHunks) != protectedHunksSha256) {
      throw const _SnapshotFailure(
        'protected_hunks_mismatch',
        'Patch protected-hunk map digest is invalid.',
      );
    }
    return _VerifiedPatch(
      taskId: _requiredString(map, 'task_id'),
      ownershipSha256: _requiredString(map, 'ownership_sha256'),
      ownershipPath: _ownedPath(
        map['ownership_path'],
        'patch ownership_path',
      ),
      baselineCaptureDigest: _requiredString(map, 'baseline_capture_digest'),
      preimageManifestSha256: _requiredString(
        map,
        'preimage_manifest_sha256',
      ),
      preimageChainSha256: _requiredString(map, 'preimage_chain_sha256'),
      resultManifestSha256: _requiredString(map, 'result_manifest_sha256'),
      protectedHunksSha256: protectedHunksSha256,
      protectedHunks: protectedHunks,
      preimages: preimages,
      changes: changes,
    );
  }

  final String taskId;
  final String ownershipSha256;
  final String ownershipPath;
  final String baselineCaptureDigest;
  final String preimageManifestSha256;
  final String preimageChainSha256;
  final String resultManifestSha256;
  final String protectedHunksSha256;
  final Map<String, List<_LineRange>> protectedHunks;
  final List<_FileEntry> preimages;
  final List<_PatchChange> changes;
}

Set<String> _assertPatchPreimages(
  Directory root,
  _VerifiedPatch patch, {
  _SnapshotView? baseline,
  Set<String> ignoredPaths = const <String>{},
}) {
  if (_sourceChecksum(patch.preimages) != patch.preimageManifestSha256) {
    throw const _SnapshotFailure(
      'malformed_patch',
      'Patch preimage manifest checksum is inconsistent.',
    );
  }
  final preimageByPath = <String, _FileEntry>{
    for (final entry in patch.preimages) entry.path: entry,
  };
  final baselineByPath = <String, _FileEntry>{
    for (final entry in baseline?.entries ?? const <_FileEntry>[])
      entry.path: entry,
  };
  final changedPaths = patch.changes.map((change) => change.path).toSet();
  final preservedOrchestrationPaths = <String>{};
  for (final entry in patch.preimages) {
    if (ignoredPaths.contains(entry.path)) continue;
    final entity = _safeEntity(root, entry.path);
    final entityType = _entityType(entity.path);
    final bytes = entityType == null
        ? const <int>[]
        : _entityBytes(entity.path, entityType);
    final mode =
        entityType == 'file' ? File(entity.path).statSync().mode & 0xFFF : 0;
    if (entityType != entry.entityType ||
        _sha256(bytes) != entry.sha256 ||
        bytes.length != entry.size ||
        mode != entry.mode) {
      final baselineEntry = baselineByPath[entry.path];
      final mutableDriftAllowed = !changedPaths.contains(entry.path) &&
          baseline != null &&
          baselineEntry != null &&
          _sameFileEntry(entry, baselineEntry) &&
          _isAllowedMutableOrchestrationDrift(
            path: entry.path,
            baseline: baseline,
            baselineEntry: baselineEntry,
            liveEntityType: entityType,
            liveBytes: bytes,
            liveMode: mode,
          );
      if (mutableDriftAllowed) {
        preservedOrchestrationPaths.add(entry.path);
        continue;
      }
      throw _SnapshotFailure(
        'stale_preimage',
        'Preimage changed before apply: ${entry.path}',
      );
    }
  }
  for (final change in patch.changes) {
    if (ignoredPaths.contains(change.path)) continue;
    final expected = preimageByPath[change.path]?.sha256;
    if (expected != change.preimageSha256) {
      throw _SnapshotFailure(
        'malformed_patch',
        'Change preimage does not match manifest for ${change.path}.',
      );
    }
    if (expected == null &&
        _entityType(_safeEntity(root, change.path).path) != null) {
      throw _SnapshotFailure(
        'stale_preimage',
        'New patch path already exists: ${change.path}',
      );
    }
  }
  return preservedOrchestrationPaths;
}

void _rejectForbiddenOrchestrationPatchPaths(
  Iterable<_PatchChange> changes,
) {
  for (final change in changes) {
    _rejectForbiddenOrchestrationPatchPath(change.path);
  }
}

void _rejectForbiddenOrchestrationPatchPath(String path) {
  if (_isOwnedRangesManifestPath(path)) {
    throw const _SnapshotFailure(
      'immutable_manifest',
      'Task patches cannot target an ownership manifest.',
    );
  }
  if (_isMutableOrchestrationPath(path)) {
    throw const _SnapshotFailure(
      'mutable_orchestration_path',
      'Task patches cannot target mutable orchestration state.',
    );
  }
}

bool _isAllowedMutableOrchestrationDrift({
  required String path,
  required _SnapshotView baseline,
  required _FileEntry baselineEntry,
  required String? liveEntityType,
  required List<int> liveBytes,
  required int liveMode,
}) {
  if (liveEntityType != baselineEntry.entityType ||
      liveMode != baselineEntry.mode) {
    return false;
  }
  if (_isMutableRuntimeStatePath(path)) {
    return true;
  }
  if (!_isMutablePlanPath(path)) return false;
  return _hasOnlyTaskCheckboxGlyphDrift(
    _entityBytes(baseline.file(path).path, baselineEntry.entityType),
    liveBytes,
  );
}

bool _isMutableOrchestrationPath(String path) =>
    _isMutableRuntimeStatePath(path) || _isMutablePlanPath(path);

bool _isMutableRuntimeStatePath(String path) =>
    path == '.omo/boulder.json' ||
    path == '.omo/start-work/ledger.jsonl' ||
    RegExp(r'^\.omo/start-work/checkpoints/[^/]+\.json$').hasMatch(path);

bool _isMutablePlanPath(String path) =>
    RegExp(r'^\.omo/plans/[^/]+\.md$').hasMatch(path);

bool _isOwnedRangesManifestPath(String path) =>
    RegExp(r'^\.omo/plans/[^/]*owned-ranges\.yaml$').hasMatch(path);

bool _hasOnlyTaskCheckboxGlyphDrift(
  List<int> baselineBytes,
  List<int> liveBytes,
) {
  if (baselineBytes.length != liveBytes.length) return false;
  for (var index = 0; index < baselineBytes.length;) {
    final baselineCheckbox = _checkboxGlyphAt(baselineBytes, index);
    final liveCheckbox = _checkboxGlyphAt(liveBytes, index);
    if (baselineCheckbox && liveCheckbox) {
      final baselineMark = baselineBytes[index + 1];
      final liveMark = liveBytes[index + 1];
      if (baselineMark != liveMark &&
          !((baselineMark == 0x20 && liveMark == 0x78) ||
              (baselineMark == 0x78 && liveMark == 0x20))) {
        return false;
      }
      index += 3;
      continue;
    }
    if (baselineBytes[index] != liveBytes[index]) return false;
    index++;
  }
  return true;
}

bool _checkboxGlyphAt(List<int> bytes, int index) {
  if (index + 2 >= bytes.length ||
      bytes[index] != 0x5B ||
      (bytes[index + 1] != 0x20 && bytes[index + 1] != 0x78) ||
      bytes[index + 2] != 0x5D ||
      index < 2 ||
      bytes[index - 2] != 0x2D ||
      bytes[index - 1] != 0x20) {
    return false;
  }
  for (var cursor = index - 3; cursor >= 0 && bytes[cursor] != 0x0A; cursor--) {
    if (bytes[cursor] != 0x20 && bytes[cursor] != 0x09) return false;
  }
  return true;
}

bool _sameFileEntry(_FileEntry left, _FileEntry right) =>
    left.path == right.path &&
    left.sha256 == right.sha256 &&
    left.size == right.size &&
    left.mode == right.mode &&
    left.tracked == right.tracked &&
    left.entityType == right.entityType;

void _validatePatchAgainstTrustedBaseline(
  _VerifiedPatch patch,
  _SnapshotView baseline,
) {
  if (patch.baselineCaptureDigest != baseline.baselineCaptureDigest ||
      patch.ownershipSha256 != baseline.ownershipSha256 ||
      patch.ownershipPath != baseline.ownershipPath ||
      patch.preimageManifestSha256 != baseline.sourceChecksum ||
      patch.preimageChainSha256 != baseline.acceptedChainSha256) {
    throw const _SnapshotFailure(
      'provenance_mismatch',
      'Patch provenance does not match the trusted baseline.',
    );
  }
  if (patch.protectedHunksSha256 != baseline.protectedHunksSha256 ||
      !_protectedHunksEqual(patch.protectedHunks, baseline.protectedHunks)) {
    throw const _SnapshotFailure(
      'protected_hunks_mismatch',
      'Patch protected-hunk metadata does not match the trusted baseline.',
    );
  }
  final patchEntries = patch.preimages.toList()
    ..sort((left, right) => left.path.compareTo(right.path));
  final baselineEntries = baseline.entries.toList()
    ..sort((left, right) => left.path.compareTo(right.path));
  if (jsonEncode(patchEntries.map((entry) => entry.toJson()).toList()) !=
      jsonEncode(baselineEntries.map((entry) => entry.toJson()).toList())) {
    throw const _SnapshotFailure(
      'provenance_mismatch',
      'Patch preimage entries do not match the trusted baseline.',
    );
  }
}

void _validatePatchForApply(Directory root, _VerifiedPatch patch) {
  _rejectForbiddenOrchestrationPatchPaths(patch.changes);
  if (_checksumFromExpectedResult(patch) != patch.resultManifestSha256) {
    throw const _SnapshotFailure(
      'malformed_patch',
      'Patch result manifest checksum is inconsistent.',
    );
  }
  final canonical = _safeFile(root, _canonicalOwnership);
  if (canonical.existsSync() &&
      (patch.ownershipPath != _canonicalOwnership ||
          patch.ownershipSha256 != _approvedOwnershipSha256)) {
    throw const _SnapshotFailure(
      'immutable_manifest',
      'Apply must use the approved canonical ownership manifest.',
    );
  }
  final ownershipFile = _safeFile(root, patch.ownershipPath);
  final ownership = _Ownership.load(
    ownershipFile,
    expectedSha256: patch.ownershipSha256,
  );
  ownership.validateAgainst(root);
  final task = ownership.tasks[patch.taskId];
  if (task == null) {
    throw _SnapshotFailure('unknown_task', 'Unknown task: ${patch.taskId}');
  }
  final preimageByPath = <String, _FileEntry>{
    for (final entry in patch.preimages) entry.path: entry,
  };
  final verification =
      Directory.systemTemp.createTempSync('source-snapshot-verify-');
  try {
    for (final change in patch.changes) {
      if (change.path == patch.ownershipPath) {
        throw const _SnapshotFailure(
          'immutable_manifest',
          'The frozen ownership manifest cannot be changed by a task patch.',
        );
      }
      final beforeEntry = preimageByPath[change.path];
      final rule = task.ruleFor(
        change.path,
        existedAtBaseline: beforeEntry != null,
      );
      if (rule == null) {
        throw _SnapshotFailure(
          'path_not_owned',
          'Task ${patch.taskId} does not own ${change.path}.',
        );
      }
      if (beforeEntry == null || rule.selector == null) continue;
      if (change.resultSha256 != null &&
          beforeEntry.entityType != change.entityType) {
        throw _SnapshotFailure(
          'out_of_range_change',
          'Entity type change to ${change.path} exceeds its selected range.',
        );
      }
      final before = _safeFile(root, change.path);
      if (change.resultSha256 != null && beforeEntry.mode != change.mode) {
        final beforeBytes = before.readAsBytesSync();
        final ranges = _selectorIntervals(before, rule.selector!)
            .map((range) => range.toLines(beforeBytes))
            .toList();
        if (!_coversWholeFile(ranges, beforeBytes)) {
          throw _SnapshotFailure(
            'out_of_range_change',
            'Mode change to ${change.path} exceeds its selected range.',
          );
        }
      }
      File? after;
      if (change.resultSha256 != null) {
        final entity = _safeEntity(verification, change.path);
        _writeEntity(
          entity.path,
          change.entityType!,
          change.resultBytes,
          change.mode!,
        );
        after = _safeFile(verification, change.path);
      }
      _verifySelectedChange(
        path: change.path,
        before: before,
        after: after,
        selector: rule.selector!,
        protectedHunks:
            patch.protectedHunks[change.path] ?? const <_LineRange>[],
      );
    }
  } finally {
    if (verification.existsSync()) verification.deleteSync(recursive: true);
  }
}

void _applyChangesWithoutTransaction(
  Directory root,
  List<_PatchChange> changes,
) {
  for (final change in changes) {
    final file = _safeFile(root, change.path);
    if (change.resultSha256 == null) {
      _deleteEntity(file.path);
      continue;
    }
    final bytes = change.resultBytes;
    if (_sha256(bytes) != change.resultSha256) {
      throw _SnapshotFailure(
        'malformed_patch',
        'Result payload hash mismatch for ${change.path}.',
      );
    }
    _writeEntity(
      file.path,
      change.entityType!,
      bytes,
      change.mode!,
    );
  }
}

String _checksumFromExpectedResult(_VerifiedPatch patch) {
  final entries = <String, _FileEntry>{
    for (final entry in patch.preimages) entry.path: entry,
  };
  for (final change in patch.changes) {
    if (change.resultSha256 == null) {
      entries.remove(change.path);
    } else {
      final bytes = change.resultBytes;
      entries[change.path] = _FileEntry(
        path: change.path,
        sha256: change.resultSha256!,
        size: bytes.length,
        mode: change.mode!,
        tracked: entries[change.path]?.tracked ?? false,
        entityType: change.entityType!,
      );
    }
  }
  return _sourceChecksum(
      entries.values.toList()..sort((a, b) => a.path.compareTo(b.path)));
}

final class _Git {
  _Git(this.root);

  final Directory root;

  Future<String> text(List<String> arguments) async {
    final result = await Process.run(
      'git',
      <String>['-C', root.path, ...arguments],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) {
      throw _SnapshotFailure(
        'git_failed',
        'git ${arguments.first} failed with exit ${result.exitCode}: ${result.stderr}',
      );
    }
    return result.stdout! as String;
  }

  Future<Uint8List> bytes(List<String> arguments) async {
    final result = await Process.run(
      'git',
      <String>['-C', root.path, ...arguments],
      stdoutEncoding: null,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) {
      throw _SnapshotFailure(
        'git_failed',
        'git ${arguments.first} failed with exit ${result.exitCode}: ${result.stderr}',
      );
    }
    return Uint8List.fromList(result.stdout! as List<int>);
  }

  Future<Uint8List> runAllowingOne(List<String> arguments) async {
    final result = await Process.run(
      'git',
      <String>['-C', root.path, ...arguments],
      stdoutEncoding: null,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0 && result.exitCode != 1) {
      throw _SnapshotFailure(
        'git_failed',
        'git ${arguments.first} failed with exit ${result.exitCode}: ${result.stderr}',
      );
    }
    return Uint8List.fromList(result.stdout! as List<int>);
  }
}

final class _RepoLock {
  _RepoLock(this.gitDirectory, this._lockFile, this._token);

  factory _RepoLock.acquire(Directory root) {
    final result = Process.runSync(
      'git',
      <String>['-C', root.path, 'rev-parse', '--git-dir'],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) {
      throw _SnapshotFailure(
        'git_failed',
        'Repository lock discovery failed: ${result.stderr}',
      );
    }
    final raw = (result.stdout! as String).trim();
    final gitDirectory = Directory(
      p.normalize(p.isAbsolute(raw) ? raw : p.join(root.path, raw)),
    );
    final lockFile = File(p.join(gitDirectory.path, 'source-snapshot.lock'));
    final timeoutMilliseconds = int.tryParse(
          Platform.environment['SOURCE_SNAPSHOT_LOCK_TIMEOUT_MS'] ?? '',
        ) ??
        5000;
    if (timeoutMilliseconds < 0) {
      throw const _SnapshotFailure(
        'usage_error',
        'SOURCE_SNAPSHOT_LOCK_TIMEOUT_MS cannot be negative.',
      );
    }
    final deadline = DateTime.now().add(
      Duration(milliseconds: timeoutMilliseconds),
    );
    final token = '$pid-${DateTime.now().microsecondsSinceEpoch}';
    while (true) {
      try {
        lockFile.createSync(exclusive: true);
        lockFile.writeAsStringSync('$token\n', flush: true);
        break;
      } on FileSystemException {
        final owner = _readLockOwner(lockFile);
        if (owner == null || !_pidAlive(owner.pid)) {
          try {
            lockFile.deleteSync();
          } on FileSystemException {
            // Another contender already recovered or replaced the stale lock.
          }
          continue;
        }
        if (!DateTime.now().isBefore(deadline)) {
          throw const _SnapshotFailure(
            'lock_busy',
            'Timed out waiting for the source snapshot repository lock.',
          );
        }
        sleep(const Duration(milliseconds: 10));
      }
    }
    return _RepoLock(gitDirectory, lockFile, token);
  }

  final Directory gitDirectory;
  final File _lockFile;
  final String _token;

  void close() {
    if (_lockFile.existsSync() &&
        _lockFile.readAsStringSync().trim() == _token) {
      _lockFile.deleteSync();
    }
  }
}

({int pid, String token})? _readLockOwner(File lockFile) {
  try {
    final token = lockFile.readAsStringSync().trim();
    final separator = token.indexOf('-');
    final ownerPid =
        separator < 1 ? null : int.tryParse(token.substring(0, separator));
    return ownerPid == null ? null : (pid: ownerPid, token: token);
  } on FileSystemException {
    return null;
  }
}

bool _pidAlive(int ownerPid) {
  if (Platform.isWindows) return true;
  return Process.runSync('kill', <String>['-0', '$ownerPid']).exitCode == 0;
}

final class _TransactionRecord {
  const _TransactionRecord({
    required this.path,
    required this.destination,
    required this.staged,
    required this.backup,
    required this.hadPreimage,
  });

  factory _TransactionRecord.fromJson(Object? value) {
    final map = _stringMap(value, 'transaction record');
    final hadPreimage = map['had_preimage'];
    if (hadPreimage is! bool) {
      throw const _SnapshotFailure(
        'malformed_journal',
        'Transaction had_preimage must be a boolean.',
      );
    }
    return _TransactionRecord(
      path: _requiredString(map, 'path'),
      destination: _requiredString(map, 'destination'),
      staged: _requiredString(map, 'staged'),
      backup: _requiredString(map, 'backup'),
      hadPreimage: hadPreimage,
    );
  }

  final String path;
  final String destination;
  final String staged;
  final String backup;
  final bool hadPreimage;

  Map<String, Object?> toJson() => <String, Object?>{
        'path': path,
        'destination': destination,
        'staged': staged,
        'backup': backup,
        'had_preimage': hadPreimage,
      };
}

void _writeTransactionJournal(
  File journal,
  List<_TransactionRecord> records,
  int committed,
  int? inFlight, {
  bool complete = false,
}) {
  _writeJsonAtomic(journal, <String, Object?>{
    'schema_version': 1,
    'committed': committed,
    'in_flight': inFlight,
    'complete': complete,
    'records': records.map((record) => record.toJson()).toList(),
  });
}

void _recoverInterruptedTransaction(Directory root, File journal) {
  if (!journal.existsSync()) return;
  final map = _jsonMap(journal, 'transaction journal');
  _expectSchemaOne(map, 'transaction journal');
  final committed = _requiredInt(map, 'committed');
  final inFlightValue = map['in_flight'];
  if (inFlightValue != null && inFlightValue is! int) {
    throw const _SnapshotFailure(
      'malformed_journal',
      'Transaction in_flight must be an integer or null.',
    );
  }
  final complete = map['complete'];
  if (complete is! bool) {
    throw const _SnapshotFailure(
      'malformed_journal',
      'Transaction complete must be a boolean.',
    );
  }
  final records = _objectList(map['records'], 'transaction records')
      .map(_TransactionRecord.fromJson)
      .toList();
  if (committed < 0 || committed > records.length) {
    throw const _SnapshotFailure(
      'unsafe_journal',
      'Transaction journal has an unsafe committed range.',
    );
  }
  final inFlight = inFlightValue as int?;
  if (inFlight != null && (inFlight < 0 || inFlight >= records.length)) {
    throw const _SnapshotFailure(
      'unsafe_journal',
      'Transaction journal has an unsafe in_flight index.',
    );
  }
  final hasImpossibleCompleteState =
      complete && (committed != records.length || inFlight != null);
  final hasMismatchedInFlight =
      !complete && inFlight != null && inFlight != committed;
  if (hasImpossibleCompleteState || hasMismatchedInFlight) {
    throw const _SnapshotFailure(
      'unsafe_journal',
      'Transaction journal has an impossible state.',
    );
  }
  final relevantPaths = <String>{};
  String? journalTransactionId;
  for (final record in records) {
    final String expectedDestination;
    try {
      _ownedPath(record.path, 'transaction path');
      expectedDestination = _safeEntity(root, record.path).path;
    } on _SnapshotFailure {
      throw const _SnapshotFailure(
        'unsafe_journal',
        'Transaction journal contains an unsafe path.',
      );
    }
    final directory = p.dirname(expectedDestination);
    final basename = p.basename(expectedDestination);
    final stagedPrefix = p.join(
      directory,
      '.$basename.source-snapshot-stage-',
    );
    final transactionId = record.staged.startsWith(stagedPrefix)
        ? record.staged.substring(stagedPrefix.length)
        : '';
    final expectedStaged = p.join(
      directory,
      '.$basename.source-snapshot-stage-$transactionId',
    );
    final expectedBackup = p.join(
      directory,
      '.$basename.source-snapshot-backup-$transactionId',
    );
    if (record.destination != expectedDestination ||
        transactionId.isEmpty ||
        p.split(transactionId).length != 1 ||
        journalTransactionId != null && journalTransactionId != transactionId ||
        record.staged != expectedStaged ||
        record.backup != expectedBackup ||
        !relevantPaths.add(record.destination) ||
        !relevantPaths.add(record.staged) ||
        !relevantPaths.add(record.backup)) {
      throw const _SnapshotFailure(
        'unsafe_journal',
        'Transaction journal contains an unsafe path.',
      );
    }
    journalTransactionId = transactionId;
  }
  if (complete) {
    for (final record in records) {
      _deleteEntity(record.staged);
      _deleteEntity(record.backup);
    }
  } else {
    _rollbackTransaction(records, committed, inFlight);
  }
  journal.deleteSync();
}

void _rollbackTransaction(
  List<_TransactionRecord> records,
  int committed,
  int? inFlight,
) {
  final started = inFlight == null
      ? committed
      : committed > inFlight
          ? committed
          : inFlight + 1;
  for (final record in records.take(started).toList().reversed) {
    final backupExists = _entityType(record.backup) != null;
    final stagedExists = _entityType(record.staged) != null;
    if (backupExists) {
      _deleteEntity(record.destination);
      _renameEntity(record.backup, record.destination);
    } else if (!record.hadPreimage && !stagedExists) {
      _deleteEntity(record.destination);
    }
  }
  for (final record in records) {
    _deleteEntity(record.staged);
    if (_entityType(record.backup) != null) {
      if (record.hadPreimage && _entityType(record.destination) == null) {
        _renameEntity(record.backup, record.destination);
      } else {
        _deleteEntity(record.backup);
      }
    }
  }
}

void _renameEntity(String source, String destination) {
  switch (FileSystemEntity.typeSync(source, followLinks: false)) {
    case FileSystemEntityType.file:
      File(source).renameSync(destination);
      return;
    case FileSystemEntityType.link:
      Link(source).renameSync(destination);
      return;
    default:
      throw _SnapshotFailure(
        'missing_transaction_entity',
        'Transaction source is missing: $source',
      );
  }
}

final class _ByteRange {
  const _ByteRange(this.start, this.end);

  final int start;
  final int end;

  _LineRange toLines(List<int> bytes) {
    var startLine = 1;
    var endLine = 1;
    for (var index = 0; index < bytes.length; index++) {
      if (bytes[index] == 10) {
        if (index < start) {
          startLine++;
        }
        if (index < end) {
          endLine++;
        }
      }
    }
    return _LineRange(startLine, endLine - startLine + 1);
  }
}

final class _LineRange {
  const _LineRange(this.start, this.count);

  final int start;
  final int count;

  int get endExclusive => count == 0 ? start : start + count;

  bool intersects(_LineRange other) {
    if (count == 0 || other.count == 0) {
      return start >= other.start && start <= other.endExclusive ||
          other.start >= start && other.start <= endExclusive;
    }
    return start < other.endExclusive && other.start < endExclusive;
  }
}

final class _DiffHunk {
  const _DiffHunk(this.oldRange, this.newRange);

  final _LineRange oldRange;
  final _LineRange newRange;
}

final class _TextLine {
  const _TextLine(this.text, this.start);

  final String text;
  final int start;
}

List<_TextLine> _linesWithOffsets(String text) {
  final lines = <_TextLine>[];
  var start = 0;
  for (var index = 0; index <= text.length; index++) {
    if (index == text.length || text.codeUnitAt(index) == 10) {
      lines.add(_TextLine(text.substring(start, index), start));
      start = index + 1;
    }
  }
  return lines;
}

bool _rangeContained(_LineRange change, List<_LineRange> allowed) {
  return allowed.any((range) {
    if (change.count == 0) {
      return change.start >= range.start && change.start <= range.endExclusive;
    }
    return change.start >= range.start &&
        change.endExclusive <= range.endExclusive;
  });
}

bool _coversWholeFile(List<_LineRange> ranges, List<int> bytes) => ranges
    .any((range) => range.start == 1 && range.endExclusive > _lineCount(bytes));

int _lineCount(List<int> bytes) => bytes.where((byte) => byte == 10).length + 1;

int _matchingDelimiter(String text, int start, String open, String close) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var index = start; index < text.length; index++) {
    final character = text[index];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (character == r'\') {
        escaped = true;
      } else if (character == '"') {
        inString = false;
      }
      continue;
    }
    if (character == '"') {
      inString = true;
    } else if (character == open) {
      depth++;
    } else if (character == close && --depth == 0) {
      return index;
    }
  }
  throw const _SnapshotFailure(
    'malformed_input',
    'Unbalanced structured delimiter.',
  );
}

int _skipWhitespace(String text, int start) {
  var index = start;
  while (index < text.length && RegExp(r'\s').hasMatch(text[index])) {
    index++;
  }
  return index;
}

int _jsonValueEnd(String text, int start) {
  if (start >= text.length) {
    throw const _SnapshotFailure('malformed_json', 'JSON value is missing.');
  }
  if (text[start] == '{') {
    return _matchingDelimiter(text, start, '{', '}') + 1;
  }
  if (text[start] == '[') {
    return _matchingDelimiter(text, start, '[', ']') + 1;
  }
  if (text[start] == '"') {
    var escaped = false;
    for (var index = start + 1; index < text.length; index++) {
      if (escaped) {
        escaped = false;
      } else if (text[index] == r'\') {
        escaped = true;
      } else if (text[index] == '"') {
        return index + 1;
      }
    }
  }
  final match = RegExp(r'[^,}\]]*').matchAsPrefix(text, start);
  return match?.end ?? start;
}

int _xmlElementEnd(String text, int start) {
  final opening =
      RegExp(r'^<([A-Za-z]+)(?:\s[^>]*)?/?>').firstMatch(text.substring(start));
  if (opening == null) {
    throw const _SnapshotFailure('malformed_plist', 'Plist value is missing.');
  }
  final name = opening.group(1)!;
  final openingEnd = start + opening.end;
  if (text.substring(start, openingEnd).endsWith('/>')) {
    return openingEnd;
  }
  if (name != 'array' && name != 'dict') {
    final close = text.indexOf('</$name>', openingEnd);
    if (close < 0) {
      throw const _SnapshotFailure(
          'malformed_plist', 'Plist value is unclosed.');
    }
    return close + name.length + 3;
  }
  var depth = 1;
  var cursor = openingEnd;
  final token = RegExp('<(/?)$name(?:\\s[^>]*)?>');
  while (depth > 0) {
    final match = token.matchAsPrefix(text, cursor) ??
        token.firstMatch(text.substring(cursor));
    if (match == null) {
      throw const _SnapshotFailure(
          'malformed_plist', 'Plist container is unclosed.');
    }
    final absoluteStart = match.start + cursor;
    final absoluteEnd = match.end + cursor;
    if (match.group(1) == '/') {
      depth--;
    } else if (!text.substring(absoluteStart, absoluteEnd).endsWith('/>')) {
      depth++;
    }
    cursor = absoluteEnd;
  }
  return cursor;
}

List<_FileEntry> _entriesFromDirectory(
  Directory root, {
  Map<String, bool> trackedByPath = const <String, bool>{},
}) {
  final entries = <_FileEntry>[];
  if (!root.existsSync()) {
    return entries;
  }
  for (final entity in root.listSync(recursive: true, followLinks: false)) {
    if (entity is! File && entity is! Link) {
      continue;
    }
    final relative = p.posix.joinAll(
      p.split(p.relative(entity.path, from: root.path)),
    );
    if (_isExcluded(relative)) {
      continue;
    }
    final entityType = entity is Link ? 'symlink' : 'file';
    final bytes = _entityBytes(entity.path, entityType);
    entries.add(_FileEntry(
      path: relative,
      sha256: _sha256(bytes),
      size: bytes.length,
      mode: entityType == 'file' ? entity.statSync().mode & 0xFFF : 0,
      tracked: trackedByPath[relative] ?? false,
      entityType: entityType,
    ));
  }
  entries.sort((left, right) => left.path.compareTo(right.path));
  return entries;
}

bool _isExcluded(String path) => _excludedPathClass(path) != null;

String _sourceChecksum(List<_FileEntry> entries) {
  final sorted = entries.toList()..sort((a, b) => a.path.compareTo(b.path));
  final builder = BytesBuilder(copy: false);
  for (final entry in sorted) {
    builder
      ..add(utf8.encode(entry.path))
      ..addByte(0)
      ..add(utf8.encode(entry.sha256))
      ..addByte(0)
      ..add(utf8.encode(entry.size.toString()))
      ..addByte(0)
      ..add(utf8.encode(entry.mode.toString()))
      ..addByte(0)
      ..add(utf8.encode(entry.entityType))
      ..addByte(10);
  }
  return _sha256(builder.takeBytes());
}

Uint8List _inventoryNul(List<_FileEntry> entries) {
  final sorted = entries.toList()..sort((a, b) => a.path.compareTo(b.path));
  final builder = BytesBuilder(copy: false);
  for (final entry in sorted) {
    for (final field in <String>[
      entry.path,
      entry.sha256,
      entry.size.toString(),
      entry.mode.toString(),
      entry.entityType,
      entry.tracked ? 'tracked' : 'untracked',
    ]) {
      builder
        ..add(utf8.encode(field))
        ..addByte(0);
    }
  }
  return builder.takeBytes();
}

String _pathClassificationsDigest(
  List<_PathClassification> classifications,
) {
  final sorted = classifications.toList()
    ..sort((left, right) => left.path.compareTo(right.path));
  return _sha256(utf8.encode(
    jsonEncode(sorted.map((entry) => entry.toJson()).toList()),
  ));
}

String get _emptyAcceptedChain => _sha256(const <int>[]);

String _extendAcceptedChain(String previous, String patchSha256) => _sha256(
      utf8.encode('$previous\u0000$patchSha256\u0000'),
    );

String _captureDigest({
  required String head,
  required String checkpoint,
  required String planPath,
  required String planSha256,
  required String ownershipSha256,
  required String ownershipPath,
  required String inventoryNulSha256,
  required String sourceChecksum,
  required String pathClassificationsSha256,
  required String protectedHunksSha256,
  required String headGitPatchSha256,
  required String headPatchSha256,
  required String acceptedChainSha256,
}) =>
    _sha256(utf8.encode(<String>[
      head,
      checkpoint,
      planPath,
      planSha256,
      ownershipSha256,
      ownershipPath,
      inventoryNulSha256,
      sourceChecksum,
      pathClassificationsSha256,
      protectedHunksSha256,
      headGitPatchSha256,
      headPatchSha256,
      acceptedChainSha256,
    ].join('\u0000')));

Map<String, Object?> _protectedHunksToJson(
  Map<String, List<_LineRange>> protected,
) {
  final paths = protected.keys.toList()..sort();
  return <String, Object?>{
    for (final path in paths)
      path: protected[path]!
          .map((range) => <String, int>{
                'start': range.start,
                'count': range.count,
              })
          .toList(),
  };
}

Map<String, List<_LineRange>> _protectedHunksFromJson(Object? value) {
  final paths = _stringMap(value, 'protected hunk paths');
  final result = <String, List<_LineRange>>{};
  for (final entry in paths.entries) {
    final path = _ownedPath(entry.key, 'protected hunk path');
    result[path] = _objectList(entry.value, 'protected hunks').map((value) {
      final map = _stringMap(value, 'protected hunk');
      _onlyKeys(map, const <String>{'start', 'count'}, 'protected hunk');
      final start = _requiredInt(map, 'start');
      final count = _requiredInt(map, 'count');
      if (start < 1 || count < 0) {
        throw const _SnapshotFailure(
          'malformed_manifest',
          'Protected hunk ranges must be nonnegative one-based ranges.',
        );
      }
      return _LineRange(start, count);
    }).toList();
  }
  return result;
}

String _protectedHunksDigest(Map<String, List<_LineRange>> protected) {
  final bytes = utf8.encode(
    '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          'schema_version': 1,
          'paths': _protectedHunksToJson(protected),
        })}\n',
  );
  return _sha256(bytes);
}

bool _protectedHunksEqual(
  Map<String, List<_LineRange>> left,
  Map<String, List<_LineRange>> right,
) =>
    _protectedHunksDigest(left) == _protectedHunksDigest(right);

Map<String, List<_LineRange>> _advanceProtectedHunks(
  Directory preimageRoot,
  _VerifiedPatch patch,
  Map<String, List<_LineRange>> current,
) {
  final advanced = <String, List<_LineRange>>{
    for (final entry in current.entries)
      entry.key: List<_LineRange>.from(entry.value),
  };
  final temporary =
      Directory.systemTemp.createTempSync('source-snapshot-hunks-');
  try {
    for (final change in patch.changes) {
      final ranges = advanced[change.path];
      if (ranges == null) continue;
      if (change.resultSha256 == null || change.entityType != 'file') {
        advanced.remove(change.path);
        continue;
      }
      final before = _safeFile(preimageRoot, change.path);
      if (FileSystemEntity.typeSync(before.path, followLinks: false) !=
          FileSystemEntityType.file) {
        advanced.remove(change.path);
        continue;
      }
      final after = _safeFile(temporary, change.path);
      _writeEntity(
        after.path,
        change.entityType!,
        change.resultBytes,
        change.mode!,
      );
      final hunks = _diffHunks(before, after);
      final mapped = <_LineRange>[];
      for (final range in ranges) {
        var shift = 0;
        var changed = false;
        for (final hunk in hunks) {
          if (hunk.oldRange.endExclusive <= range.start) {
            shift += hunk.newRange.count - hunk.oldRange.count;
          } else if (hunk.oldRange.start < range.endExclusive &&
              range.start < hunk.oldRange.endExclusive) {
            changed = true;
            break;
          }
        }
        if (!changed) mapped.add(_LineRange(range.start + shift, range.count));
      }
      if (mapped.isEmpty) {
        advanced.remove(change.path);
      } else {
        advanced[change.path] = mapped;
      }
    }
    return advanced;
  } finally {
    if (temporary.existsSync()) temporary.deleteSync(recursive: true);
  }
}

String _sha256(List<int> bytes) => sha256.convert(bytes).toString();

bool _bytesEqual(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

List<String> _splitNull(List<int> bytes) {
  final paths = <String>[];
  var start = 0;
  for (var index = 0; index <= bytes.length; index++) {
    if (index == bytes.length || bytes[index] == 0) {
      if (index > start) {
        paths.add(
            utf8.decode(bytes.sublist(start, index), allowMalformed: false));
      }
      start = index + 1;
    }
  }
  return paths;
}

Directory _directory(String path) {
  var directory = Directory(p.absolute(path));
  if (!directory.existsSync()) {
    throw _SnapshotFailure(
        'missing_directory', 'Directory does not exist: $path');
  }
  directory = Directory(directory.resolveSymbolicLinksSync());
  return directory;
}

Directory _absoluteFromRoot(Directory root, String path) =>
    Directory(p.isAbsolute(path)
        ? p.normalize(path)
        : p.normalize(p.join(root.path, path)));

File _fileFromRoot(Directory root, String path) {
  var file = File(p.isAbsolute(path)
      ? p.normalize(path)
      : p.normalize(p.join(root.path, path)));
  if (file.existsSync()) file = File(file.resolveSymbolicLinksSync());
  return file;
}

File _safeFile(Directory root, String relative) {
  return File(_safeEntity(root, relative).path);
}

FileSystemEntity _safeEntity(Directory root, String relative) {
  final normalized = p.posix.normalize(relative.replaceAll('\\', '/'));
  if (p.posix.isAbsolute(normalized) ||
      normalized == '..' ||
      normalized.startsWith('../')) {
    throw _SnapshotFailure('unsafe_path', 'Unsafe relative path: $relative');
  }
  final rootPath = p.normalize(p.absolute(root.path));
  final filePath = p.normalize(p.joinAll(<String>[
    rootPath,
    ...p.posix.split(normalized),
  ]));
  if (!p.isWithin(rootPath, filePath)) {
    throw _SnapshotFailure('unsafe_path', 'Path escapes root: $relative');
  }
  var cursor = rootPath;
  final segments = p.posix.split(normalized);
  for (final segment in segments.take(segments.length - 1)) {
    cursor = p.join(cursor, segment);
    if (FileSystemEntity.typeSync(cursor, followLinks: false) ==
        FileSystemEntityType.link) {
      throw _SnapshotFailure(
        'symlink_traversal',
        'Path traverses a symlink: $relative',
      );
    }
  }
  return File(filePath);
}

String? _entityType(String path) {
  return switch (FileSystemEntity.typeSync(path, followLinks: false)) {
    FileSystemEntityType.file => 'file',
    FileSystemEntityType.link => 'symlink',
    FileSystemEntityType.notFound => null,
    _ => throw _SnapshotFailure(
        'unsupported_entity',
        'Only regular files and symbolic links are supported: $path',
      ),
  };
}

Uint8List _entityBytes(String path, String entityType) {
  if (entityType == 'symlink') {
    return Uint8List.fromList(utf8.encode(Link(path).targetSync()));
  }
  return File(path).readAsBytesSync();
}

void _writeEntity(
  String path,
  String entityType,
  List<int> bytes,
  int mode,
) {
  _deleteEntity(path);
  Directory(p.dirname(path)).createSync(recursive: true);
  if (entityType == 'symlink') {
    Link(path).createSync(utf8.decode(bytes, allowMalformed: false));
  } else {
    File(path).writeAsBytesSync(bytes, flush: true);
    _setMode(path, mode);
  }
}

void _deleteEntity(String path) {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  if (type == FileSystemEntityType.file) {
    File(path).deleteSync();
  } else if (type == FileSystemEntityType.link) {
    Link(path).deleteSync();
  } else if (type != FileSystemEntityType.notFound) {
    throw _SnapshotFailure(
      'unsupported_entity',
      'Refusing to delete a non-file entity: $path',
    );
  }
}

void _copyEntry(Directory source, Directory destination, _FileEntry entry) {
  final sourceEntity = _safeEntity(source, entry.path);
  final bytes = _entityBytes(sourceEntity.path, entry.entityType);
  final destinationEntity = _safeEntity(destination, entry.path);
  _writeEntity(
    destinationEntity.path,
    entry.entityType,
    bytes,
    entry.mode,
  );
}

String _ownedPath(Object? value, String context) {
  if (value is! String || value.isEmpty) {
    throw _SnapshotFailure(
        'invalid_path', '$context must be a non-empty string.');
  }
  if (value.contains('...') || value.contains('…')) {
    throw _SnapshotFailure('ellipsis_path', 'Ellipsis is forbidden in $value.');
  }
  if (RegExp(r'[\*?\[\]{}]').hasMatch(value)) {
    throw _SnapshotFailure(
        'glob_path', 'Glob metacharacters are forbidden in $value.');
  }
  final normalized = p.posix.normalize(value);
  final canonical = value.endsWith('/') ? '$normalized/' : normalized;
  if (p.posix.isAbsolute(value) ||
      normalized == '..' ||
      normalized.startsWith('../') ||
      canonical != value) {
    throw _SnapshotFailure('unsafe_path', 'Ownership path is unsafe: $value');
  }
  return value;
}

List<String> _pathList(Object? value, String context) =>
    _stringList(value, context)
        .map((path) => _ownedPath(path, context))
        .toList();

Map<String, Object?> _stringMap(Object? value, String context) {
  if (value == null) {
    return <String, Object?>{};
  }
  if (value is YamlMap) {
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw _SnapshotFailure(
          'malformed_input',
          '$context has a non-string key.',
        );
      }
      if (result.containsKey(entry.key)) {
        throw _SnapshotFailure(
          'duplicate_yaml_key',
          '$context has a duplicate key: ${entry.key}.',
        );
      }
      result[entry.key] = _plainYaml(entry.value, context);
    }
    return result;
  }
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw _SnapshotFailure(
            'malformed_input', '$context has a non-string key.');
      }
      result[entry.key! as String] = entry.value;
    }
    return result;
  }
  throw _SnapshotFailure('malformed_input', '$context must be a map.');
}

Object? _plainYaml(Object? value, String context) {
  if (value is YamlMap) {
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw _SnapshotFailure(
          'malformed_input',
          '$context has a non-string key.',
        );
      }
      if (result.containsKey(entry.key)) {
        throw _SnapshotFailure(
          'duplicate_yaml_key',
          '$context has a duplicate key: ${entry.key}.',
        );
      }
      result[entry.key] = _plainYaml(entry.value, context);
    }
    return result;
  }
  if (value is YamlList) {
    return value.map((entry) => _plainYaml(entry, context)).toList();
  }
  return value;
}

List<Object?> _objectList(Object? value, String context) {
  if (value == null) {
    return <Object?>[];
  }
  if (value is List) {
    return value.cast<Object?>();
  }
  throw _SnapshotFailure('malformed_input', '$context must be a list.');
}

List<String> _stringList(Object? value, String context) {
  final values = _objectList(value, context);
  if (values.any((item) => item is! String || item.isEmpty)) {
    throw _SnapshotFailure(
      'malformed_input',
      '$context must contain non-empty strings.',
    );
  }
  return values.cast<String>();
}

List<String> _stringListAllowEmpty(Object? value, String context) {
  final values = _objectList(value, context);
  if (values.any((item) => item is! String)) {
    throw _SnapshotFailure(
      'malformed_input',
      '$context must contain strings.',
    );
  }
  return values.cast<String>();
}

void _onlyKeys(Map<String, Object?> map, Set<String> allowed, String context) {
  final unknown = map.keys.where((key) => !allowed.contains(key)).toList();
  if (unknown.isNotEmpty) {
    throw _SnapshotFailure(
      'unknown_key',
      '$context has unknown key(s): ${unknown.join(', ')}',
    );
  }
}

Map<String, Object?> _jsonMap(File file, String context) {
  try {
    return _stringMap(
      jsonDecode(file.readAsStringSync()),
      context,
    );
  } catch (error) {
    if (error is _SnapshotFailure) {
      rethrow;
    }
    throw _SnapshotFailure('malformed_json', 'Invalid $context JSON: $error');
  }
}

void _expectSchemaOne(Map<String, Object?> map, String context) {
  if (map['schema_version'] != 1) {
    throw _SnapshotFailure(
      'unsupported_schema',
      '$context schema_version must be 1.',
    );
  }
}

String _requiredString(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! String || value.isEmpty) {
    throw _SnapshotFailure(
        'malformed_input', '$key must be a non-empty string.');
  }
  return value;
}

int _requiredInt(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is! int) {
    throw _SnapshotFailure('malformed_input', '$key must be an integer.');
  }
  return value;
}

void _writeJson(File file, Object value) {
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(value)}\n',
      flush: true);
}

void _writeJsonAtomic(File file, Object value) {
  file.parent.createSync(recursive: true);
  final temporary = File('${file.path}.tmp-$pid');
  try {
    _writeJson(temporary, value);
    temporary.renameSync(file.path);
  } catch (_) {
    if (temporary.existsSync()) {
      temporary.deleteSync();
    }
    rethrow;
  }
}

void _setMode(String path, int mode) {
  if (!Platform.isWindows) {
    final result =
        Process.runSync('chmod', <String>[mode.toRadixString(8), path]);
    if (result.exitCode != 0) {
      throw _SnapshotFailure('chmod_failed', 'Could not set mode on $path.');
    }
  }
}

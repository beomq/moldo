import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final projectRoot = Directory.current.absolute;
  final tool = File(
    '${projectRoot.path}/scripts/qa/source_snapshot.dart',
  ).absolute.path;
  final packages = File(
    '${projectRoot.path}/.dart_tool/package_config.json',
  ).absolute.path;

  test('canonical ownership accepts the current approved digest', () async {
    final result = await _cli(projectRoot, tool, packages, <String>[
      'validate-ownership',
      '--root',
      projectRoot.path,
      '--ownership',
      '.omo/plans/moldo-release-readiness-audit-owned-ranges.yaml',
      '--expected-sha256',
      '85143e6e5afe00c2e1124f4eaf82021260513606b38f2151ab88f6873f8e5e64',
    ]);

    _expectSuccess(result);
    final payload = jsonDecode(result.stdout as String) as Map<String, dynamic>;
    expect(payload['tasks'], 34);
    expect(payload['sha256'],
        '85143e6e5afe00c2e1124f4eaf82021260513606b38f2151ab88f6873f8e5e64');
  });

  test('rejects unlisted path and stale preimage', () async {
    final sandbox =
        Directory.systemTemp.createTempSync('source-snapshot-mutation-');
    addTearDown(() {
      if (sandbox.existsSync()) sandbox.deleteSync(recursive: true);
    });
    final root = Directory('${sandbox.path}/fixture')..createSync();
    _writeFixture(root);
    await _git(root, <String>['init', '-q']);
    await _git(
        root, <String>['config', 'user.email', 'fixture@example.invalid']);
    await _git(root, <String>['config', 'user.name', 'Fixture']);
    await _git(root, <String>['add', '.']);
    await _git(root, <String>['commit', '-qm', 'baseline']);

    final ownership = File('${root.path}/ownership.yaml')
      ..writeAsStringSync(_ownershipYaml);
    final baseline = Directory('${sandbox.path}/baseline');
    _expectSuccess(await _cli(root, tool, packages, <String>[
      'capture',
      '--root',
      root.path,
      '--output',
      baseline.path,
      '--ownership',
      ownership.path,
    ]));
    final exported = Directory('${sandbox.path}/exported');
    _expectSuccess(await _cli(root, tool, packages, <String>[
      'export',
      '--baseline',
      baseline.path,
      '--output',
      exported.path,
    ]));

    final allowedCandidate = Directory('${sandbox.path}/allowed-candidate');
    _copyTree(exported, allowedCandidate);
    final allowedSample = File('${allowedCandidate.path}/lib/sample.dart');
    allowedSample.writeAsStringSync(allowedSample
        .readAsStringSync()
        .replaceFirst("print('base')", "print('owned change')"));
    final allowedPatch = File('${sandbox.path}/allowed.patch.json');
    _expectSuccess(await _verify(
      root,
      tool,
      packages,
      baseline,
      allowedCandidate,
      ownership,
      '1',
      allowedPatch,
    ));

    final unlistedCandidate = Directory('${sandbox.path}/unlisted-candidate');
    _copyTree(exported, unlistedCandidate);
    File('${unlistedCandidate.path}/lib/한글 space.bin')
        .writeAsBytesSync(<int>[1, 2, 3]);
    final unlisted = await _verify(
      root,
      tool,
      packages,
      baseline,
      unlistedCandidate,
      ownership,
      '1',
      File('${sandbox.path}/unlisted.patch.json'),
    );

    final staleDestination = Directory('${sandbox.path}/stale-destination');
    _copyTree(exported, staleDestination);
    await _git(staleDestination, <String>['init', '-q']);
    File('${staleDestination.path}/lib/sample.dart')
        .writeAsStringSync('stale destination bytes\n');
    final stale = await _cli(root, tool, packages, <String>[
      'apply-patch',
      '--root',
      staleDestination.path,
      '--baseline',
      baseline.path,
      '--patch',
      allowedPatch.path,
    ]);

    final violations = <String>[];
    if (unlisted.exitCode == 0 ||
        !unlisted.stderr.contains('"error":"path_not_owned"')) {
      violations.add('unlisted_path');
    }
    if (stale.exitCode == 0 ||
        !stale.stderr.contains('"error":"stale_preimage"')) {
      violations.add('stale_preimage');
    }
    expect(
      violations,
      isEmpty,
      reason: 'unlisted_path and stale_preimage must both reject before write',
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('CLI captures, chains, verifies, and atomically applies source',
      () async {
    final sandbox =
        Directory.systemTemp.createTempSync('source-snapshot-test-');
    addTearDown(() {
      if (sandbox.existsSync()) sandbox.deleteSync(recursive: true);
    });
    final root = Directory('${sandbox.path}/fixture')..createSync();
    _writeFixture(root);
    await _git(root, <String>['init', '-q']);
    await _git(
        root, <String>['config', 'user.email', 'fixture@example.invalid']);
    await _git(root, <String>['config', 'user.name', 'Fixture']);
    await _git(root, <String>['add', '.']);
    await _git(root, <String>['commit', '-qm', 'baseline']);

    final sample = File('${root.path}/lib/sample.dart');
    sample.writeAsStringSync(sample.readAsStringSync().replaceFirst(
          "print('head user')",
          "print('dirty user')",
        ));
    File('${root.path}/lib/emptied-after-head.txt').writeAsStringSync('');
    final koreanBinary = File('${root.path}/lib/한글 space.bin')
      ..writeAsBytesSync(<int>[0, 255, 1, 128, 10, 0]);
    Link('${root.path}/lib/한글 link').createSync('한글 space.bin');
    final newlineBinary = File('${root.path}/lib/line\nbreak.bin')
      ..writeAsBytesSync(<int>[3, 0, 4, 10]);
    Link('${root.path}/lib/dangling link').createSync('../missing-target');
    File('${root.path}/.omc/generated.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"generated":true}\n');
    File('${root.path}/cmux-remote/session.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('unrelated workspace bytes\n');
    File('${root.path}/android/app/.cxx/cache.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('native cache\n');
    File('${root.path}/android/app/src/main/res/values/strings.xml')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
          '<resources><string name="fixture">local</string></resources>\n');
    File('${root.path}/analyze_out.txt').writeAsStringSync('generated log\n');
    File('${root.path}/test_out.txt').writeAsStringSync('generated log\n');
    File('${root.path}/build/generated.tmp')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('ignored generated bytes');
    await _createNestedRepository(Directory('${root.path}/nested-repo'));

    final ownership = File('${root.path}/ownership.yaml')
      ..writeAsStringSync(_ownershipYaml);
    final baseline = Directory('${sandbox.path}/baseline');
    final capture = await _cli(
      root,
      tool,
      packages,
      <String>[
        'capture',
        '--root',
        root.path,
        '--output',
        baseline.path,
        '--ownership',
        ownership.path,
      ],
    );
    _expectSuccess(capture);

    final manifest = jsonDecode(
      File('${baseline.path}/manifest.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(manifest['schema_version'], 2);
    expect(manifest['baseline_version'], 5);
    expect(manifest['checkpoint'], isNotEmpty);
    expect(manifest['plan_path'], 'fixture-plan.md');
    expect(manifest['plan_sha256'], hasLength(64));
    expect(manifest['path_classifications_sha256'], hasLength(64));
    expect(manifest['head'], isNotEmpty);
    expect(manifest['inventory_nul_sha256'], hasLength(64));
    expect(manifest['accepted_chain_sha256'], hasLength(64));
    expect(manifest['capture_digest'], hasLength(64));
    expect(manifest['protected_hunks_sha256'], hasLength(64));
    final paths = (manifest['files'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((entry) => entry['path'])
        .toSet();
    expect(paths, contains('lib/한글 space.bin'));
    expect(paths, contains('lib/한글 link'));
    expect(paths, contains('lib/line\nbreak.bin'));
    expect(paths, contains('lib/dangling link'));
    expect(paths, contains('nested-repo/nested.txt'));
    expect(paths, contains('config/ignored-owned.txt'));
    expect(paths, isNot(contains('build/generated.tmp')));
    expect(paths, isNot(contains('.omc/generated.json')));
    expect(paths, isNot(contains('cmux-remote/session.txt')));
    expect(
        paths, isNot(contains('android/app/src/main/res/values/strings.xml')));
    expect(paths, isNot(contains('analyze_out.txt')));
    expect(paths, isNot(contains('test_out.txt')));
    expect(paths, isNot(contains('nested-repo')));
    final classifications = (manifest['path_classifications'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final classes = <String, String>{
      for (final entry in classifications)
        entry['path'] as String: entry['class'] as String,
    };
    expect(classes['.omc/generated.json'], 'generated');
    expect(classes['cmux-remote/session.txt'], 'unrelated-project');
    expect(classes['android/app/.cxx/cache.txt'], 'generated');
    expect(
        classes['android/app/src/main/res/values/strings.xml'], 'secret-local');
    expect(classes['analyze_out.txt'], 'generated');
    expect(classes['test_out.txt'], 'generated');
    expect(classes['lib/한글 space.bin'], 'protected-user');
    expect(
        manifest['ignored_plan_owned'], contains('config/ignored-owned.txt'));
    expect(manifest['nested_git_policy'], contains('recursive'));
    final nestedMetadata = (manifest['nested_repositories'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .single;
    expect(nestedMetadata['files'], 2);
    final protectedManifest = jsonDecode(
      File('${baseline.path}/protected-hunks.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final emptiedRange = (protectedManifest['paths']
            ['lib/emptied-after-head.txt'] as List<dynamic>)
        .single as Map<String, dynamic>;
    expect(emptiedRange, <String, dynamic>{'start': 1, 'count': 0});

    final missingProtected = Directory('${sandbox.path}/missing-protected');
    _copyTree(baseline, missingProtected);
    File('${missingProtected.path}/protected-hunks.json').deleteSync();
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'export',
        '--baseline',
        missingProtected.path,
        '--output',
        '${sandbox.path}/missing-protected-export',
      ]),
      'missing_protected_hunks',
    );

    final cleanExport = Directory('${sandbox.path}/clean-export');
    _expectSuccess(await _cli(
      root,
      tool,
      packages,
      <String>[
        'export',
        '--baseline',
        baseline.path,
        '--output',
        cleanExport.path,
      ],
    ));
    expect(
      File('${cleanExport.path}/lib/한글 space.bin').readAsBytesSync(),
      koreanBinary.readAsBytesSync(),
    );
    expect(
        Link('${cleanExport.path}/lib/한글 link').targetSync(), '한글 space.bin');
    expect(
      File('${cleanExport.path}/lib/line\nbreak.bin').readAsBytesSync(),
      newlineBinary.readAsBytesSync(),
    );
    expect(Link('${cleanExport.path}/lib/dangling link').targetSync(),
        '../missing-target');

    final candidate1 = Directory('${sandbox.path}/candidate-1');
    _copyTree(cleanExport, candidate1);
    final candidateSample = File('${candidate1.path}/lib/sample.dart');
    candidateSample.writeAsStringSync(
      candidateSample.readAsStringSync().replaceFirst(
            "print('base')",
            "print('accepted one')",
          ),
    );
    final candidateScript = File('${candidate1.path}/scripts/run.sh')
      ..writeAsStringSync('#!/bin/sh\necho changed\n');
    await Process.run('chmod', <String>['700', candidateScript.path]);
    File('${candidate1.path}/lib/new.bin').writeAsBytesSync(<int>[9, 0, 8]);
    File('${candidate1.path}/docs/old-name.txt').deleteSync();
    File('${candidate1.path}/docs/new-name.txt').writeAsStringSync('renamed\n');
    Link('${candidate1.path}/lib/new.link').createSync('new.bin');
    final patch1 = File('${sandbox.path}/task-1.patch.json');
    final verifyResult = await _cli(
      root,
      tool,
      packages,
      <String>[
        'verify-patch',
        '--baseline',
        baseline.path,
        '--candidate',
        candidate1.path,
        '--ownership',
        ownership.path,
        '--task',
        '1',
        '--output',
        patch1.path,
      ],
    );
    _expectSuccess(verifyResult);

    final destination = Directory('${sandbox.path}/destination');
    _copyTree(cleanExport, destination);
    await _git(destination, <String>['init', '-q']);
    final applyResult = await _cli(
      root,
      tool,
      packages,
      <String>[
        'apply-patch',
        '--root',
        destination.path,
        '--baseline',
        baseline.path,
        '--patch',
        patch1.path,
      ],
    );
    _expectSuccess(applyResult);
    final applyJson =
        jsonDecode(applyResult.stdout as String) as Map<String, dynamic>;
    final receipt = File(applyJson['receipt'] as String);
    expect(receipt.existsSync(), isTrue);
    final receiptJson =
        jsonDecode(receipt.readAsStringSync()) as Map<String, dynamic>;
    expect(receiptJson['result_manifest_sha256'],
        applyJson['result_manifest_sha256']);
    expect(
      File('${destination.path}/lib/sample.dart').readAsBytesSync(),
      candidateSample.readAsBytesSync(),
    );
    expect(File('${destination.path}/lib/new.bin').readAsBytesSync(),
        <int>[9, 0, 8]);
    expect(File('${destination.path}/scripts/run.sh').statSync().mode & 0x1FF,
        0x1C0);
    expect(File('${destination.path}/docs/old-name.txt').existsSync(), isFalse);
    expect(File('${destination.path}/docs/new-name.txt').readAsStringSync(),
        'renamed\n');
    expect(Link('${destination.path}/lib/new.link').targetSync(), 'new.bin');

    final receiptFailure = Directory('${sandbox.path}/receipt-failure');
    _copyTree(cleanExport, receiptFailure);
    await _git(receiptFailure, <String>['init', '-q']);
    final receiptFailureBefore =
        File('${receiptFailure.path}/lib/sample.dart').readAsBytesSync();
    File('${receiptFailure.path}/.git/source-snapshot-receipts')
        .writeAsStringSync('block receipt directory\n');
    final failedReceiptApply = await _cli(root, tool, packages, <String>[
      'apply-patch',
      '--root',
      receiptFailure.path,
      '--baseline',
      baseline.path,
      '--patch',
      patch1.path,
    ]);
    expect(failedReceiptApply.exitCode, isNonZero);
    expect(
      File('${receiptFailure.path}/lib/sample.dart').readAsBytesSync(),
      receiptFailureBefore,
    );
    expect(
      File('${receiptFailure.path}/.git/source-snapshot-journal.json')
          .existsSync(),
      isFalse,
    );
    expect(
      receiptFailure.listSync(recursive: true).where((entity) =>
          entity.path.contains('source-snapshot-stage') ||
          entity.path.contains('source-snapshot-backup')),
      isEmpty,
    );

    final malformedJournal = Directory('${sandbox.path}/malformed-journal');
    _copyTree(cleanExport, malformedJournal);
    await _git(malformedJournal, <String>['init', '-q']);
    final destinationSentinel =
        File('${malformedJournal.path}/lib/sample.dart');
    final destinationBefore = destinationSentinel.readAsBytesSync();
    final stagedSentinel = File('${malformedJournal.path}/staged-sentinel.txt')
      ..writeAsStringSync('do not stage\n');
    final backupSentinel = File('${malformedJournal.path}/backup-sentinel.txt')
      ..writeAsStringSync('do not restore\n');
    final journal = File(
      '${malformedJournal.path}/.git/source-snapshot-journal.json',
    )..writeAsStringSync(jsonEncode(<String, Object?>{
        'schema_version': 1,
        'transaction_id': 'fixture-transaction',
        'patch_sha256': sha256.convert(patch1.readAsBytesSync()).toString(),
        'committed': 1,
        'in_flight': null,
        'complete': false,
        'receipt_written': false,
        'records': <Object?>[
          <String, Object?>{
            'path': 'lib/sample.dart',
            'destination': '${malformedJournal.path}/lib/sample.dart',
            'staged': stagedSentinel.path,
            'backup': backupSentinel.path,
            'had_preimage': true,
          },
        ],
      }));
    final journalBefore = journal.readAsBytesSync();
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        malformedJournal.path,
        '--baseline',
        baseline.path,
        '--patch',
        patch1.path,
      ]),
      'unsafe_journal',
    );
    expect(destinationSentinel.readAsBytesSync(), destinationBefore);
    expect(stagedSentinel.readAsStringSync(), 'do not stage\n');
    expect(backupSentinel.readAsStringSync(), 'do not restore\n');
    expect(journal.readAsBytesSync(), journalBefore);

    Future<void> expectUnsafeJournalState({
      required String name,
      required int committed,
      required int? inFlight,
      required bool complete,
      required List<String> paths,
    }) async {
      final fixture = Directory('${sandbox.path}/unsafe-state-$name');
      _copyTree(cleanExport, fixture);
      await _git(fixture, <String>['init', '-q']);
      const transactionId = 'fixture-transaction';
      final destinations = <File>[];
      final artifacts = <File>[];
      final records = <Object?>[];
      for (final path in paths) {
        final destination = File('${fixture.path}/$path')
          ..createSync(recursive: true);
        if (destination.lengthSync() == 0) {
          destination.writeAsStringSync('destination sentinel\n');
        }
        final basename = destination.uri.pathSegments.last;
        final staged = File(
          '${destination.parent.path}/'
          '.$basename.source-snapshot-stage-$transactionId',
        )..writeAsStringSync('staged sentinel\n');
        final backup = File(
          '${destination.parent.path}/'
          '.$basename.source-snapshot-backup-$transactionId',
        )..writeAsStringSync('backup sentinel\n');
        destinations.add(destination);
        artifacts.addAll(<File>[staged, backup]);
        records.add(<String, Object?>{
          'path': path,
          'destination': destination.path,
          'staged': staged.path,
          'backup': backup.path,
          'had_preimage': true,
        });
      }
      final destinationBytes =
          destinations.map((file) => file.readAsBytesSync()).toList();
      final artifactBytes =
          artifacts.map((file) => file.readAsBytesSync()).toList();
      final stateJournal = File(
        '${fixture.path}/.git/source-snapshot-journal.json',
      )..writeAsStringSync(jsonEncode(<String, Object?>{
          'schema_version': 1,
          'transaction_id': transactionId,
          'patch_sha256': sha256.convert(patch1.readAsBytesSync()).toString(),
          'committed': committed,
          'in_flight': inFlight,
          'complete': complete,
          'receipt_written': false,
          'records': records,
        }));
      final journalBytes = stateJournal.readAsBytesSync();

      _expectFailure(
        await _cli(root, tool, packages, <String>[
          'apply-patch',
          '--root',
          fixture.path,
          '--baseline',
          baseline.path,
          '--patch',
          patch1.path,
        ]),
        'unsafe_journal',
      );
      for (var index = 0; index < destinations.length; index++) {
        expect(destinations[index].readAsBytesSync(), destinationBytes[index]);
      }
      for (var index = 0; index < artifacts.length; index++) {
        expect(artifacts[index].readAsBytesSync(), artifactBytes[index]);
      }
      expect(stateJournal.readAsBytesSync(), journalBytes);
    }

    await expectUnsafeJournalState(
      name: 'impossible-complete',
      committed: 0,
      inFlight: null,
      complete: true,
      paths: <String>['lib/sample.dart'],
    );
    await expectUnsafeJournalState(
      name: 'mismatched-in-flight',
      committed: 0,
      inFlight: 1,
      complete: false,
      paths: <String>['lib/sample.dart', 'new.txt'],
    );

    final export1 = Directory('${sandbox.path}/export-1');
    _expectSuccess(await _cli(
      root,
      tool,
      packages,
      <String>[
        'export',
        '--baseline',
        baseline.path,
        '--output',
        export1.path,
        '--patch',
        patch1.path,
      ],
    ));
    final export1Manifest = jsonDecode(
      File('${export1.path}/.source-snapshot.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(export1Manifest['protected_hunks'], isNotEmpty);
    expect(export1Manifest['protected_hunks_sha256'], hasLength(64));
    expect(export1Manifest['accepted_chain_sha256'], hasLength(64));
    final exportedSample = (export1Manifest['files'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .singleWhere((entry) => entry['path'] == 'lib/sample.dart');
    expect(exportedSample['tracked'], isTrue);
    final candidate2 = Directory('${sandbox.path}/candidate-2');
    _copyTree(export1, candidate2);
    final secondSample = File('${candidate2.path}/lib/sample.dart');
    secondSample.writeAsStringSync(
      secondSample.readAsStringSync().replaceFirst(
            "print('accepted one')",
            "print('accepted two')",
          ),
    );
    final patch2 = File('${sandbox.path}/task-2.patch.json');
    _expectSuccess(await _cli(
      root,
      tool,
      packages,
      <String>[
        'verify-patch',
        '--baseline',
        export1.path,
        '--candidate',
        candidate2.path,
        '--ownership',
        ownership.path,
        '--task',
        '2',
        '--output',
        patch2.path,
      ],
    ));
    final chainA = Directory('${sandbox.path}/chain-a');
    final chainB = Directory('${sandbox.path}/chain-b');
    for (final output in <Directory>[chainA, chainB]) {
      _expectSuccess(await _cli(
        root,
        tool,
        packages,
        <String>[
          'export',
          '--baseline',
          baseline.path,
          '--output',
          output.path,
          '--patch',
          patch1.path,
          '--patch',
          patch2.path,
        ],
      ));
    }
    expect(
      File('${chainA.path}/.source-snapshot.json').readAsBytesSync(),
      File('${chainB.path}/.source-snapshot.json').readAsBytesSync(),
    );
    expect(
      File('${chainA.path}/lib/sample.dart').readAsBytesSync(),
      File('${chainB.path}/lib/sample.dart').readAsBytesSync(),
    );

    final missingPrior = await _cli(
      root,
      tool,
      packages,
      <String>[
        'export',
        '--baseline',
        baseline.path,
        '--output',
        '${sandbox.path}/missing-prior',
        '--patch',
        patch2.path,
      ],
    );
    _expectFailure(missingPrior, 'patch_order_mismatch');
    final reordered = await _cli(
      root,
      tool,
      packages,
      <String>[
        'export',
        '--baseline',
        baseline.path,
        '--output',
        '${sandbox.path}/reordered',
        '--patch',
        patch2.path,
        '--patch',
        patch1.path,
      ],
    );
    _expectFailure(reordered, 'patch_order_mismatch');

    final unlisted = Directory('${sandbox.path}/unlisted');
    _copyTree(cleanExport, unlisted);
    File('${unlisted.path}/lib/한글 space.bin').writeAsBytesSync(<int>[1, 2, 3]);
    _expectFailure(
      await _verify(root, tool, packages, baseline, unlisted, ownership, '1',
          File('${sandbox.path}/unlisted.patch')),
      'path_not_owned',
    );

    final protected = Directory('${sandbox.path}/protected');
    _copyTree(cleanExport, protected);
    final protectedSample = File('${protected.path}/lib/sample.dart');
    protectedSample.writeAsStringSync(
      protectedSample.readAsStringSync().replaceFirst(
            "print('dirty user')",
            "print('worker overwrite')",
          ),
    );
    _expectFailure(
      await _verify(root, tool, packages, baseline, protected, ownership, '1',
          File('${sandbox.path}/protected.patch')),
      'protected_user_hunk',
    );

    final modeChange = Directory('${sandbox.path}/mode-change');
    _copyTree(cleanExport, modeChange);
    await Process.run(
      'chmod',
      <String>['700', '${modeChange.path}/lib/sample.dart'],
    );
    _expectFailure(
      await _verify(root, tool, packages, baseline, modeChange, ownership, '1',
          File('${sandbox.path}/mode-change.patch')),
      'out_of_range_change',
    );

    final entityChange = Directory('${sandbox.path}/entity-change');
    _copyTree(cleanExport, entityChange);
    File('${entityChange.path}/lib/sample.dart').deleteSync();
    Link('${entityChange.path}/lib/sample.dart').createSync('new.bin');
    _expectFailure(
      await _verify(root, tool, packages, baseline, entityChange, ownership,
          '1', File('${sandbox.path}/entity-change.patch')),
      'out_of_range_change',
    );

    final widened = File('${sandbox.path}/widened.yaml')
      ..writeAsStringSync('${ownership.readAsStringSync()}\n# widened\n');
    _expectFailure(
      await _verify(root, tool, packages, baseline, candidate1, widened, '1',
          File('${sandbox.path}/widened.patch')),
      'ownership_digest_mismatch',
    );

    final selfWidened = Directory('${sandbox.path}/self-widened');
    _copyTree(cleanExport, selfWidened);
    File('${selfWidened.path}/ownership.yaml').writeAsStringSync(
      '${ownership.readAsStringSync()}\n# self widened\n',
    );
    _expectFailure(
      await _verify(root, tool, packages, baseline, selfWidened, ownership, '1',
          File('${sandbox.path}/self-widened.patch')),
      'immutable_manifest',
    );

    final protectedApply = Directory('${sandbox.path}/protected-apply');
    _copyTree(cleanExport, protectedApply);
    await _git(protectedApply, <String>['init', '-q']);
    final forgedProtectedPatch = File('${sandbox.path}/forged-protected.patch');
    _forgeProtectedResult(patch1, forgedProtectedPatch);
    final protectedApplyBefore =
        File('${protectedApply.path}/lib/sample.dart').readAsBytesSync();
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        protectedApply.path,
        '--baseline',
        baseline.path,
        '--patch',
        forgedProtectedPatch.path,
      ]),
      'protected_user_hunk',
    );
    expect(File('${protectedApply.path}/lib/sample.dart').readAsBytesSync(),
        protectedApplyBefore);

    final metadataApply = Directory('${sandbox.path}/metadata-apply');
    _copyTree(cleanExport, metadataApply);
    await _git(metadataApply, <String>['init', '-q']);
    final forgedMetadataPatch = File('${sandbox.path}/forged-metadata.patch');
    _forgeMetadata(patch1, forgedMetadataPatch);
    final metadataApplyBefore =
        File('${metadataApply.path}/lib/sample.dart').readAsBytesSync();
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        metadataApply.path,
        '--baseline',
        baseline.path,
        '--patch',
        forgedMetadataPatch.path,
      ]),
      'provenance_mismatch',
    );
    expect(File('${metadataApply.path}/lib/sample.dart').readAsBytesSync(),
        metadataApplyBefore);

    final misleading = Directory('${sandbox.path}/misleading');
    _copyTree(cleanExport, misleading);
    await _git(misleading, <String>['init', '-q']);
    final forgedChecksumPatch = File('${sandbox.path}/forged-checksum.patch');
    final forgedChecksum =
        jsonDecode(patch1.readAsStringSync()) as Map<String, dynamic>;
    forgedChecksum['result_manifest_sha256'] = '0' * 64;
    forgedChecksumPatch.writeAsStringSync(jsonEncode(forgedChecksum));
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        misleading.path,
        '--baseline',
        baseline.path,
        '--patch',
        forgedChecksumPatch.path,
      ]),
      'malformed_patch',
    );

    final stale = Directory('${sandbox.path}/stale');
    _copyTree(cleanExport, stale);
    await _git(stale, <String>['init', '-q']);
    final staleSample = File('${stale.path}/lib/sample.dart')
      ..writeAsStringSync('stale destination bytes');
    final staleBefore = staleSample.readAsBytesSync();
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        stale.path,
        '--baseline',
        baseline.path,
        '--patch',
        patch1.path,
      ]),
      'stale_preimage',
    );
    expect(staleSample.readAsBytesSync(), staleBefore);

    final createRace = Directory('${sandbox.path}/create-race');
    _copyTree(cleanExport, createRace);
    await _git(createRace, <String>['init', '-q']);
    final racedFile = File('${createRace.path}/lib/new.bin')
      ..writeAsStringSync('raced');
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        createRace.path,
        '--baseline',
        baseline.path,
        '--patch',
        patch1.path,
      ]),
      'stale_preimage',
    );
    expect(racedFile.readAsStringSync(), 'raced');

    final interrupted = Directory('${sandbox.path}/interrupted');
    _copyTree(cleanExport, interrupted);
    await _git(interrupted, <String>['init', '-q']);
    _expectFailure(
      await _cli(
        root,
        tool,
        packages,
        <String>[
          'apply-patch',
          '--root',
          interrupted.path,
          '--baseline',
          baseline.path,
          '--patch',
          patch1.path,
        ],
        environment: <String, String>{
          'SOURCE_SNAPSHOT_FAIL_AFTER_RENAMES': '1',
        },
      ),
      'injected_interruption',
    );
    expect(
      File('${interrupted.path}/lib/sample.dart').readAsBytesSync(),
      File('${cleanExport.path}/lib/sample.dart').readAsBytesSync(),
    );
    _expectSuccess(await _cli(root, tool, packages, <String>[
      'apply-patch',
      '--root',
      interrupted.path,
      '--baseline',
      baseline.path,
      '--patch',
      patch1.path,
    ]));
    expect(
      File('${interrupted.path}/lib/sample.dart').readAsBytesSync(),
      candidateSample.readAsBytesSync(),
    );
    expect(
      interrupted
          .listSync(recursive: true)
          .where((entity) => entity.path.contains('source-snapshot-stage')),
      isEmpty,
    );

    final crashWindow = Directory('${sandbox.path}/crash-window');
    _copyTree(cleanExport, crashWindow);
    await _git(crashWindow, <String>['init', '-q']);
    final crashed = await _cli(
      root,
      tool,
      packages,
      <String>[
        'apply-patch',
        '--root',
        crashWindow.path,
        '--baseline',
        baseline.path,
        '--patch',
        patch1.path,
      ],
      environment: const <String, String>{
        'SOURCE_SNAPSHOT_CRASH_POINT':
            'after_destination_rename_before_journal',
      },
    );
    expect(crashed.exitCode, 86,
        reason: '${crashed.stdout}\n${crashed.stderr}');
    _expectSuccess(await _cli(root, tool, packages, <String>[
      'apply-patch',
      '--root',
      crashWindow.path,
      '--baseline',
      baseline.path,
      '--patch',
      patch1.path,
    ]));
    expect(
      File('${crashWindow.path}/lib/sample.dart').readAsBytesSync(),
      candidateSample.readAsBytesSync(),
    );
    expect(
      crashWindow.listSync(recursive: true).where((entity) =>
          entity.path.contains('source-snapshot-stage') ||
          entity.path.contains('source-snapshot-backup')),
      isEmpty,
    );

    final shorebirdCandidate = Directory('${sandbox.path}/shorebird-valid');
    _copyTree(cleanExport, shorebirdCandidate);
    File('${shorebirdCandidate.path}/shorebird.yaml')
        .writeAsStringSync('app_id: fixture-app-id\n');
    _expectSuccess(await _verify(
      root,
      tool,
      packages,
      baseline,
      shorebirdCandidate,
      ownership,
      '1',
      File('${sandbox.path}/shorebird-valid.patch'),
    ));
    final shorebirdMalformed = Directory('${sandbox.path}/shorebird-bad');
    _copyTree(cleanExport, shorebirdMalformed);
    File('${shorebirdMalformed.path}/shorebird.yaml')
        .writeAsStringSync('app_id: [unterminated\n');
    _expectFailure(
      await _verify(
        root,
        tool,
        packages,
        baseline,
        shorebirdMalformed,
        ownership,
        '1',
        File('${sandbox.path}/shorebird-bad.patch'),
      ),
      'malformed_yaml',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('CLI rejects malformed ownership, arguments, git, and forged patch',
      () async {
    final sandbox = Directory.systemTemp.createTempSync('source-snapshot-bad-');
    addTearDown(() {
      if (sandbox.existsSync()) sandbox.deleteSync(recursive: true);
    });
    final root = Directory('${sandbox.path}/fixture')..createSync();
    File('${root.path}/sample.txt').writeAsStringSync('sample\n');

    final cases = <String, String>{
      'unknown.yaml': '''
schema_version: 1
plan: p
bogus: true
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks: {"1": {new_files: [new.txt]}}
''',
      'duplicate.yaml': '''
schema_version: 1
plan: p
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks:
  "1": {new_files: [a.txt]}
  "1": {new_files: [b.txt]}
''',
      'glob.yaml': '''
schema_version: 1
plan: p
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks: {"1": {new_files: ["lib/*.dart"]}}
''',
      'selector.yaml': '''
schema_version: 1
plan: p
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks: {"1": {existing: [{path: sample.txt}]}}
''',
      'missing.yaml': '''
schema_version: 1
plan: p
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks: {"1": {existing: [{path: absent.txt, anchors: {start: BOF, end: EOF}}]}}
''',
      'prior.yaml': '''
schema_version: 1
plan: p
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks:
  "1": {new_files: [a.txt]}
  "2": {prior_task_files: [{path: b.txt, from_task: "1", anchors: {start: BOF, end: EOF}}]}
''',
      'duplicate-path.yaml': '''
schema_version: 1
plan: p
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks:
  "1":
    existing:
      - {path: sample.txt, anchors: {start: BOF, end: EOF}}
      - {path: sample.txt, anchors: {start: BOF, end: EOF}}
''',
      'duplicate-selector.yaml': '''
schema_version: 1
plan: p
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks:
  "1":
    existing:
      - {path: sample.txt, ast_symbols: [Sample, Sample]}
''',
      'tag.yaml': '''
schema_version: 1
plan: !untrusted p
policy: {forbid_globs: true, forbid_ellipsis: true}
tasks: {"1": {new_files: [new.txt]}}
''',
      'non-string-root-key.yaml': '''
schema_version: 1
plan: p
true: ignored
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks: {"1": {new_files: [new.txt]}}
''',
      'non-string-task-key.yaml': '''
schema_version: 1
plan: p
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks: {1: {new_files: [new.txt]}}
''',
      'empty-tasks.yaml': '''
schema_version: 1
plan: p
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks: {}
''',
      'task-count-gap.yaml': '''
schema_version: 1
plan: p
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks:
  "1": {new_files: [one.txt]}
  "3": {new_files: [three.txt]}
''',
    };
    for (final entry in cases.entries) {
      final ownership = File('${root.path}/${entry.key}')
        ..writeAsStringSync(entry.value);
      final result = await _cli(root, tool, packages, <String>[
        'validate-ownership',
        '--root',
        root.path,
        '--ownership',
        ownership.path,
      ]);
      expect(result.exitCode, isNonZero,
          reason: '${entry.key}: ${result.stderr}');
      expect(result.stderr, contains('"ok":false'));
    }
    for (final expected in <String, String>{
      'duplicate.yaml': 'duplicate_task_id',
      'duplicate-path.yaml': 'duplicate_path',
      'duplicate-selector.yaml': 'duplicate_selector',
      'tag.yaml': 'unsupported_yaml_tag',
      'non-string-root-key.yaml': 'malformed_input',
      'non-string-task-key.yaml': 'malformed_input',
      'empty-tasks.yaml': 'empty_tasks',
      'task-count-gap.yaml': 'task_count_mismatch',
    }.entries) {
      _expectFailure(
        await _cli(root, tool, packages, <String>[
          'validate-ownership',
          '--root',
          root.path,
          '--ownership',
          '${root.path}/${expected.key}',
        ]),
        expected.value,
      );
    }

    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'validate-ownership',
        '--root',
        root.path,
        '--ownership',
        '${root.path}/unknown.yaml',
        '--forged-success',
        'true',
      ]),
      'unknown_argument',
    );

    final valid = File('${root.path}/valid.yaml')..writeAsStringSync('''
schema_version: 1
plan: p
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks: {"1": {existing: [{path: sample.txt, anchors: {start: BOF, end: EOF}}]}}
''');
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'capture',
        '--root',
        root.path,
        '--output',
        '${sandbox.path}/no-git-capture',
        '--ownership',
        valid.path,
      ]),
      'git_failed',
    );

    await _git(root, <String>['init', '-q']);
    final heldLock = File('${root.path}/.git/source-snapshot.lock')
      ..writeAsStringSync('$pid-test\n', flush: true);
    _expectFailure(
      await _cli(
        root,
        tool,
        packages,
        <String>[
          'capture',
          '--root',
          root.path,
          '--output',
          '${sandbox.path}/locked-capture',
          '--ownership',
          valid.path,
        ],
        environment: const <String, String>{
          'SOURCE_SNAPSHOT_LOCK_TIMEOUT_MS': '50',
        },
      ),
      'lock_busy',
    );
    heldLock.deleteSync();
    final forgedPatch = File('${sandbox.path}/forged.patch')
      ..writeAsStringSync('{"ok":true,"message":"success"}');
    final before = File('${root.path}/sample.txt').readAsBytesSync();
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        root.path,
        '--patch',
        forgedPatch.path,
      ]),
      'usage_error',
    );
    _expectFailure(
      await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        root.path,
        '--baseline',
        root.path,
        '--patch',
        forgedPatch.path,
      ]),
      'unsupported_schema',
    );
    expect(File('${root.path}/sample.txt').readAsBytesSync(), before);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test(
    'CLI preserves exact mutable orchestration drift without weakening frozen preimages',
    () async {
      final sandbox =
          Directory.systemTemp.createTempSync('source-snapshot-runtime-');
      addTearDown(() {
        if (sandbox.existsSync()) sandbox.deleteSync(recursive: true);
      });
      final root = Directory('${sandbox.path}/fixture')..createSync();
      _writeMutableRuntimeFixture(root);
      final ownership = File('${root.path}/ownership.yaml')
        ..writeAsStringSync(_mutableRuntimeOwnershipYaml);
      await _git(root, <String>['init', '-q']);
      await _git(
          root, <String>['config', 'user.email', 'fixture@example.invalid']);
      await _git(root, <String>['config', 'user.name', 'Fixture']);
      await _git(root, <String>['add', '.']);
      await _git(root, <String>['commit', '-qm', 'baseline']);

      final baseline = Directory('${sandbox.path}/baseline');
      _expectSuccess(await _cli(root, tool, packages, <String>[
        'capture',
        '--root',
        root.path,
        '--output',
        baseline.path,
        '--ownership',
        ownership.path,
      ]));
      final exported = Directory('${sandbox.path}/exported');
      _expectSuccess(await _cli(root, tool, packages, <String>[
        'export',
        '--baseline',
        baseline.path,
        '--output',
        exported.path,
      ]));
      final candidate = Directory('${sandbox.path}/candidate');
      _copyTree(exported, candidate);
      File('${candidate.path}/lib/sample.dart').writeAsStringSync('''
void mutableTarget() {
  print('patched');
}
''');
      final patch = File('${sandbox.path}/product.patch.json');
      _expectSuccess(await _verify(
        root,
        tool,
        packages,
        baseline,
        candidate,
        ownership,
        '1',
        patch,
      ));

      Future<Directory> destination(String name) async {
        final value = Directory('${sandbox.path}/$name');
        _copyTree(exported, value);
        await _git(value, <String>['init', '-q']);
        return value;
      }

      final allowed = await destination('allowed-runtime-drift');
      File('${allowed.path}/.omo/boulder.json')
          .writeAsStringSync('{"state":"advanced"}\n');
      File('${allowed.path}/.omo/start-work/ledger.jsonl')
          .writeAsStringSync('{"event":"advanced"}\n');
      File('${allowed.path}/.omo/start-work/checkpoints/task-1.json')
          .writeAsStringSync('{"checkpoint":"advanced"}\n');
      final plan = File('${allowed.path}/.omo/plans/runtime-plan.md');
      plan.writeAsStringSync(
          plan.readAsStringSync().replaceFirst('[ ]', '[x]'));
      final apply = await _cli(root, tool, packages, <String>[
        'apply-patch',
        '--root',
        allowed.path,
        '--baseline',
        baseline.path,
        '--patch',
        patch.path,
      ]);
      _expectSuccess(apply);
      expect(
        File('${allowed.path}/lib/sample.dart').readAsStringSync(),
        contains("print('patched')"),
      );
      final applyJson =
          jsonDecode(apply.stdout as String) as Map<String, dynamic>;
      final receipt = jsonDecode(
        File(applyJson['receipt'] as String).readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(receipt['preserved_orchestration_paths'], <String>[
        '.omo/boulder.json',
        '.omo/plans/runtime-plan.md',
        '.omo/start-work/checkpoints/task-1.json',
        '.omo/start-work/ledger.jsonl',
      ]);

      final productDrift = await destination('product-drift');
      final productBefore =
          File('${productDrift.path}/lib/sample.dart').readAsBytesSync();
      File('${productDrift.path}/lib/untouched.dart')
          .writeAsStringSync('const untouched = false;\n');
      _expectFailure(
        await _cli(root, tool, packages, <String>[
          'apply-patch',
          '--root',
          productDrift.path,
          '--baseline',
          baseline.path,
          '--patch',
          patch.path,
        ]),
        'stale_preimage',
      );
      expect(File('${productDrift.path}/lib/sample.dart').readAsBytesSync(),
          productBefore);

      final ownershipDrift = await destination('ownership-drift');
      File('${ownershipDrift.path}/.omo/plans/runtime-owned-ranges.yaml')
          .writeAsStringSync('tampered: true\n');
      _expectFailure(
        await _cli(root, tool, packages, <String>[
          'apply-patch',
          '--root',
          ownershipDrift.path,
          '--baseline',
          baseline.path,
          '--patch',
          patch.path,
        ]),
        'stale_preimage',
      );

      final proseDrift = await destination('plan-prose-drift');
      final prose = File('${proseDrift.path}/.omo/plans/runtime-plan.md');
      prose.writeAsStringSync(
          prose.readAsStringSync().replaceFirst('task', 'tusk'));
      _expectFailure(
        await _cli(root, tool, packages, <String>[
          'apply-patch',
          '--root',
          proseDrift.path,
          '--baseline',
          baseline.path,
          '--patch',
          patch.path,
        ]),
        'stale_preimage',
      );

      final runtimeCandidate = Directory('${sandbox.path}/runtime-candidate');
      _copyTree(exported, runtimeCandidate);
      File('${runtimeCandidate.path}/.omo/boulder.json')
          .writeAsStringSync('{"state":"candidate"}\n');
      _expectFailure(
        await _verify(
          root,
          tool,
          packages,
          baseline,
          runtimeCandidate,
          ownership,
          '1',
          File('${sandbox.path}/runtime.patch.json'),
        ),
        'mutable_orchestration_path',
      );

      final ownedRangesCandidate =
          Directory('${sandbox.path}/owned-ranges-candidate');
      _copyTree(exported, ownedRangesCandidate);
      File('${ownedRangesCandidate.path}/.omo/plans/runtime-owned-ranges.yaml')
          .writeAsStringSync('tampered: true\n');
      _expectFailure(
        await _verify(
          root,
          tool,
          packages,
          baseline,
          ownedRangesCandidate,
          ownership,
          '1',
          File('${sandbox.path}/owned-ranges.patch.json'),
        ),
        'immutable_manifest',
      );

      for (final selector in <String>[
        '.omo/boulder.json',
        '.omo/plans/runtime-owned-ranges.yaml',
      ]) {
        final forged =
            jsonDecode(patch.readAsStringSync()) as Map<String, dynamic>;
        final changes =
            (forged['changes'] as List<dynamic>).cast<Map<String, dynamic>>();
        changes.single['path'] = selector;
        final forgedPatch =
            File('${sandbox.path}/${pseudonym(selector)}.patch.json')
              ..writeAsStringSync(jsonEncode(forged));
        _expectFailure(
          await _cli(root, tool, packages, <String>[
            'apply-patch',
            '--root',
            (await destination('forged-${pseudonym(selector)}')).path,
            '--baseline',
            baseline.path,
            '--patch',
            forgedPatch.path,
          ]),
          selector.endsWith('owned-ranges.yaml')
              ? 'immutable_manifest'
              : 'mutable_orchestration_path',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

void _forgeProtectedResult(File source, File output) {
  final patch = jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
  final changes =
      (patch['changes'] as List<dynamic>).cast<Map<String, dynamic>>();
  final change = changes.singleWhere(
    (entry) => entry['path'] == 'lib/sample.dart',
  );
  final bytes = base64Decode(change['content_base64'] as String);
  final forgedBytes = utf8.encode(
    utf8.decode(bytes).replaceFirst("print('dirty user')", "print('forged')"),
  );
  change['result_sha256'] = sha256.convert(forgedBytes).toString();
  change['content_base64'] = base64Encode(forgedBytes);
  final entries = (patch['preimages'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map((entry) => Map<String, dynamic>.from(entry))
      .toList();
  final sample = entries.singleWhere(
    (entry) => entry['path'] == 'lib/sample.dart',
  );
  sample['sha256'] = change['result_sha256'];
  sample['size'] = forgedBytes.length;
  for (final other in changes.where((entry) => entry != change)) {
    final path = other['path'] as String;
    final result = other['result_sha256'];
    if (result == null) {
      entries.removeWhere((entry) => entry['path'] == path);
      continue;
    }
    final existing =
        entries.where((entry) => entry['path'] == path).firstOrNull;
    final resultBytes = base64Decode(other['content_base64'] as String);
    final updated = <String, dynamic>{
      'path': path,
      'sha256': result,
      'size': resultBytes.length,
      'mode': other['mode'],
      'tracked': existing?['tracked'] ?? false,
      'entity_type': other['entity_type'],
    };
    if (existing == null) {
      entries.add(updated);
    } else {
      existing
        ..clear()
        ..addAll(updated);
    }
  }
  patch['result_manifest_sha256'] = _sourceChecksum(entries);
  output.writeAsStringSync(jsonEncode(patch));
}

void _forgeMetadata(File source, File output) {
  final patch = jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
  patch['baseline_capture_digest'] = '0' * 64;
  patch['protected_hunks'] = <String, dynamic>{};
  patch['protected_hunks_sha256'] = sha256.convert(utf8.encode('''{
  "schema_version": 1,
  "paths": {}
}
''')).toString();
  output.writeAsStringSync(jsonEncode(patch));
}

String _sourceChecksum(List<Map<String, dynamic>> entries) {
  entries.sort(
    (left, right) =>
        (left['path'] as String).compareTo(right['path'] as String),
  );
  final builder = BytesBuilder(copy: false);
  for (final entry in entries) {
    builder
      ..add(utf8.encode(entry['path'] as String))
      ..addByte(0)
      ..add(utf8.encode(entry['sha256'] as String))
      ..addByte(0)
      ..add(utf8.encode((entry['size'] as int).toString()))
      ..addByte(0)
      ..add(utf8.encode((entry['mode'] as int).toString()))
      ..addByte(0)
      ..add(utf8.encode(entry['entity_type'] as String))
      ..addByte(10);
  }
  return sha256.convert(builder.takeBytes()).toString();
}

Future<ProcessResult> _verify(
  Directory workingRoot,
  String tool,
  String packages,
  Directory baseline,
  Directory candidate,
  File ownership,
  String task,
  File output,
) {
  return _cli(workingRoot, tool, packages, <String>[
    'verify-patch',
    '--baseline',
    baseline.path,
    '--candidate',
    candidate.path,
    '--ownership',
    ownership.path,
    '--task',
    task,
    '--output',
    output.path,
  ]);
}

Future<ProcessResult> _cli(
  Directory _,
  String tool,
  String packages,
  List<String> arguments, {
  Map<String, String> environment = const <String, String>{},
}) {
  return Process.run(
    'dart',
    <String>['--packages=$packages', 'run', tool, ...arguments],
    workingDirectory: File(tool).parent.parent.parent.path,
    environment: <String, String>{...Platform.environment, ...environment},
  );
}

Future<void> _git(Directory root, List<String> arguments) async {
  final result = await Process.run(
    'git',
    <String>['-C', root.path, ...arguments],
  );
  expect(
    result.exitCode,
    0,
    reason: 'git ${arguments.join(' ')}\n${result.stdout}\n${result.stderr}',
  );
}

void _expectSuccess(ProcessResult result) {
  expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  expect(result.stdout, contains('"ok":true'));
}

void _expectFailure(ProcessResult result, String code) {
  expect(result.exitCode, isNonZero,
      reason: '${result.stdout}\n${result.stderr}');
  expect(result.stderr, contains('"error":"$code"'));
}

void _writeFixture(Directory root) {
  File('${root.path}/.gitignore')
      .writeAsStringSync('build/\nconfig/ignored-owned.txt\n');
  File('${root.path}/fixture-plan.md').writeAsStringSync('# Fixture plan\n');
  File('${root.path}/lib/sample.dart')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
class Sample {
  void allowed() {
    print('base');
  }

  void protectedUser() {
    print('head user');
  }
}

''');
  final script = File('${root.path}/scripts/run.sh')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('#!/bin/sh\necho base\n');
  Process.runSync('chmod', <String>['755', script.path]);
  File('${root.path}/lib/emptied-after-head.txt')
      .writeAsStringSync('tracked bytes removed after HEAD\n');
  File('${root.path}/docs/old-name.txt')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('old name\n');
  File('${root.path}/config/ignored-owned.txt')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('ignored but owned\n');
  File('${root.path}/shorebird.yaml')
      .writeAsStringSync('# app_id: YOUR_SHOREBIRD_APP_ID\n');
}

void _writeMutableRuntimeFixture(Directory root) {
  File('${root.path}/fixture-plan.md')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('# Fixture plan\n');
  File('${root.path}/lib/sample.dart')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
void mutableTarget() {
  print('baseline');
}
''');
  File('${root.path}/lib/untouched.dart').writeAsStringSync(
    'const untouched = true;\n',
  );
  File('${root.path}/.omo/boulder.json')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('{"state":"baseline"}\n');
  File('${root.path}/.omo/start-work/ledger.jsonl')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('{"event":"baseline"}\n');
  File('${root.path}/.omo/start-work/checkpoints/task-1.json')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('{"checkpoint":"baseline"}\n');
  File('${root.path}/.omo/plans/runtime-plan.md')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('# Runtime plan\n\n- [ ] task\n');
  File('${root.path}/.omo/plans/runtime-owned-ranges.yaml')
      .writeAsStringSync('schema_version: 1\n');
}

String pseudonym(String value) =>
    value.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '-');

Future<void> _createNestedRepository(Directory root) async {
  root.createSync();
  await _git(root, <String>['init', '-q']);
  await _git(root, <String>['config', 'user.email', 'nested@example.invalid']);
  await _git(root, <String>['config', 'user.name', 'Nested']);
  File('${root.path}/nested.txt').writeAsStringSync('nested tracked\n');
  await _git(root, <String>['add', '.']);
  await _git(root, <String>['commit', '-qm', 'nested']);
  File('${root.path}/nested.txt').writeAsStringSync('nested dirty\n');
  File('${root.path}/추가 space.bin').writeAsBytesSync(<int>[7, 0, 255]);
}

void _copyTree(Directory source, Directory destination) {
  destination.createSync(recursive: true);
  for (final entity in source.listSync(recursive: true, followLinks: false)) {
    final relative = entity.path.substring(source.path.length + 1);
    final target = '${destination.path}/$relative';
    if (entity is Directory) {
      Directory(target).createSync(recursive: true);
    } else if (entity is Link) {
      Link(target).createSync(entity.targetSync());
    } else if (entity is File) {
      File(target)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(entity.readAsBytesSync());
      Process.runSync(
        'chmod',
        <String>[(entity.statSync().mode & 0xFFF).toRadixString(8), target],
      );
    }
  }
}

const _ownershipYaml = '''
schema_version: 1
plan: fixture-plan.md
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks:
  "1":
    existing:
      - path: lib/sample.dart
        ast_symbols: [Sample.allowed]
      - path: scripts/run.sh
        anchors: {start: BOF, end: EOF}
      - path: docs/old-name.txt
        anchors: {start: BOF, end: EOF}
      - path: config/ignored-owned.txt
        anchors: {start: BOF, end: EOF}
      - path: shorebird.yaml
        yaml_keys: [app_id]
    new_files:
      - lib/new.bin
      - lib/new.link
      - docs/new-name.txt
  "2":
    existing:
      - path: lib/sample.dart
        ast_symbols: [Sample.allowed]
  "3":
    new_files_under:
      - lib/generated/
  "4":
    prior_task_files:
      - path: lib/new.bin
        from_task: "1"
        anchors: {start: BOF, end: EOF}
''';

const _mutableRuntimeOwnershipYaml = '''
schema_version: 1
plan: fixture-plan.md
policy:
  forbid_globs: true
  forbid_ellipsis: true
  existing_selector_types: [ast_symbols, yaml_keys, json_pointers, plist_keys, anchors]
  new_path_types: [new_files, new_files_under, prior_task_files]
  anchors: {BOF: byte_offset_0, EOF: byte_length_at_capture}
tasks:
  "1":
    existing:
      - path: lib/sample.dart
        anchors: {start: BOF, end: EOF}
''';

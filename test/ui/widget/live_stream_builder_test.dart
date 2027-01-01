import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/ui/widget/live_stream_builder.dart';

import '../../support/localized_widget.dart';

void main() {
  testWidgets('다시 그려도 구독을 유지하고 키가 바뀔 때만 새로 구독한다', (tester) async {
    var created = 0;
    Widget build(String key) => MaterialApp(
          home: LiveStreamBuilder<String>(
            queryKey: key,
            create: () {
              created++;
              return Stream.value(key);
            },
            builder: (_, snapshot) => Text(snapshot.data ?? '로딩'),
          ),
        );

    await tester.pumpKorean(build('a'));
    await tester.pump();
    expect(find.text('a'), findsOneWidget);

    await tester.pumpKorean(build('a'));
    expect(find.text('a'), findsOneWidget);
    expect(created, 1);

    await tester.pumpKorean(build('b'));
    await tester.pump();
    expect(find.text('b'), findsOneWidget);
    expect(created, 2);
  });

  testWidgets('처음부터 실패하면 이유와 다시 시도 버튼을 보여 준다', (tester) async {
    var attempts = 0;
    await tester.pumpKorean(
      MaterialApp(
        home: LiveStreamBuilder<String>(
          queryKey: 'a',
          create: () => attempts++ == 0
              ? Stream.error('네트워크 연결을 확인해 주세요.')
              : Stream.value('성공'),
          builder: (_, snapshot) => Text(snapshot.data ?? '로딩'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('네트워크 연결을 확인해 주세요.'), findsOneWidget);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('성공'), findsOneWidget);
  });
}

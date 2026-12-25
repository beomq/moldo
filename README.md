# 몰두 (Moldo)

몰두는 집중 시간과 휴식 범위를 정하면, 집중이 끝날 때 그 범위 안에서 무작위로 휴식 시간을 주는 iOS·Android 타이머 앱입니다. 얼마나 쉬어야 효율이 좋은지 찾아보려고 만들었습니다.

<p>
  <img src="docs/screens/timer.png" width="32%" alt="타이머 화면">
  <img src="docs/screens/calendar.png" width="32%" alt="마이페이지의 한 달 몰두 달력">
  <img src="docs/screens/garden.png" width="32%" alt="정원 화면">
</p>

화면은 저장소의 최신 코드에 예시 기록을 넣고 iOS 시뮬레이터에서 찍었습니다. 스토어에 있는 버전과 다를 수 있습니다.

- [App Store에서 받기](https://apps.apple.com/kr/app/id6791817201)
- [Google Play에서 받기](https://play.google.com/store/apps/details?id=com.beomseok.moldo)

## 할 수 있는 것

- 집중과 무작위 휴식을 번갈아 하고, 남은 시간은 잠금 화면(iPhone Live Activity)에서도 봅니다.
- 마이페이지에서 한 달 달력, 이번 주·이번 달 합계, 날짜별 기록을 봅니다.
- 집중해서 모은 젬으로 정원의 테마와 캐릭터 장식을 바꿉니다.
- 몰두스퀘어에서 모임을 만들고, 모임원의 몰두 포인트로 보스를 함께 공격합니다.
- iPhone 홈 화면 위젯으로 오늘의 몰두를 확인합니다.

## 무엇으로 만들었나

- **Flutter**: iOS와 Android를 한 코드로 만듭니다.
- **Hive**: 기록을 기기에 저장합니다. 서버에 보내지 못한 진행 값은 대기열에 남겼다가 다시 보냅니다.
- **Supabase**: Google·카카오·Apple 로그인, 프로필, 모임 데이터를 맡습니다. 권한과 서버 함수는 마이그레이션 파일로 관리합니다.
- **Firebase, Sentry**: 사용 통계, 성능, 오류를 수집합니다.
- **GitHub Actions**: 푸시마다 포맷, 분석, 테스트를 돌리고, 버전 태그에서 TestFlight와 Play 내부 테스트에 올립니다.

## 구조

```text
lib/ui/           화면
lib/timer/        타이머, 보상, 연속 기록
lib/garden/       정원과 장식 규칙
lib/data/         기기 저장과 서버 통신
supabase/         DB, 서버 함수, 서버 테스트
ios/TimerWidget/  홈 위젯, Live Activity
```

`lib/timer`와 `lib/garden`은 Flutter를 가져오지 않는 Dart 코드라 화면 없이 테스트합니다.

## 풀었던 문제

### 새 기기의 첫 동기화가 서버 기록을 덮어쓰던 문제

새 기기에서 서버 기록이 늦게 도착한 채 집중을 한 번 끝내면, 거의 빈 값이 서버를 덮어써 젬과 레벨을 되찾을 수 없었습니다. 앱이 첫 동기화를 정해진 시간만 기다리고 열린 뒤 기기의 값을 올린 것이 원인이었습니다. 서버를 한 번 읽기 전에는 진행 값을 올리지 않고, 처음 읽었을 때 그사이 번 것을 서버 기록에 더하도록 바꿨습니다. ([#21](https://github.com/beomq/moldo/pull/21))

### 닉네임만 바꿔도 기록이 초기화되던 문제

닉네임만 저장해도 서버의 젬, 경험치, 레벨, 연속 기록이 처음 값이 됐습니다. PostgreSQL의 `greatest()`가 NULL을 건너뛰어, 보내지 않은 값이 0이 된 것이 원인이었습니다. 값이 비었는지 먼저 확인한 뒤 범위를 제한하도록 서버 함수를 고쳤습니다. ([#20](https://github.com/beomq/moldo/pull/20))

### 지난 기록을 지우면 다른 날짜가 지워지던 문제

기록 두 개를 연달아 밀어 지우면, 두 번째에는 고르지 않은 날짜가 지워졌습니다. 첫 삭제 뒤 목록을 다시 그리지 않아 예전 순번으로 지운 것이 원인이었습니다. 지울 때마다 목록을 다시 그리고, 순번 대신 기록의 키로 지우게 바꿨습니다. ([#23](https://github.com/beomq/moldo/pull/23))

## 실행과 테스트

Flutter 3.50.4를 씁니다. `ENV=mock`으로 실행하면 서버 없이 돌아갑니다.

```bash
flutter pub get
flutter run --dart-define=ENV=mock
flutter test
```

서버 스키마 테스트는 따로 돌립니다.

```bash
cd supabase/tests && npm ci && npm test
```

## 개인정보

[개인정보처리방침](https://beomq.github.io/moldo-privacy/)

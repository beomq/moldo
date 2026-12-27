import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:home_widget/home_widget.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/garden/garden_engine.dart';
import 'package:moldo/timer/personal_goal_store.dart';

const _iosWidgetGroupId = 'group.com.beomseok.moldo.shared';
const _iosWidgetKind = 'MoldoHomeWidget';
const _androidWidgetName = 'MoldoHomeWidgetProvider';
const _happyDuration = Duration(hours: 1);
const _waitingAfter = Duration(hours: 24);
const _sleepyAfter = Duration(days: 3);
const _asleepAfter = Duration(days: 7);

bool isIosHomeWidgetStartSettingsUri(Uri? uri) =>
    uri?.scheme == 'moldo' &&
    uri?.host == 'timer' &&
    uri?.path == '/start-settings';

enum HomeWidgetMood { normal, waiting, sleepy, asleep, happy }

/// Resolves expression state from elapsed time, not calendar-day boundaries.
HomeWidgetMood resolveHomeWidgetMood({
  required DateTime now,
  DateTime? lastForegroundAt,
  DateTime? happyUntil,
}) {
  if (happyUntil != null && now.isBefore(happyUntil)) {
    return HomeWidgetMood.happy;
  }
  if (lastForegroundAt == null || now.isBefore(lastForegroundAt)) {
    return HomeWidgetMood.normal;
  }
  final absence = now.difference(lastForegroundAt);
  if (absence >= _asleepAfter) return HomeWidgetMood.asleep;
  if (absence >= _sleepyAfter) return HomeWidgetMood.sleepy;
  if (absence >= _waitingAfter) return HomeWidgetMood.waiting;
  return HomeWidgetMood.normal;
}

/// Future dates at which a native widget's expression can change.
List<DateTime> homeWidgetMoodTransitions({
  required DateTime now,
  DateTime? lastForegroundAt,
  DateTime? happyUntil,
}) {
  final transitions = <DateTime>{};
  if (happyUntil != null && happyUntil.isAfter(now)) {
    transitions.add(happyUntil);
  }
  if (lastForegroundAt != null) {
    for (final threshold in const [_waitingAfter, _sleepyAfter, _asleepAfter]) {
      final transition = lastForegroundAt.add(threshold);
      if (transition.isAfter(now)) transitions.add(transition);
    }
  }
  final sorted = transitions.toList()..sort();
  return sorted;
}

String homeWidgetExpressionAsset(int level, HomeWidgetMood mood) {
  final normalizedLevel = level.clamp(1, 5);
  if (mood == HomeWidgetMood.normal) {
    return GardenEngine.avatarAsset(normalizedLevel);
  }
  return 'assets/avatar/expressions/${normalizedLevel}_${mood.name}.png';
}

@immutable
class IosHomeWidgetDay {
  const IosHomeWidgetDay({
    required this.date,
    required this.focusedSeconds,
    required this.goalFocusedSeconds,
  });

  final String date;
  final int focusedSeconds;

  /// 목표 진행에 쓰는 시간. 목표가 없는 집중은 빠진다.
  final int goalFocusedSeconds;

  Map<String, Object> toJson() => {
        'date': date,
        'focusedSeconds': focusedSeconds,
        'goalFocusedSeconds': goalFocusedSeconds,
      };
}

@immutable
class IosHomeWidgetSnapshot {
  const IosHomeWidgetSnapshot({
    required this.nickname,
    required this.todayFocusedSeconds,
    required this.goalSeconds,
    required this.recentDays,
  });

  final String nickname;
  final int todayFocusedSeconds;
  final int goalSeconds;
  final List<IosHomeWidgetDay> recentDays;

  factory IosHomeWidgetSnapshot.build({
    required DateTime now,
    required String nickname,
    required int goalSeconds,
    required Iterable<StudyData> studies,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final firstDay = today.subtract(const Duration(days: 6));
    final secondsByDay = <String, int>{};
    final goalSecondsByDay = <String, int>{};
    for (final study in studies) {
      final day = DateTime.tryParse(study.date);
      final focused = _tryParseDuration(study.totalStudyTime);
      if (day == null || focused == null || focused.isNegative) continue;
      final normalizedDay = DateTime(day.year, day.month, day.day);
      if (normalizedDay.isBefore(firstDay) || normalizedDay.isAfter(today)) {
        continue;
      }
      final key = _dayKey(normalizedDay);
      secondsByDay[key] = (secondsByDay[key] ?? 0) + focused.inSeconds;
      if (study.hasGoal) {
        goalSecondsByDay[key] =
            (goalSecondsByDay[key] ?? 0) + focused.inSeconds;
      }
    }
    final days = List<IosHomeWidgetDay>.generate(7, (index) {
      final date = firstDay.add(Duration(days: index));
      final key = _dayKey(date);
      return IosHomeWidgetDay(
        date: key,
        focusedSeconds: secondsByDay[key] ?? 0,
        goalFocusedSeconds: goalSecondsByDay[key] ?? 0,
      );
    }, growable: false);
    final normalizedNickname = nickname.trim();
    return IosHomeWidgetSnapshot(
      nickname: normalizedNickname.isEmpty ? '몰두 사용자' : normalizedNickname,
      todayFocusedSeconds: days.last.focusedSeconds,
      goalSeconds: goalSeconds < 0 ? 0 : goalSeconds,
      recentDays: days,
    );
  }
}

/// Boundary around home_widget so synchronization can be tested without a
/// platform channel. Production code uses [HomeWidget] through the default
/// implementation below.
abstract interface class IosHomeWidgetPlatform {
  bool get isSupported;

  Future<void> setAppGroupId(String groupId);
  Stream<Uri?> get widgetClicked;
  Future<Uri?> initiallyLaunchedFromHomeWidget();
  Future<String?> getString(String key);
  Future<void> save(String key, Object? value);
  Future<String> render(Widget widget, {required String key});
  Future<void> updateWidget({
    required String name,
    required String iOSName,
    required String androidName,
  });
}

final class _HomeWidgetPlatform implements IosHomeWidgetPlatform {
  @override
  bool get isSupported => Platform.isIOS || Platform.isAndroid;

  @override
  Future<void> setAppGroupId(String groupId) async {
    await HomeWidget.setAppGroupId(groupId);
  }

  @override
  Stream<Uri?> get widgetClicked => HomeWidget.widgetClicked;

  @override
  Future<Uri?> initiallyLaunchedFromHomeWidget() =>
      HomeWidget.initiallyLaunchedFromHomeWidget();

  @override
  Future<String?> getString(String key) =>
      HomeWidget.getWidgetData<String>(key);

  @override
  Future<void> save(String key, Object? value) async {
    await HomeWidget.saveWidgetData<Object?>(key, value);
  }

  @override
  Future<String> render(Widget widget, {required String key}) async =>
      await HomeWidget.renderFlutterWidget(
        widget,
        key: key,
        logicalSize: const Size.square(180),
        pixelRatio: 2,
      );

  @override
  Future<void> updateWidget({
    required String name,
    required String iOSName,
    required String androidName,
  }) async {
    await HomeWidget.updateWidget(
      name: name,
      iOSName: iOSName,
      androidName: androidName,
    );
  }
}

/// Publishes a private, user-scoped snapshot to iOS and Android home widgets.
///
/// Publication is best effort. Identity changes invalidate queued work before
/// it can publish another user's private data. Expression PNGs are rendered
/// while Flutter is active; native widgets select the saved mood image later.
abstract final class IosHomeWidgetService {
  static final ValueNotifier<int> startSettingsRequests = ValueNotifier(0);
  static IosHomeWidgetPlatform _platform = _HomeWidgetPlatform();
  static StreamSubscription<Uri?>? _widgetClickSubscription;
  static Future<void> _tail = Future.value();
  static int _userGeneration = 0;
  static String? _activeUid;
  static DateTime Function() _now = DateTime.now;

  static Future<void> initialize() async {
    if (!_platform.isSupported) return;
    try {
      await _platform.setAppGroupId(_iosWidgetGroupId);
      await _widgetClickSubscription?.cancel();
      _widgetClickSubscription = _platform.widgetClicked.listen(_handleLaunch);
      _handleLaunch(await _platform.initiallyLaunchedFromHomeWidget());
    } on Object catch (error) {
      debugPrint('[HomeWidget] 초기화 실패: $error');
    }
  }

  /// Selects the only user whose later refreshes may publish widget data.
  /// Passing null clears all private data and blocks stale user refreshes.
  static Future<void> setActiveUser({
    required String? uid,
    String fallbackNickname = '몰두 사용자',
    bool renderAvatar = true,
  }) {
    if (!_platform.isSupported) return Future.value();
    final generation = ++_userGeneration;
    _activeUid = uid;
    return _enqueue(() async {
      if (!_isCurrent(uid, generation)) return;
      final storedUid = await _attempt<String?>(
        () => _platform.getString('widget_uid'),
        description: '위젯 사용자 조회',
      );
      if (!_isCurrent(uid, generation)) return;
      if (uid == null) {
        await _clearPrivateDataNow();
        return;
      }
      if (storedUid != uid) {
        await _clearPrivateDataNow();
        if (!_isCurrent(uid, generation)) return;
        await _save('widget_uid', uid);
      }
      await _recordForegroundNow(
        uid: uid,
        generation: generation,
        allowHappy: storedUid == uid,
      );
      if (!_isCurrent(uid, generation)) return;
      await _syncNow(
        uid: uid,
        fallbackNickname: fallbackNickname,
        renderAvatar: renderAvatar,
        generation: generation,
      );
    });
  }

  /// Records real app use. Returning after 24 elapsed hours shows happy for one
  /// bounded hour; ordinary foreground use resets absence without rewards.
  static Future<void> recordAppForeground() {
    if (!_platform.isSupported) return Future.value();
    final uid = _activeUid;
    final generation = _userGeneration;
    if (uid == null) return Future.value();
    return _enqueue(() async {
      await _recordForegroundNow(
        uid: uid,
        generation: generation,
        allowHappy: true,
      );
      if (_isCurrent(uid, generation)) await _reload();
    });
  }

  static void requestSyncForUser({
    required String uid,
    required String fallbackNickname,
    bool renderAvatar = false,
  }) {
    unawaited(syncForUser(
      uid: uid,
      fallbackNickname: fallbackNickname,
      renderAvatar: renderAvatar,
    ));
  }

  static Future<void> syncForUser({
    required String uid,
    required String fallbackNickname,
    bool renderAvatar = false,
  }) {
    if (!_platform.isSupported) return Future.value();
    final generation = _userGeneration;
    return _enqueue(() => _syncNow(
          uid: uid,
          fallbackNickname: fallbackNickname,
          renderAvatar: renderAvatar,
          generation: generation,
        ));
  }

  static Future<void> clearPrivateData() {
    if (!_platform.isSupported) return Future.value();
    ++_userGeneration;
    _activeUid = null;
    return _enqueue(_clearPrivateDataNow);
  }

  static Future<void> _recordForegroundNow({
    required String uid,
    required int generation,
    required bool allowHappy,
  }) async {
    if (!_isCurrent(uid, generation)) return;
    final now = _now();
    final previous = _parseInstant(await _attempt<String?>(
      () => _platform.getString('last_foreground_at'),
      description: '마지막 사용 시각 조회',
    ));
    if (!_isCurrent(uid, generation)) return;
    final existingHappyUntil = _parseInstant(await _attempt<String?>(
      () => _platform.getString('happy_until'),
      description: '기쁜 표정 종료 시각 조회',
    ));
    if (!_isCurrent(uid, generation)) return;
    final returnedAfterAbsence = allowHappy &&
        previous != null &&
        !now.isBefore(previous) &&
        now.difference(previous) >= _waitingAfter;
    final happyUntil = returnedAfterAbsence
        ? now.add(_happyDuration)
        : existingHappyUntil != null && now.isBefore(existingHappyUntil)
            ? existingHappyUntil
            : null;
    await _save('last_foreground_at', now.toUtc().toIso8601String());
    await _save('happy_until', happyUntil?.toUtc().toIso8601String() ?? '');
  }

  static Future<void> _syncNow({
    required String uid,
    required String fallbackNickname,
    required bool renderAvatar,
    required int generation,
  }) async {
    if (!_isCurrent(uid, generation)) return;
    try {
      final settings = await Hive.openBox<dynamic>('settings_$uid');
      final studies = await Hive.openBox<StudyData>(uid);
      final goalSeconds = await personalGoalStore.read(settings);
      if (!_isCurrent(uid, generation)) return;

      final storedNickname = settings.get('nickname');
      final snapshot = IosHomeWidgetSnapshot.build(
        now: _now(),
        nickname: storedNickname is String ? storedNickname : fallbackNickname,
        goalSeconds: goalSeconds,
        studies: studies.values,
      );
      final normalAvatarPath = await _attempt<String?>(
            () => _platform.getString('avatar_path_normal'),
            description: '원석 경로 조회',
          ) ??
          '';
      if (!_isCurrent(uid, generation)) return;
      await _publish(snapshot, avatarPath: normalAvatarPath);

      if (renderAvatar && _isCurrent(uid, generation)) {
        final level =
            _safeInt(settings.get('garden_level'), fallback: 1).clamp(1, 5);
        final equipped = AvatarShopRepository().readEquipped(settings);
        await _save('avatar_level', level);
        for (final mood in HomeWidgetMood.values) {
          if (!_isCurrent(uid, generation)) return;
          final images = await _attempt<List<ui.Image>>(
            () => _loadAvatarImages(
              level: level,
              mood: mood,
              equipped: equipped,
            ),
            description: '${mood.name} 원석 이미지 디코딩',
          );
          if (images == null) {
            await _save('avatar_path_${mood.name}', '');
            continue;
          }
          final path = await _attempt<String>(
            () => _platform.render(
              SizedBox.square(
                dimension: 180,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    for (final image in images)
                      RawImage(
                        image: image,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                      ),
                  ],
                ),
              ),
              key: 'moldo_widget_avatar_${mood.name}',
            ),
            description: '${mood.name} 원석 이미지 렌더링',
          );
          for (final image in images) {
            image.dispose();
          }
          if (path != null && _isCurrent(uid, generation)) {
            await _save('avatar_path_${mood.name}', path);
            if (mood == HomeWidgetMood.normal) {
              await _save('avatar_path', path);
            }
          }
        }
      }
      if (_isCurrent(uid, generation)) await _reload();
    } on Object catch (error) {
      debugPrint('[HomeWidget] 사용자 동기화 실패: $error');
    }
  }

  static Future<void> _clearPrivateDataNow() async {
    await _save('has_data', false);
    await _save('widget_uid', '');
    await _save('nickname', '');
    await _save('today_focused_seconds', 0);
    await _save('goal_seconds', 0);
    await _save('recent_days', '[]');
    await _save('avatar_level', 1);
    await _save('last_foreground_at', '');
    await _save('happy_until', '');
    await _save('avatar_path', '');
    for (final mood in HomeWidgetMood.values) {
      await _save('avatar_path_${mood.name}', '');
    }
    await _reload();
  }

  static Future<void> _publish(
    IosHomeWidgetSnapshot snapshot, {
    required String avatarPath,
  }) async {
    await _save('nickname', snapshot.nickname);
    await _save('today_focused_seconds', snapshot.todayFocusedSeconds);
    await _save('goal_seconds', snapshot.goalSeconds);
    await _save(
      'recent_days',
      jsonEncode(snapshot.recentDays.map((day) => day.toJson()).toList()),
    );
    await _save('avatar_path_normal', avatarPath);
    await _save('avatar_path', avatarPath);
    await _save('has_data', true);
  }

  static Future<void> _save(String key, Object? value) async {
    await _attempt<void>(
      () => _platform.save(key, value),
      description: '$key 저장',
    );
  }

  static Future<void> _reload() async {
    await _attempt<void>(
      () => _platform.updateWidget(
        name: _iosWidgetKind,
        iOSName: _iosWidgetKind,
        androidName: _androidWidgetName,
      ),
      description: '타임라인 갱신',
    );
  }

  static Future<T?> _attempt<T>(
    Future<T> Function() operation, {
    required String description,
  }) async {
    try {
      return await operation();
    } on Object catch (error) {
      debugPrint('[HomeWidget] $description 실패: $error');
      return null;
    }
  }

  static bool _isCurrent(String? uid, int generation) =>
      generation == _userGeneration && uid == _activeUid;

  static Future<void> _enqueue(Future<void> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  static void _handleLaunch(Uri? uri) {
    if (isIosHomeWidgetStartSettingsUri(uri)) {
      startSettingsRequests.value++;
    }
  }

  @visibleForTesting
  static Future<void> debugDrain() => _tail;

  @visibleForTesting
  static Future<void> debugUsePlatform(
    IosHomeWidgetPlatform platform, {
    DateTime Function()? now,
  }) async {
    await _widgetClickSubscription?.cancel();
    _widgetClickSubscription = null;
    _platform = platform;
    _tail = Future.value();
    _userGeneration = 0;
    _activeUid = null;
    _now = now ?? DateTime.now;
  }

  @visibleForTesting
  static Future<void> debugResetPlatform() async {
    await debugUsePlatform(_HomeWidgetPlatform());
  }
}

Future<List<ui.Image>> _loadAvatarImages({
  required int level,
  required HomeWidgetMood mood,
  required Map<AvatarDecorationSlot, String> equipped,
}) async {
  String? decoration(AvatarDecorationSlot slot) {
    final id = equipped[slot];
    return id == null ? null : AvatarCatalog.find(id)?.assetPath;
  }

  final assets = <String?>[
    decoration(AvatarDecorationSlot.back),
    homeWidgetExpressionAsset(level, mood),
    decoration(AvatarDecorationSlot.neck),
    decoration(AvatarDecorationSlot.head),
    decoration(AvatarDecorationSlot.face),
  ].whereType<String>();
  return Future.wait(assets.map(_decodeAsset));
}

Future<ui.Image> _decodeAsset(String asset) async {
  final data = await rootBundle.load(asset);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

DateTime? _parseInstant(String? value) {
  if (value == null || value.isEmpty) return null;
  return DateTime.tryParse(value)?.toLocal();
}

int _safeInt(Object? value, {required int fallback}) =>
    value is int && value >= 0 ? value : fallback;

Duration? _tryParseDuration(String value) {
  final parts = value.split(':');
  if (parts.length != 3) return null;
  final secondsParts = parts[2].split('.');
  if (secondsParts.length > 2 ||
      parts[1].length != 2 ||
      secondsParts.first.length != 2) {
    return null;
  }
  final hours = int.tryParse(parts[0]);
  final minutes = int.tryParse(parts[1]);
  final seconds = int.tryParse(secondsParts.first);
  final rawFraction = secondsParts.length == 2 ? secondsParts.last : '';
  if (hours == null ||
      minutes == null ||
      seconds == null ||
      hours < 0 ||
      minutes > 59 ||
      seconds > 59 ||
      rawFraction.length > 6 ||
      (rawFraction.isNotEmpty && int.tryParse(rawFraction) == null)) {
    return null;
  }
  final fraction = rawFraction.padRight(6, '0');
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    microseconds: fraction.isEmpty ? 0 : int.parse(fraction),
  );
}

String _dayKey(DateTime day) => '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

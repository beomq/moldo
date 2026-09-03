import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/garden/garden_engine.dart';

void main() {
  group('GardenEngine', () {
    test('neededExp returns correct values for levels 1-5+', () {
      expect(GardenEngine.neededExp(1), 360);
      expect(GardenEngine.neededExp(2), 840);
      expect(GardenEngine.neededExp(3), 1800);
      expect(GardenEngine.neededExp(4), 3000);
      expect(GardenEngine.neededExp(5), 9999);
      expect(GardenEngine.neededExp(10), 9999);
    });

    test('expProgress returns correct progress ratio', () {
      expect(GardenEngine.expProgress(1, 0), 0.0);
      expect(GardenEngine.expProgress(1, 180), 0.5);
      expect(GardenEngine.expProgress(1, 360), 1.0);
      expect(GardenEngine.expProgress(2, 420), 0.5);
      expect(GardenEngine.expProgress(5, 9999), 1.0);
    });

    test('applyExp handles single and multi-level ups', () {
      final r1 = GardenEngine.applyExp(1, 350, 20);
      expect(r1['level'], 2);
      expect(r1['exp'], 10);

      final r2 = GardenEngine.applyExp(1, 0, 3000);
      expect(r2['level'], 4);
      expect(r2['exp'], 0);

      final r3 = GardenEngine.applyExp(4, 0, 3000);
      expect(r3['level'], 5);
      expect(r3['exp'], 0);
    });

    test('avatarAsset maps every level to its ore image', () {
      expect(
        GardenEngine.avatarAsset(1),
        'assets/avatar/base/base_lv1.png',
      );
      expect(
        GardenEngine.avatarAsset(2),
        'assets/avatar/base/base_lv2.png',
      );
      expect(
        GardenEngine.avatarAsset(3),
        'assets/avatar/base/base_lv3.png',
      );
      expect(
        GardenEngine.avatarAsset(4),
        'assets/avatar/base/base_lv4.png',
      );
      expect(
        GardenEngine.avatarAsset(5),
        'assets/avatar/base/base_lv5.png',
      );
      expect(
        GardenEngine.avatarAsset(10),
        'assets/avatar/base/base_lv5.png',
      );
    });

    testWidgets('avatar assets are included in the app bundle', (tester) async {
      for (var level = 1; level <= 5; level++) {
        final asset = GardenEngine.avatarAsset(level);
        final data = await rootBundle.load(asset);
        expect(data.lengthInBytes, greaterThan(0), reason: asset);
      }
    });

    test('levelNameKey returns correct values', () {
      expect(GardenEngine.levelNameKey(1), 'roadmap.level_1_name');
      expect(GardenEngine.levelNameKey(5), 'roadmap.level_5_name');
      expect(GardenEngine.nextLevelNameKey(1), 'roadmap.level_2_name');
      expect(GardenEngine.nextLevelNameKey(5), '');
    });

    test('streakBonusDays returns correct bonus', () {
      expect(GardenEngine.streakBonusDays(0), 0);
      expect(GardenEngine.streakBonusDays(2), 0);
      expect(GardenEngine.streakBonusDays(3), 1);
      expect(GardenEngine.streakBonusDays(5), 2);
      expect(GardenEngine.streakBonusDays(7), 3);
      expect(GardenEngine.streakBonusDays(10), 3);
    });

    test('recommendedFocusMinutes clamps and rounds correctly', () {
      expect(GardenEngine.recommendedFocusMinutes(1, 120), 25);
      expect(GardenEngine.recommendedFocusMinutes(2, 120), 50);
      expect(GardenEngine.recommendedFocusMinutes(3, 120), 75);
      expect(GardenEngine.recommendedFocusMinutes(4, 120), 95);
      expect(GardenEngine.recommendedFocusMinutes(5, 120), 120);
      expect(GardenEngine.recommendedFocusMinutes(1, 20), 20);
      expect(GardenEngine.recommendedFocusMinutes(1, 10), 10);
    });

    test('getProgressRoadmap returns expected structure', () {
      final roadmap = GardenEngine.getProgressRoadmap(
        currentLevel: 2,
        currentExp: 50,
        targetGoalMinutes: 120,
        currentStreak: 5,
      );
      expect(roadmap['level'], 2);
      expect(roadmap['levelName'], 'roadmap.level_2_name');
      expect(roadmap['currentExp'], 50);
      expect(roadmap['neededExp'], 840);
      expect(roadmap['bonusDays'], 2);
      expect((roadmap['recommendedDuration'] as Duration).inMinutes, 50);
    });

    test('quest helpers work correctly', () {
      expect(GardenEngine.isQuestComplete(0, 30), false);
      expect(GardenEngine.isQuestComplete(30, 30), true);
      expect(GardenEngine.isQuestComplete(31, 30), true);

      expect(GardenEngine.questProgressRatio(0, 30), 0.0);
      expect(GardenEngine.questProgressRatio(15, 30), 0.5);
      expect(GardenEngine.questProgressRatio(30, 30), 1.0);
    });

    test('roadmapProgress computes percent and remainingExp', () {
      final p1 = GardenEngine.roadmapProgress(1, 180, 360);
      expect(p1['progressPercent'], 0.5);
      expect(p1['remainingExp'], 180);
      expect(p1['nextLevelKey'], 'roadmap.level_2_name');

      final p2 = GardenEngine.roadmapProgress(5, 0, 9999);
      expect(p2['progressPercent'], 1.0);
      expect(p2['remainingExp'], 0);
      expect(p2['nextLevelKey'], '');
    });

    test('theme helpers return correct values', () {
      expect(GardenEngine.themePrice('default'), 0);
      expect(GardenEngine.themePrice('cyber'), 300);
      expect(GardenEngine.themePrice('unknown'), 0);

      expect(GardenEngine.canAffordTheme(299, 'cyber'), false);
      expect(GardenEngine.canAffordTheme(300, 'cyber'), true);

      expect(GardenEngine.isThemeEquipped('default', 'default'), true);
      expect(GardenEngine.isThemeEquipped('cyber', 'default'), false);

      expect(GardenEngine.isThemeOwned(['default', 'cyber'], 'cyber'), true);
      expect(GardenEngine.isThemeOwned(['default'], 'cyber'), false);
    });
  });
}

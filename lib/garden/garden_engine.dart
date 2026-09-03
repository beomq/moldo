/// 순수 Dart 정원(성장) 엔진.
/// Flutter/Hive/Firebase 의존성 없이 Garden 탭의 모든 순수 계산 로직을 담당합니다.
class GardenEngine {
  GardenEngine._();

  static int neededExp(int level) {
    switch (level) {
      case 1:
        return 360;
      case 2:
        return 840;
      case 3:
        return 1800;
      case 4:
        return 3000;
      default:
        return 9999;
    }
  }

  static double expProgress(int level, int exp) {
    if (level >= 5) return 1.0;
    final max = neededExp(level);
    if (max == 9999) return 1.0;
    return (exp / max).clamp(0.0, 1.0);
  }

  static Map<String, int> applyExp(
      int currentLevel, int currentExp, int earnedExp) {
    var level = currentLevel;
    var exp = currentExp + earnedExp;
    if (level < 5) {
      while (level < 5 && exp >= neededExp(level)) {
        exp -= neededExp(level);
        level += 1;
      }
      if (level >= 5) exp = 0;
    }
    return {'level': level, 'exp': exp};
  }

  static String treeEmoji(int level) {
    if (level >= 5) return '💎';
    if (level == 4) return '🌸';
    if (level == 3) return '🌿';
    if (level == 2) return '🌱';
    return '🪨';
  }

  static String levelNameKey(int level) {
    if (level >= 5) return 'roadmap.level_5_name';
    if (level == 4) return 'roadmap.level_4_name';
    if (level == 3) return 'roadmap.level_3_name';
    if (level == 2) return 'roadmap.level_2_name';
    return 'roadmap.level_1_name';
  }

  static String nextLevelNameKey(int currentLevel) {
    final next = currentLevel + 1;
    if (next > 5) return '';
    return levelNameKey(next);
  }

  static int streakBonusDays(int streak) {
    if (streak >= 7) return 3;
    if (streak >= 5) return 2;
    if (streak >= 3) return 1;
    return 0;
  }

  static int recommendedFocusMinutes(int level, int targetGoalMinutes) {
    int recommended = 25;
    final tg = targetGoalMinutes;
    if (tg < 25) {
      recommended = tg;
    } else {
      if (level == 5) {
        recommended = tg;
      } else if (level == 4) {
        recommended = (25 + (tg - 25) * 0.75).round();
      } else if (level == 3) {
        recommended = (25 + (tg - 25) * 0.50).round();
      } else if (level == 2) {
        recommended = (25 + (tg - 25) * 0.25).round();
      } else {
        recommended = 25;
      }
    }
    recommended = (recommended / 5).round() * 5;
    if (recommended > tg) {
      recommended = tg;
    }
    if (recommended < 10) {
      recommended = 10;
    }
    return recommended;
  }

  static Map<String, dynamic> getProgressRoadmap({
    required int currentLevel,
    required int currentExp,
    required int targetGoalMinutes,
    required int currentStreak,
  }) {
    final bonusDays = streakBonusDays(currentStreak);
    final levelName = levelNameKey(currentLevel);
    final recommendedMinutes =
        recommendedFocusMinutes(currentLevel, targetGoalMinutes);
    return {
      'level': currentLevel,
      'levelName': levelName,
      'recommendedDuration': Duration(minutes: recommendedMinutes),
      'currentExp': currentExp,
      'neededExp': neededExp(currentLevel),
      'bonusDays': bonusDays,
    };
  }

  static bool isQuestComplete(int progress, int target) => progress >= target;

  static double questProgressRatio(int progress, int target) {
    if (target <= 0) return 0.0;
    return (progress / target).clamp(0.0, 1.0);
  }

  static const Map<String, int> themePrices = {
    'default': 0,
    'cyber': 300,
    'forest': 500,
    'cosmic': 800,
  };

  static int themePrice(String themeKey) => themePrices[themeKey] ?? 0;

  static bool canAffordTheme(int gems, String themeKey) =>
      gems >= themePrice(themeKey);

  static bool isThemeEquipped(String currentTheme, String themeKey) =>
      currentTheme == themeKey;

  static bool isThemeOwned(List<String> unlockedThemes, String themeKey) =>
      unlockedThemes.contains(themeKey);

  static Map<String, dynamic> roadmapProgress(
      int level, int currentExp, int neededExp) {
    if (neededExp == 9999) {
      return {
        'progressPercent': 1.0,
        'remainingExp': 0,
        'nextLevelKey': '',
      };
    }
    final pp = (currentExp / neededExp).clamp(0.0, 1.0);
    final remainingExp = neededExp - currentExp;
    return {
      'progressPercent': pp,
      'remainingExp': remainingExp,
      'nextLevelKey': nextLevelNameKey(level),
    };
  }
}

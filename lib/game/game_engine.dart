import 'dart:math';

// ============================================================================
// 1. Distraction Slasher Engine
// ============================================================================

class DistractionSlasherEngine {
  final Random _random;
  int score = 0;
  int lives = 3;
  bool isGameOver = false;

  static const List<Map<String, dynamic>> distractionPool = [
    {'text': '유튜브 📱', 'isDistraction': true},
    {'text': '침대 🛌', 'isDistraction': true},
    {'text': '넷플릭스 🎬', 'isDistraction': true},
    {'text': '인스타 📸', 'isDistraction': true},
    {'text': '꿀잠 💤', 'isDistraction': true},
    {'text': '웹툰 💻', 'isDistraction': true},
    {'text': '게임 🎮', 'isDistraction': true},
  ];

  static const List<Map<String, dynamic>> focusPool = [
    {'text': '코딩 💻', 'isDistraction': false},
    {'text': '공부 📝', 'isDistraction': false},
    {'text': '독서 📖', 'isDistraction': false},
    {'text': '러닝 👟', 'isDistraction': false},
    {'text': '울동 🏃', 'isDistraction': false},
    {'text': '영양제 💊', 'isDistraction': false},
    {'text': '기획 📐', 'isDistraction': false},
  ];

  DistractionSlasherEngine({Random? random}) : _random = random ?? Random();

  void reset() {
    score = 0;
    lives = 3;
    isGameOver = false;
  }

  /// Current spawn interval in seconds. Decreases as score rises.
  double get spawnInterval => max(0.8, 1.8 - (score / 150) * 0.2);

  /// Generates the next falling word.
  /// Returns a map with keys: text (String), isDistraction (bool),
  /// speed (double), x (double).
  Map<String, dynamic> spawnWord(double screenWidth) {
    final bool pickDistraction = _random.nextDouble() < 0.6;
    final pool = pickDistraction ? distractionPool : focusPool;
    final item = pool[_random.nextInt(pool.length)];
    final double speed =
        150.0 + _random.nextDouble() * 100.0 + (score / 10) * 7.0;
    final double x = 50.0 + _random.nextDouble() * (screenWidth - 180.0);
    return {
      'text': item['text']!,
      'isDistraction': item['isDistraction']!,
      'speed': speed,
      'x': x,
    };
  }

  /// Called when the user taps (slashes) a falling word.
  void onHit(bool isDistraction) {
    if (isDistraction) {
      score += 10;
    } else {
      _loseLife();
    }
  }

  /// Called when a word falls off the screen without being slashed.
  void onMiss(bool isDistraction) {
    if (isDistraction) {
      _loseLife();
    } else {
      score += 5;
    }
  }

  void _loseLife() {
    lives--;
    if (lives <= 0) {
      isGameOver = true;
    }
  }

  String getLifeText() {
    if (lives >= 3) return '❤️ ❤️ ❤️';
    if (lives == 2) return '❤️ ❤️ 🖤';
    if (lives == 1) return '❤️ 🖤 🖤';
    return '🖤 🖤 🖤';
  }
}

// ============================================================================
// 2. Stroop Matcher Engine
// ============================================================================

class StroopMatcherEngine {
  final Random _random;
  int score = 0;
  int lives = 3;
  bool isGameOver = false;

  static const List<String> _words = ['빨강', '초록', '파랑', '노랑'];
  List<String> get words => _words;

  int currentWordIndex = 0;
  int currentColorIndex = 0;

  StroopMatcherEngine({Random? random}) : _random = random ?? Random();

  void reset() {
    score = 0;
    lives = 3;
    isGameOver = false;
  }

  /// Prepares the next round by picking a new word and colour.
  void nextRound() {
    currentWordIndex = _random.nextInt(words.length);
    if (_random.nextBool()) {
      currentColorIndex = currentWordIndex;
    } else {
      currentColorIndex = _random.nextInt(words.length);
    }
  }

  /// Whether the current word meaning matches the ink colour.
  bool get isSame => currentWordIndex == currentColorIndex;

  /// Time limit for the round, decreasing as score rises (min 1.0s).
  double get timeLimit => max(1.0, 3.0 - (score / 15) * 0.25);

  /// Returns `true` if the user answered correctly.
  bool checkAnswer(bool chosenSame) {
    if (isGameOver) return false;
    final bool correct = (chosenSame == isSame);
    if (correct) {
      score += 10;
    } else {
      _loseLife();
    }
    return correct;
  }

  /// Called when the round timer expires.
  void onTimeout() {
    if (isGameOver) return;
    _loseLife();
  }

  void _loseLife() {
    lives--;
    if (lives <= 0) {
      isGameOver = true;
    }
  }
}

// ============================================================================
// 3. Breathe Sync Engine
// ============================================================================

class BreatheResult {
  final int points;
  final String feedback;
  final bool isGameComplete;

  const BreatheResult(this.points, this.feedback, this.isGameComplete);
}

class BreatheSyncEngine {
  int tapCount = 0;
  int score = 0;
  bool isGameOver = false;

  static const int maxTaps = 10;
  static const double breathCycle = 4.0;

  void reset() {
    tapCount = 0;
    score = 0;
    isGameOver = false;
  }

  /// Returns the expansion ratio [0.0, 1.0] for the breathing sphere.
  double calculateRadiusRatio(double timer) {
    return (sin(timer * pi * 2 / breathCycle - pi / 2) + 1.0) / 2.0;
  }

  /// Returns `true` during inhale phase, `false` during exhale.
  bool isInhaling(double timer) {
    return sin(timer * pi * 2 / breathCycle) >= 0;
  }

  /// Evaluates a tap at the given [radiusRatio] (0.0 = min, 1.0 = max).
  BreatheResult onTap(double radiusRatio) {
    tapCount++;
    final double diff = (1.0 - radiusRatio).abs();

    late final int points;
    late final String feedback;

    if (diff < 0.08) {
      points = 100;
      feedback = '✨ PERFECT ✨';
    } else if (diff < 0.18) {
      points = 80;
      feedback = '👍 GOOD 👍';
    } else if (diff < 0.35) {
      points = 50;
      feedback = 'COOL 🧘';
    } else {
      points = 20;
      feedback = 'MISS 💨';
    }

    score += points;
    final bool complete = tapCount >= maxTaps;
    if (complete) {
      isGameOver = true;
    }
    return BreatheResult(points, feedback, complete);
  }
}

// ============================================================================
// 4. Card Match Engine
// ============================================================================

class CardMatchCard {
  final String symbol;
  bool isFlipped;
  bool isMatched;

  CardMatchCard({
    required this.symbol,
    this.isFlipped = false,
    this.isMatched = false,
  });
}

class CardMatchResult {
  final int scoreChange;
  final int livesChange;
  final bool isMatched;
  final bool isGameOver;
  final bool isGameCleared;
  final List<int> affectedIndices;
  final bool isBusy;

  const CardMatchResult({
    required this.scoreChange,
    required this.livesChange,
    required this.isMatched,
    required this.isGameOver,
    required this.isGameCleared,
    required this.affectedIndices,
    required this.isBusy,
  });
}

class CardMatchEngine {
  final Random _random;
  static const List<String> _baseSymbols = [
    '💻',
    '📝',
    '📖',
    '🧘',
    '☕',
    '⏰',
    '🏆',
    '💡'
  ];

  late List<CardMatchCard> cards;
  int score = 0;
  int lives = 3;
  int timeRemaining = 60;
  bool isGameOver = false;
  bool isGameCleared = false;
  int? firstSelectedIndex;
  int? secondSelectedIndex;
  bool isBusy = false;

  CardMatchEngine({Random? random}) : _random = random ?? Random();

  void startNewGame() {
    final List<String> deck = [..._baseSymbols, ..._baseSymbols];
    deck.shuffle(_random);
    cards = deck.map((s) => CardMatchCard(symbol: s)).toList();
    score = 0;
    lives = 3;
    timeRemaining = 60;
    firstSelectedIndex = null;
    secondSelectedIndex = null;
    isBusy = false;
    isGameOver = false;
    isGameCleared = false;
  }

  bool canSelect(int index) {
    if (isBusy || isGameOver || isGameCleared) return false;
    if (index < 0 || index >= cards.length) return false;
    if (cards[index].isFlipped || cards[index].isMatched) return false;
    return true;
  }

  /// Selects a card. If two cards have been selected [isBusy] becomes `true`
  /// and the caller should invoke [checkMatch] after the flip animation.
  CardMatchResult selectCard(int index) {
    if (!canSelect(index)) {
      return CardMatchResult(
        scoreChange: 0,
        livesChange: 0,
        isMatched: false,
        isGameOver: isGameOver,
        isGameCleared: isGameCleared,
        affectedIndices: const [],
        isBusy: isBusy,
      );
    }

    cards[index].isFlipped = true;

    if (firstSelectedIndex == null) {
      firstSelectedIndex = index;
      return CardMatchResult(
        scoreChange: 0,
        livesChange: 0,
        isMatched: false,
        isGameOver: false,
        isGameCleared: false,
        affectedIndices: [index],
        isBusy: false,
      );
    } else {
      secondSelectedIndex = index;
      isBusy = true;
      return CardMatchResult(
        scoreChange: 0,
        livesChange: 0,
        isMatched: false,
        isGameOver: false,
        isGameCleared: false,
        affectedIndices: [firstSelectedIndex!, secondSelectedIndex!],
        isBusy: true,
      );
    }
  }

  /// Compares the two selected cards and updates game state.
  /// Should be called after [selectCard] returns [isBusy] == `true`.
  CardMatchResult checkMatch() {
    final first = firstSelectedIndex!;
    final second = secondSelectedIndex!;

    if (cards[first].symbol == cards[second].symbol) {
      cards[first].isMatched = true;
      cards[second].isMatched = true;
      score += 100;
      firstSelectedIndex = null;
      secondSelectedIndex = null;
      isBusy = false;

      final cleared = cards.every((c) => c.isMatched);
      if (cleared) {
        isGameCleared = true;
        score += calculateClearBonus();
      }

      return CardMatchResult(
        scoreChange: 100,
        livesChange: 0,
        isMatched: true,
        isGameOver: false,
        isGameCleared: isGameCleared,
        affectedIndices: [first, second],
        isBusy: false,
      );
    } else {
      cards[first].isFlipped = false;
      cards[second].isFlipped = false;
      lives--;
      firstSelectedIndex = null;
      secondSelectedIndex = null;
      isBusy = false;

      if (lives <= 0) {
        isGameOver = true;
      }

      return CardMatchResult(
        scoreChange: 0,
        livesChange: -1,
        isMatched: false,
        isGameOver: isGameOver,
        isGameCleared: false,
        affectedIndices: [first, second],
        isBusy: false,
      );
    }
  }

  /// Decrements the countdown timer. Should be called every second.
  void tick() {
    if (isGameOver || isGameCleared) return;
    if (timeRemaining <= 0) {
      timeRemaining = 0;
      isGameOver = true;
      return;
    }
    timeRemaining--;
  }

  int calculateClearBonus() {
    return (timeRemaining * 5) + (lives * 150);
  }
}

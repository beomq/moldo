class SessionConfig {
  final String subjectId;
  final int focusSeconds;
  int get focusMinutes => focusSeconds ~/ 60;
  final int breakMin;
  final int breakMax;
  final String preset;
  final bool autoStartBreak;

  SessionConfig({
    required this.subjectId,
    required this.focusSeconds,
    required this.breakMin,
    required this.breakMax,
    required this.preset,
    this.autoStartBreak = true,
  });

  // 복사 생성자
  SessionConfig copyWith({
    String? subjectId,
    int? focusSeconds,
    int? breakMin,
    int? breakMax,
    String? preset,
    bool? autoStartBreak,
  }) {
    return SessionConfig(
      subjectId: subjectId ?? this.subjectId,
      focusSeconds: focusSeconds ?? this.focusSeconds,
      breakMin: breakMin ?? this.breakMin,
      breakMax: breakMax ?? this.breakMax,
      preset: preset ?? this.preset,
      autoStartBreak: autoStartBreak ?? this.autoStartBreak,
    );
  }

  // Map 직렬화
  Map<String, dynamic> toMap() {
    return {
      'subjectId': subjectId,
      'focusSeconds': focusSeconds,
      'breakMin': breakMin,
      'breakMax': breakMax,
      'preset': preset,
      'autoStartBreak': autoStartBreak,
    };
  }

  // Map 역직렬화
  factory SessionConfig.fromMap(Map<String, dynamic> map) {
    return SessionConfig(
      subjectId: map['subjectId'] ?? '공부',
      focusSeconds: map['focusSeconds'] ?? ((map['focusMinutes'] ?? 50) * 60),
      breakMin: map['breakMin'] ?? 5,
      breakMax: map['breakMax'] ?? 15,
      preset: map['preset'] ?? 'study',
      autoStartBreak: map['autoStartBreak'] ?? true,
    );
  }

  // 기본값 설정
  factory SessionConfig.defaultConfig() {
    return SessionConfig(
      subjectId: '공부',
      focusSeconds: 50 * 60,
      breakMin: 5,
      breakMax: 15,
      preset: 'study',
      autoStartBreak: true,
    );
  }
}

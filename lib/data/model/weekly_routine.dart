class WeeklyRoutine {
  final int dayOfWeek; // 1 (월요일) ~ 7 (일요일)
  final String category; // '개발', '공부', '독서', '디자인', '기타' 등
  final String title; // 루틴 설명 (예: '퇴근 후 리액트 공부')
  final int targetMinutes; // 목표 집중 시간 (분)
  final bool isCompleted; // 달성 완료 여부
  final String lastUpdatedDate; // 마지막 완료 날짜 (YYYY-MM-DD 형식)

  WeeklyRoutine({
    required this.dayOfWeek,
    required this.category,
    required this.title,
    required this.targetMinutes,
    this.isCompleted = false,
    this.lastUpdatedDate = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'dayOfWeek': dayOfWeek,
      'category': category,
      'title': title,
      'targetMinutes': targetMinutes,
      'isCompleted': isCompleted,
      'lastUpdatedDate': lastUpdatedDate,
    };
  }

  factory WeeklyRoutine.fromMap(Map<String, dynamic> map) {
    return WeeklyRoutine(
      dayOfWeek: map['dayOfWeek'] ?? 1,
      category: map['category'] ?? '개발',
      title: map['title'] ?? '',
      targetMinutes: map['targetMinutes'] ?? 30,
      isCompleted: map['isCompleted'] ?? false,
      lastUpdatedDate: map['lastUpdatedDate'] ?? '',
    );
  }

  WeeklyRoutine copyWith({
    int? dayOfWeek,
    String? category,
    String? title,
    int? targetMinutes,
    bool? isCompleted,
    String? lastUpdatedDate,
  }) {
    return WeeklyRoutine(
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      category: category ?? this.category,
      title: title ?? this.title,
      targetMinutes: targetMinutes ?? this.targetMinutes,
      isCompleted: isCompleted ?? this.isCompleted,
      lastUpdatedDate: lastUpdatedDate ?? this.lastUpdatedDate,
    );
  }
}

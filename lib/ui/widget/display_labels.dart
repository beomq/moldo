import 'package:easy_localization/easy_localization.dart';

// 카테고리는 서버와 기기에 저장한 값을 유지하고, 표시할 때만 번역한다.
String categoryLabel(String value) => switch (value) {
      '전체' => 'category.all'.tr(),
      '공부' => 'category.study'.tr(),
      '개발' => 'category.coding'.tr(),
      '독서' => 'category.reading'.tr(),
      '디자인' => 'category.design'.tr(),
      '운동' => 'category.exercise'.tr(),
      '러닝' => 'category.running'.tr(),
      '기타' => 'category.other'.tr(),
      _ => value,
    };

List<String> get weekdayLabels => [
      'days.mon'.tr(),
      'days.tue'.tr(),
      'days.wed'.tr(),
      'days.thu'.tr(),
      'days.fri'.tr(),
      'days.sat'.tr(),
      'days.sun'.tr(),
    ];

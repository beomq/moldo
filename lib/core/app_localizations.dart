import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

extension AppLocalizations on BuildContext {
  /// 앱 문구와 기본 위젯 문구의 번역.
  ///
  /// easy_localization은 flutter/material의 번역만 넘긴다. material_ui의 시간 선택
  /// 창 같은 기본 문구도 한국어로 나오도록 함께 넣는다.
  List<LocalizationsDelegate<dynamic>> get appLocalizationDelegates => [
        ...localizationDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ];
}

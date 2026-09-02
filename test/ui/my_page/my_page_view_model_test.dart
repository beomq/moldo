import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';

void main() {
  test('소셜 프로필이 없으면 테스트 사용자와 기린 사진을 노출하지 않는다', () {
    isFirebaseInitialized = false;
    final viewModel = MyPageViewModel();

    expect(viewModel.getNickname(), '몰두 사용자');
    expect(viewModel.getProfileImageUrl(), isNull);
  });
}

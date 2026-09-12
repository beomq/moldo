import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/social_login_profile.dart';

void main() {
  test('소셜 프로필의 이름과 사진을 Firebase 사용자에 반영한다', () async {
    String? savedName;
    String? savedPhotoUrl;

    await syncSocialLoginProfile(
      profile: const SocialLoginProfile(
        displayName: '몰두 사용자',
        photoUrl: 'https://example.com/profile.png',
      ),
      updateDisplayName: (value) async => savedName = value,
      updatePhotoUrl: (value) async => savedPhotoUrl = value,
    );

    expect(savedName, '몰두 사용자');
    expect(savedPhotoUrl, 'https://example.com/profile.png');
  });

  test('비어 있는 소셜 프로필 값은 기존 Firebase 정보를 지우지 않는다', () async {
    var nameUpdates = 0;
    var photoUpdates = 0;

    await syncSocialLoginProfile(
      profile: const SocialLoginProfile(displayName: '  ', photoUrl: ''),
      updateDisplayName: (_) async => nameUpdates++,
      updatePhotoUrl: (_) async => photoUpdates++,
    );

    expect(nameUpdates, 0);
    expect(photoUpdates, 0);
  });

  test('사용자가 저장한 닉네임은 소셜 재로그인 이름보다 우선한다', () async {
    String? savedName;

    await syncSocialLoginProfile(
      profile: const SocialLoginProfile(displayName: '카카오 이름'),
      preservedDisplayName: '내 몰두 이름',
      updateDisplayName: (value) async => savedName = value,
      updatePhotoUrl: (_) async {},
    );

    expect(savedName, '내 몰두 이름');
  });
}

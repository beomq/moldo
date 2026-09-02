class SocialLoginProfile {
  const SocialLoginProfile({
    this.displayName,
    this.photoUrl,
  });

  final String? displayName;
  final String? photoUrl;
}

Future<void> syncSocialLoginProfile({
  required SocialLoginProfile profile,
  required Future<void> Function(String?) updateDisplayName,
  required Future<void> Function(String?) updatePhotoUrl,
}) async {
  final displayName = profile.displayName?.trim();
  if (displayName != null && displayName.isNotEmpty) {
    await updateDisplayName(displayName);
  }

  final photoUrl = profile.photoUrl?.trim();
  if (photoUrl != null && photoUrl.isNotEmpty) {
    await updatePhotoUrl(photoUrl);
  }
}

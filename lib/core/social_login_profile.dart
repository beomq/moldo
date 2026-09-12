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
  String? preservedDisplayName,
  required Future<void> Function(String?) updateDisplayName,
  required Future<void> Function(String?) updatePhotoUrl,
}) async {
  final preservedName = preservedDisplayName?.trim();
  final socialName = profile.displayName?.trim();
  final displayName = preservedName != null && preservedName.isNotEmpty
      ? preservedName
      : socialName;
  if (displayName != null && displayName.isNotEmpty) {
    await updateDisplayName(displayName);
  }

  final photoUrl = profile.photoUrl?.trim();
  if (photoUrl != null && photoUrl.isNotEmpty) {
    await updatePhotoUrl(photoUrl);
  }
}

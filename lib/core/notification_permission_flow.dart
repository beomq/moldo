enum NotificationPermissionAction {
  request,
  warnAppDisabled,
  warnSystemDisabled,
  proceed,
}

NotificationPermissionAction notificationPermissionAction({
  required bool hasPrompted,
  required bool isGranted,
  required bool isAppEnabled,
}) {
  if (!isAppEnabled) {
    return NotificationPermissionAction.warnAppDisabled;
  }
  if (isGranted) {
    return NotificationPermissionAction.proceed;
  }
  return hasPrompted
      ? NotificationPermissionAction.warnSystemDisabled
      : NotificationPermissionAction.request;
}

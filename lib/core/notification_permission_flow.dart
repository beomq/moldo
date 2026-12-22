enum NotificationPermissionAction {
  request,
  warnAppDisabled,
  warnSystemDisabled,
  warnLateAlarm,
  proceed,
}

NotificationPermissionAction notificationPermissionAction({
  required bool hasPrompted,
  required bool isGranted,
  required bool isAppEnabled,
  required bool shouldWarnLateAlarm,
}) {
  if (!isAppEnabled) {
    return NotificationPermissionAction.warnAppDisabled;
  }
  if (isGranted) {
    return shouldWarnLateAlarm
        ? NotificationPermissionAction.warnLateAlarm
        : NotificationPermissionAction.proceed;
  }
  return hasPrompted
      ? NotificationPermissionAction.warnSystemDisabled
      : NotificationPermissionAction.request;
}

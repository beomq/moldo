import UIKit
import Flutter
import ActivityKit
import NidThirdPartyLogin

struct TimerAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var title: String
    var endTime: Date
    var isStudying: Bool
  }
  var totalDuration: String
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var currentActivity: Any?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.random_break_timer/live_activity",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self else {
          result(FlutterError(code: "APP_DELEGATE_GONE", message: nil, details: nil))
          return
        }
        switch call.method {
        case "upsertLiveActivity", "startLiveActivity", "updateLiveActivity":
          guard
            let args = call.arguments as? [String: Any],
            let title = args["title"] as? String,
            let remainingSeconds = args["remainingSeconds"] as? Int,
            let isStudying = args["isStudying"] as? Bool,
            let endTimeStamp = args["endTimeStamp"] as? Int64
          else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Arguments are missing", details: nil))
            return
          }
          Task { @MainActor in
            await self.upsertLiveActivity(
              title: title,
              remainingSeconds: remainingSeconds,
              isStudying: isStudying,
              endTimeStamp: endTimeStamp,
              result: result
            )
          }
        case "stopLiveActivity":
          Task { @MainActor in
            await self.stopAllActivities()
            result("stopped")
          }
        case "liveActivityAuthorization":
          if #available(iOS 16.1, *) {
            result(ActivityAuthorizationInfo().areActivitiesEnabled ? "enabled" : "disabled")
          } else {
            result("unsupported")
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return launched
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if NidOAuth.shared.handleURL(url) { return true }
    return super.application(app, open: url, options: options)
  }

  @MainActor
  private func upsertLiveActivity(
    title: String,
    remainingSeconds: Int,
    isStudying: Bool,
    endTimeStamp: Int64,
    result: @escaping FlutterResult
  ) async {
    guard #available(iOS 16.1, *) else {
      result(FlutterError(code: "UNSUPPORTED_OS", message: "iOS 16.1+ required", details: nil))
      return
    }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      result(FlutterError(code: "ACTIVITY_DISABLED", message: "Live Activities are disabled", details: nil))
      return
    }

    let endTime = Date(timeIntervalSince1970: Double(endTimeStamp) / 1000.0)
    let state = TimerAttributes.ContentState(
      title: title,
      endTime: endTime,
      isStudying: isStudying
    )
    if let activity = (currentActivity as? Activity<TimerAttributes>)
        ?? Activity<TimerAttributes>.activities.first {
      if #available(iOS 16.2, *) {
        await activity.update(ActivityContent(state: state, staleDate: endTime))
      } else {
        await activity.update(using: state)
      }
      currentActivity = activity
      result("updated:\(activity.id)")
      return
    }

    do {
      let attributes = TimerAttributes(totalDuration: "\(remainingSeconds)초")
      let activity: Activity<TimerAttributes>
      if #available(iOS 16.2, *) {
        activity = try Activity<TimerAttributes>.request(
          attributes: attributes,
          content: ActivityContent(state: state, staleDate: endTime),
          pushType: nil
        )
      } else {
        activity = try Activity<TimerAttributes>.request(
          attributes: attributes,
          contentState: state,
          pushType: nil
        )
      }
      currentActivity = activity
      result("started:\(activity.id)")
    } catch {
      result(FlutterError(code: "LIVE_ACTIVITY_ERROR", message: error.localizedDescription, details: nil))
    }
  }

  @MainActor
  private func stopAllActivities() async {
    guard #available(iOS 16.1, *) else { return }
    for activity in Activity<TimerAttributes>.activities {
      await activity.end(dismissalPolicy: .immediate)
    }
    currentActivity = nil
  }
}

import UIKit
import Flutter
import ActivityKit

// 1. Live Activity에 실시간 매칭할 데이터 속성 정의
struct TimerAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var title: String
    var endTime: Date
    var isStudying: Bool
    // 집중이 끝난 뒤 이어질 휴식의 종료 시각. 목표를 채우면 없다.
    var breakEndTime: Date? = nil
    // 종료 시각에 iOS가 화면을 다시 그려 주는지.
    var refreshesAtEnd: Bool? = nil
  }
  var totalDuration: String
}

class MainViewController: FlutterViewController {
  // Duo의 바깥 화면은 시간과 배터리를 옆 세로 줄에 두고 그 폭만큼 앱을 좁힌다.
  // 타이머를 넓게 보여 주려고 이 표시를 위쪽 가로 배치로 되돌린다.
  @available(iOS 27.1, *)
  override var preferredVerticalBarBehavior: UIVerticalBarBehavior { .disabled }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  
  // 활성화된 실시간 액티비티 세션 추적 참조 변수
  private var currentActivity: Any? = nil

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 정하지 않으면 Firebase가 혼자 맡아, 예약 알림을 눌러도 모임방이 열리지 않고
    // 앱을 보고 있을 때 띄운 알림은 보이지 않는다.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let timeZone = FlutterMethodChannel(
      name: "com.beomseok.moldo/time_zone",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    timeZone.setMethodCallHandler { call, result in
      if call.method == "identifier" {
        result(TimeZone.current.identifier)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
      let channel = FlutterMethodChannel(name: "com.random_break_timer/live_activity",
                                         binaryMessenger: engineBridge.applicationRegistrar.messenger())
      channel.setMethodCallHandler({
        [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
        guard let self = self else { return }
        
        switch call.method {
        case "startLiveActivity":
          if let args = call.arguments as? [String: Any],
             let title = args["title"] as? String,
             let remainingSeconds = args["remainingSeconds"] as? Int,
             let isStudying = args["isStudying"] as? Bool,
             let endTimeStamp = args["endTimeStamp"] as? Int64 {
            self.startLiveActivity(title: title, remainingSeconds: remainingSeconds, isStudying: isStudying, endTimeStamp: endTimeStamp, breakEndTimeStamp: args["breakEndTimeStamp"] as? Int64, result: result)
          } else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Arguments are missing", details: nil))
          }
        case "stopLiveActivity":
          self.stopLiveActivity(result: result)
        default:
          result(FlutterMethodNotImplemented)
        }
      })
  }

  // --- Swift Live Activities (ActivityKit) API 바인딩 메서드 ---

  private func startLiveActivity(title: String, remainingSeconds: Int, isStudying: Bool, endTimeStamp: Int64, breakEndTimeStamp: Int64?, result: @escaping FlutterResult) {
    if #available(iOS 16.1, *) {
      // 이미 켜진 라이브 액티비티가 있다면 선제적으로 정리
      self.stopAllActivities()

      let attributes = TimerAttributes(totalDuration: "\(remainingSeconds)초")
      let endTime = Date(timeIntervalSince1970: Double(endTimeStamp) / 1000.0)
      let breakEndTime = breakEndTimeStamp.map { Date(timeIntervalSince1970: Double($0) / 1000.0) }
      // iOS 16.2부터, 요청하고 2분이 지난 뒤에만 화면을 다시 그려 준다.
      var refreshesAtEnd = false
      if #available(iOS 16.2, *) {
        refreshesAtEnd = endTime.timeIntervalSinceNow >= 119
      }
      let initialContentState = TimerAttributes.ContentState(title: title, endTime: endTime, isStudying: isStudying, breakEndTime: breakEndTime, refreshesAtEnd: refreshesAtEnd)

      do {
        let activity: Activity<TimerAttributes>
        if #available(iOS 16.2, *) {
          // 앱이 멈춰 있어도 종료 시각에 화면을 다시 그리게 한다.
          activity = try Activity.request(
            attributes: attributes,
            content: ActivityContent(state: initialContentState, staleDate: endTime),
            pushType: nil
          )
        } else {
          activity = try Activity.request(
            attributes: attributes,
            contentState: initialContentState,
            pushType: nil
          )
        }
        self.currentActivity = activity
        result("Live Activity Started successfully: \(activity.id)")
      } catch {
        result(FlutterError(code: "LIVE_ACTIVITY_ERROR", message: error.localizedDescription, details: nil))
      }
    } else {
      result(FlutterError(code: "UNSUPPORTED_OS", message: "Live Activities are only supported in iOS 16.1+", details: nil))
    }
  }

  private func stopLiveActivity(result: @escaping FlutterResult) {
    self.stopAllActivities()
    result("Live Activity Stopped successfully")
  }

  private func stopAllActivities() {
    if #available(iOS 16.1, *) {
      for activity in Activity<TimerAttributes>.activities {
        Task {
          await activity.end(dismissalPolicy: .immediate)
        }
      }
      self.currentActivity = nil
    }
  }
}

import UIKit
import Flutter
import ActivityKit
import NidThirdPartyLogin

// 1. Live Activity에 실시간 매칭할 데이터 속성 정의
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
  
  // 활성화된 실시간 액티비티 세션 추적 참조 변수
  private var currentActivity: Any? = nil

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    
    let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    
    // 2. Flutter 통신용 Method Channel 바인딩 개설 (window 및 rootViewController가 안전하게 세팅된 이후 수행)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(name: "com.random_break_timer/live_activity",
                                         binaryMessenger: controller.binaryMessenger)
      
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
            self.startLiveActivity(title: title, remainingSeconds: remainingSeconds, isStudying: isStudying, endTimeStamp: endTimeStamp, result: result)
          } else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Arguments are missing", details: nil))
          }
        case "updateLiveActivity":
          if let args = call.arguments as? [String: Any],
             let title = args["title"] as? String,
             let remainingSeconds = args["remainingSeconds"] as? Int,
             let isStudying = args["isStudying"] as? Bool,
             let endTimeStamp = args["endTimeStamp"] as? Int64 {
            self.updateLiveActivity(title: title, remainingSeconds: remainingSeconds, isStudying: isStudying, endTimeStamp: endTimeStamp, result: result)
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

    return result
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey : Any] = [:]
  ) -> Bool {
    if NidOAuth.shared.handleURL(url) {
      return true
    }
    return super.application(app, open: url, options: options)
  }

  // --- Swift Live Activities (ActivityKit) API 바인딩 메서드 ---

  private func startLiveActivity(title: String, remainingSeconds: Int, isStudying: Bool, endTimeStamp: Int64, result: @escaping FlutterResult) {
    if #available(iOS 16.1, *) {
      // 이미 켜진 라이브 액티비티가 있다면 선제적으로 정리
      self.stopAllActivities()

      let attributes = TimerAttributes(totalDuration: "\(remainingSeconds)초")
      let endTime = Date(timeIntervalSince1970: Double(endTimeStamp) / 1000.0)
      let initialContentState = TimerAttributes.ContentState(title: title, endTime: endTime, isStudying: isStudying)

      do {
        let activity = try Activity<TimerAttributes>.request(
          attributes: attributes,
          contentState: initialContentState,
          pushType: nil
        )
        self.currentActivity = activity
        result("Live Activity Started successfully: \(activity.id)")
      } catch {
        result(FlutterError(code: "LIVE_ACTIVITY_ERROR", message: error.localizedDescription, details: nil))
      }
    } else {
      result(FlutterError(code: "UNSUPPORTED_OS", message: "Live Activities are only supported in iOS 16.1+", details: nil))
    }
  }

  private func updateLiveActivity(title: String, remainingSeconds: Int, isStudying: Bool, endTimeStamp: Int64, result: @escaping FlutterResult) {
    if #available(iOS 16.1, *) {
      let endTime = Date(timeIntervalSince1970: Double(endTimeStamp) / 1000.0)
      let updatedState = TimerAttributes.ContentState(title: title, endTime: endTime, isStudying: isStudying)

      Task {
        if let activity = self.currentActivity as? Activity<TimerAttributes> {
          await activity.update(using: updatedState)
          result("Live Activity Updated successfully")
        } else {
          // 활성화된 참조가 유실된 경우 대기 중인 모든 액티비티 검사 및 동기 업데이트
          for activity in Activity<TimerAttributes>.activities {
            await activity.update(using: updatedState)
          }
          result("Live Activity Batch Updated successfully")
        }
      }
    } else {
      result(FlutterError(code: "UNSUPPORTED_OS", message: "iOS 16.1+ required", details: nil))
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

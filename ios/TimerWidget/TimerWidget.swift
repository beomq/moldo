import ActivityKit
import WidgetKit
import SwiftUI

// AppDelegate.swift에 정의된 TimerAttributes 구조체와 100% 매칭되어야 연동됩니다.
struct TimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var endTime: Date
        var isStudying: Bool
        var breakEndTime: Date? = nil
        var refreshesAtEnd: Bool? = nil
    }
    var totalDuration: String
}

/// 지금 보여 줄 내용.
///
/// 앱이 멈춰 있으면 상태를 갱신할 수 없다. 대신 종료 시각을 staleDate로 정해 두면
/// 시스템이 그때 화면을 다시 그리므로, 이어질 휴식이나 완료 안내로 바꿔 보여 준다.
/// 제때 다시 그려지지 않는 짧은 타이머는 끝난 뒤에도 맞는 문구와, 종료 시각부터
/// 스스로 세기 시작하는 휴식 시계를 처음부터 함께 보여 준다.
private struct TimerDisplay {
    let title: String
    let subtitle: String
    let message: String
    let isStudying: Bool
    /// 카운트다운할 구간. 더 셀 시간이 없으면 nil이다.
    let countdown: ClosedRange<Date>?
    /// 휴식한 시간을 셀 구간. 종료 시각 전에는 0:00에 머문다.
    var restClock: ClosedRange<Date>? = nil

    var symbol: String { isStudying ? "flame.fill" : "cup.and.saucer.fill" }
    var tint: Color { isStudying ? .orange : .cyan }

    init(_ context: ActivityViewContext<TimerAttributes>) {
        let state = context.state
        var hasEnded = Date.now >= state.endTime
        if #available(iOSApplicationExtension 16.2, *) {
            hasEnded = hasEnded || context.isStale
        }

        let isRestNext = state.isStudying && (state.breakEndTime ?? .distantPast) > state.endTime
        if !hasEnded, state.refreshesAtEnd == false {
            title = state.isStudying ? "몰입 집중 🔥" : "랜덤 휴식 ☕"
            subtitle = isRestNext ? "휴식한 시간"
                : state.isStudying ? "0:00이면 오늘 목표 달성" : "0:00이면 다시 집중해요"
            message = isRestNext ? "0:00이 되면 잠깐 쉬어가세요 ☕" : subtitle
            isStudying = state.isStudying
            countdown = min(Date.now, state.endTime)...state.endTime
            restClock = isRestNext ? state.breakEndTime.map { state.endTime...$0 } : nil
        } else if !hasEnded {
            title = state.title
            subtitle = state.isStudying ? "몰입 집중 시간" : "랜덤 휴식 시간"
            message = state.isStudying
                ? "계속해서 집중을 몰아붙이세요! 🔥" : "충분히 숨을 고르고 휴식하세요 ☕"
            isStudying = state.isStudying
            countdown = min(Date.now, state.endTime)...state.endTime
        } else if isRestNext, let breakEnd = state.breakEndTime {
            title = "랜덤 휴식 시간 ☕"
            // 휴식이 끝나는 순간에는 다시 그려지지 않으므로 그 뒤에도 맞는 문구를 쓴다.
            subtitle = "0:00이면 다시 집중해요"
            message = "충분히 숨을 고르고 휴식하세요 ☕"
            isStudying = false
            countdown = state.endTime...breakEnd
        } else {
            title = state.isStudying ? "오늘 목표 달성! 🎉" : "휴식 끝! 🔥"
            subtitle = state.isStudying ? "앱을 열어 기록을 마무리하세요" : "앱을 열어 다음 집중을 시작하세요"
            message = subtitle
            isStudying = state.isStudying
            countdown = nil
        }
    }
}

private struct CountdownText: View {
    let display: TimerDisplay

    var body: some View {
        if let countdown = display.countdown {
            // iOS 네이티브 자동 실시간 카운트다운 텍스트
            Text(timerInterval: countdown, countsDown: true)
                .multilineTextAlignment(.trailing)
        } else {
            Text("완료")
        }
    }
}

struct TimerWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerAttributes.self) { context in
            // 1. 잠금화면(Lock Screen) 및 알림 센터에 노출되는 Live Activity 카드 레이아웃
            let display = TimerDisplay(context)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: display.symbol)
                        .foregroundColor(display.tint)
                        .font(.title2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(display.title)
                            .font(.headline)
                            .foregroundColor(.white)

                        HStack(spacing: 4) {
                            Text(display.subtitle)
                            if let restClock = display.restClock {
                                Text(timerInterval: restClock, countsDown: false)
                                    .frame(maxWidth: 60, alignment: .leading)
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.gray)
                    }

                    Spacer()

                    CountdownText(display: display)
                        .font(.system(.title, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundColor(display.tint)
                }
            }
            .padding(16)
            .background(Color(red: 22/255, green: 22/255, blue: 42/255)) // #16162A 다크 네이비 톤
        } dynamicIsland: { context in
            // 2. 다이나믹 아일랜드(Dynamic Island)에 노출되는 다양한 레이아웃 정의
            let display = TimerDisplay(context)
            return DynamicIsland {
                // 다이나믹 아일랜드가 확장되었을 때 (Expanded)
                DynamicIslandExpandedRegion(.leading) {
                    HStack {
                        Image(systemName: display.symbol)
                            .foregroundColor(display.tint)
                        Spacer(minLength: 4)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    // 확장 우측 영역: 실시간 타이머 카운트다운
                    CountdownText(display: display)
                        .font(.system(.headline, design: .monospaced))
                        .foregroundColor(display.tint)
                        .frame(width: 80, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    // 확장 중앙 영역: 집중 타이틀
                    Text(display.title)
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // 확장 하단 영역: 격려 메시지 또는 상태
                    HStack {
                        Text(display.message)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                }
            } compactLeading: {
                // 다이나믹 아일랜드 소형 좌측 (Compact Leading)
                Image(systemName: display.symbol)
                    .foregroundColor(display.tint)
            } compactTrailing: {
                // 다이나믹 아일랜드 소형 우측 (Compact Trailing) - 실시간 카운트다운
                CountdownText(display: display)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(display.tint)
                    .frame(width: 48, alignment: .trailing)
            } minimal: {
                // 다이나믹 아일랜드 최소 상태 (다른 앱이 리소스를 차지할 때 점으로 표시되는 영역)
                Image(systemName: display.symbol)
                    .foregroundColor(display.tint)
            }
            .keylineTint(display.tint)
        }
    }
}

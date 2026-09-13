import ActivityKit
import WidgetKit
import SwiftUI

// AppDelegate.swift에 정의된 TimerAttributes 구조체와 100% 매칭되어야 연동됩니다.
struct TimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var endTime: Date
        var isStudying: Bool
    }
    var totalDuration: String
}

private struct TimerCountdown: View {
    let endTime: Date
    let isStale: Bool
    let font: Font
    let width: CGFloat?

    var body: some View {
        let now = Date.now
        Group {
            if isStale || endTime <= now {
                Text("완료")
            } else {
                Text(timerInterval: now...endTime, countsDown: true)
            }
        }
        .font(font)
        .fontWeight(.bold)
        .frame(width: width, alignment: .trailing)
    }
}

@ViewBuilder
private func timerCountdown(
    context: ActivityViewContext<TimerAttributes>,
    font: Font,
    width: CGFloat? = nil
) -> some View {
    if #available(iOSApplicationExtension 16.2, *) {
        TimerCountdown(
            endTime: context.state.endTime,
            isStale: context.isStale,
            font: font,
            width: width
        )
    } else {
        TimerCountdown(
            endTime: context.state.endTime,
            isStale: context.state.endTime <= Date.now,
            font: font,
            width: width
        )
    }
}

struct TimerWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerAttributes.self) { context in
            // 1. 잠금화면(Lock Screen) 및 알림 센터에 노출되는 Live Activity 카드 레이아웃
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: context.state.isStudying ? "flame.fill" : "cup.and.saucer.fill")
                        .foregroundColor(context.state.isStudying ? .orange : .cyan)
                        .font(.title2)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.title)
                            .font(.headline)
                            .foregroundColor(.white)
                        
                        Text(context.state.isStudying ? "몰입 집중 시간" : "랜덤 휴식 시간")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    
                    Spacer()
                    
                    // staleDate 이후에는 역방향 범위를 만들지 않고 완료 상태를 표시한다.
                    timerCountdown(
                        context: context,
                        font: .system(.title, design: .monospaced)
                    )
                    .foregroundColor(context.state.isStudying ? .orange : .cyan)
                }
            }
            .padding(16)
            .background(Color(red: 22/255, green: 22/255, blue: 42/255)) // #16162A 다크 네이비 톤
        } dynamicIsland: { context in
            // 2. 다이나믹 아일랜드(Dynamic Island)에 노출되는 다양한 레이아웃 정의
            DynamicIsland {
                // 다이나믹 아일랜드가 확장되었을 때 (Expanded)
                DynamicIslandExpandedRegion(.leading) {
                    HStack {
                        Image(systemName: context.state.isStudying ? "flame.fill" : "cup.and.saucer.fill")
                            .foregroundColor(context.state.isStudying ? .orange : .cyan)
                        Spacer(minLength: 4)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    // 확장 우측 영역: 실시간 타이머 카운트다운
                    timerCountdown(
                        context: context,
                        font: .system(.headline, design: .monospaced),
                        width: 80
                    )
                    .foregroundColor(context.state.isStudying ? .orange : .cyan)
                }
                DynamicIslandExpandedRegion(.center) {
                    // 확장 중앙 영역: 집중 타이틀
                    Text(context.state.title)
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // 확장 하단 영역: 격려 메시지 또는 상태
                    HStack {
                        Text(context.state.isStudying ? "계속해서 집중을 몰아붙이세요! 🔥" : "충분히 숨을 고르고 휴식하세요 ☕")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                }
            } compactLeading: {
                // 다이나믹 아일랜드 소형 좌측 (Compact Leading)
                Image(systemName: context.state.isStudying ? "flame.fill" : "cup.and.saucer.fill")
                    .foregroundColor(context.state.isStudying ? .orange : .cyan)
            } compactTrailing: {
                // 다이나믹 아일랜드 소형 우측 (Compact Trailing) - 실시간 카운트다운
                timerCountdown(
                    context: context,
                    font: .system(.caption, design: .monospaced),
                    width: 48
                )
                .foregroundColor(context.state.isStudying ? .orange : .cyan)
            } minimal: {
                // 다이나믹 아일랜드 최소 상태 (다른 앱이 리소스를 차지할 때 점으로 표시되는 영역)
                Image(systemName: context.state.isStudying ? "flame.fill" : "cup.and.saucer.fill")
                    .foregroundColor(context.state.isStudying ? .orange : .cyan)
            }
            .keylineTint(context.state.isStudying ? Color.orange : Color.cyan)
        }
    }
}

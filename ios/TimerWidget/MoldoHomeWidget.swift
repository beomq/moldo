import SwiftUI
import UIKit
import WidgetKit

private let appGroupId = "group.com.beomseok.moldo.shared"
private let widgetKind = "MoldoHomeWidget"
private let widgetDeepLink = URL(string: "moldo://timer/start-settings?homeWidget=true")!

private struct FocusDay: Codable, Identifiable {
    let date: String
    let focusedSeconds: Int
    // 앱을 갱신하기 전에 저장된 값에는 없다.
    var goalFocusedSeconds: Int?
    var id: String { date }
}

private enum CharacterMood: String, CaseIterable {
    case normal, waiting, sleepy, asleep, happy
}

private struct MoldoHomeEntry: TimelineEntry {
    let date: Date
    let hasData: Bool
    let nickname: String
    let todayFocusedSeconds: Int
    let todayGoalFocusedSeconds: Int
    let goalSeconds: Int
    let recentDays: [FocusDay]
    let avatarPaths: [String: String]
    let lastForegroundAt: Date?
    let happyUntil: Date?

    var mood: CharacterMood {
        if let happyUntil, date < happyUntil { return .happy }
        guard let lastForegroundAt, date >= lastForegroundAt else { return .normal }
        let elapsed = date.timeIntervalSince(lastForegroundAt)
        if elapsed >= 7 * 86_400 { return .asleep }
        if elapsed >= 3 * 86_400 { return .sleepy }
        if elapsed >= 24 * 3_600 { return .waiting }
        return .normal
    }

    var avatarPath: String? {
        let moodPath = avatarPaths[mood.rawValue]
        if moodPath?.isEmpty == false { return moodPath }
        let normalPath = avatarPaths[CharacterMood.normal.rawValue]
        return normalPath?.isEmpty == false ? normalPath : nil
    }
}

private struct MoldoHomeProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoldoHomeEntry {
        MoldoHomeEntry(
            date: Date(),
            hasData: true,
            nickname: "몰두 사용자",
            todayFocusedSeconds: 3_900,
            todayGoalFocusedSeconds: 3_900,
            goalSeconds: 7_200,
            recentDays: Self.placeholderDays,
            avatarPaths: [:],
            lastForegroundAt: Date(),
            happyUntil: nil
        )
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (MoldoHomeEntry) -> Void
    ) {
        completion(context.isPreview ? placeholder(in: context) : loadEntry(at: Date()))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<MoldoHomeEntry>) -> Void
    ) {
        let now = Date()
        let defaults = UserDefaults(suiteName: appGroupId)
        let lastForegroundAt = Self.instant(defaults?.string(forKey: "last_foreground_at"))
        let happyUntil = Self.instant(defaults?.string(forKey: "happy_until"))
        let calendar = Calendar.autoupdatingCurrent
        let nextMidnight = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: now)
        ) ?? now.addingTimeInterval(3_600)
        var dates = Set([now, nextMidnight])
        if let happyUntil, happyUntil > now, happyUntil <= nextMidnight {
            dates.insert(happyUntil)
        }
        if let lastForegroundAt {
            for interval in [24 * 3_600, 3 * 86_400, 7 * 86_400] {
                let transition = lastForegroundAt.addingTimeInterval(TimeInterval(interval))
                if transition > now, transition <= nextMidnight { dates.insert(transition) }
            }
        }
        let entries = dates.sorted().map { loadEntry(at: $0) }
        completion(Timeline(entries: entries, policy: .after(nextMidnight)))
    }

    private func loadEntry(at date: Date) -> MoldoHomeEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let hasData = defaults?.bool(forKey: "has_data") ?? false
        let decodedDays: [FocusDay]
        if let json = defaults?.string(forKey: "recent_days"),
           let data = json.data(using: .utf8),
           let days = try? JSONDecoder().decode([FocusDay].self, from: data) {
            decodedDays = days
        } else {
            decodedDays = []
        }
        let recentDays = Self.normalizedDays(decodedDays, now: date)
        let avatarPaths = Dictionary(uniqueKeysWithValues: CharacterMood.allCases.map {
            ($0.rawValue, defaults?.string(forKey: "avatar_path_\($0.rawValue)") ?? "")
        })
        return MoldoHomeEntry(
            date: date,
            hasData: hasData,
            nickname: defaults?.string(forKey: "nickname") ?? "",
            todayFocusedSeconds: recentDays.last?.focusedSeconds ?? 0,
            todayGoalFocusedSeconds: recentDays.last?.goalFocusedSeconds ?? 0,
            goalSeconds: defaults?.integer(forKey: "goal_seconds") ?? 0,
            recentDays: recentDays,
            avatarPaths: avatarPaths,
            lastForegroundAt: Self.instant(defaults?.string(forKey: "last_foreground_at")),
            happyUntil: Self.instant(defaults?.string(forKey: "happy_until"))
        )
    }

    private static func instant(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    private static func normalizedDays(_ stored: [FocusDay], now: Date) -> [FocusDay] {
        let values = Dictionary(uniqueKeysWithValues: stored.map { ($0.date, $0) })
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: now)
        return (-6...0).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else {
                return nil
            }
            let key = dayKey(day)
            let focused = values[key]?.focusedSeconds ?? 0
            return FocusDay(
                date: key,
                focusedSeconds: focused,
                goalFocusedSeconds: values[key]?.goalFocusedSeconds ?? focused
            )
        }
    }

    private static func dayKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static let placeholderDays: [FocusDay] = [
        FocusDay(date: "2026-09-06", focusedSeconds: 1_800),
        FocusDay(date: "2026-09-07", focusedSeconds: 3_600),
        FocusDay(date: "2026-09-08", focusedSeconds: 2_700),
        FocusDay(date: "2026-09-09", focusedSeconds: 5_400),
        FocusDay(date: "2026-09-10", focusedSeconds: 4_200),
        FocusDay(date: "2026-09-11", focusedSeconds: 6_000),
        FocusDay(date: "2026-09-12", focusedSeconds: 3_900),
    ]
}

private struct MoldoHomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoldoHomeEntry

    var body: some View {
        Group {
            if entry.hasData {
                if family == .systemMedium {
                    mediumContent
                } else {
                    smallContent
                }
            } else {
                signedOutContent
            }
        }
        .widgetURL(widgetDeepLink)
        .moldoWidgetBackground()
    }

    private var smallContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                avatar(size: 70)
                Spacer(minLength: 4)
                Text("TODAY")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundColor(MoldoPalette.coral)
            }
            Spacer(minLength: 8)
            Text(formatFocus(entry.todayFocusedSeconds))
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.72)
                .lineLimit(1)
                .foregroundColor(MoldoPalette.heading)
            Text("오늘 집중한 시간")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(MoldoPalette.secondaryText)
        }
        .padding(16)
    }

    private var mediumContent: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                avatar(size: 66)
                Text(entry.nickname.isEmpty ? "몰두 사용자" : entry.nickname)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(MoldoPalette.heading)
                    .lineLimit(1)
                Text(formatFocus(entry.todayFocusedSeconds))
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundColor(MoldoPalette.coral)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                Text("오늘의 집중")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(MoldoPalette.secondaryText)
            }
            .frame(width: 105, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                goalHeader
                ProgressView(value: progress)
                    .tint(MoldoPalette.coral)
                    .scaleEffect(x: 1, y: 1.6, anchor: .center)
                sevenDayChart
            }
        }
        .padding(16)
    }

    // 자유 집중까지 적으면 길어서, 좁은 위젯에서도 잘리지 않게 두 줄로 넘긴다.
    @ViewBuilder
    private var goalHeader: some View {
        let title = Text("목표 진행")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundColor(MoldoPalette.heading)
        let progress = Text(progressText)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundColor(MoldoPalette.coral)
        if freeFocusedSeconds > 0 {
            (title + Text(" ") + progress)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(alignment: .firstTextBaseline) {
                title
                Spacer()
                progress
            }
        }
    }

    private var sevenDayChart: some View {
        GeometryReader { proxy in
            let maxSeconds = max(entry.recentDays.map(\.focusedSeconds).max() ?? 0, 1)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(entry.recentDays) { day in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(day.focusedSeconds == 0 ? MoldoPalette.track : MoldoPalette.violet)
                            .frame(
                                height: max(
                                    4,
                                    (proxy.size.height - 17) * CGFloat(day.focusedSeconds) / CGFloat(maxSeconds)
                                )
                            )
                        Text(weekday(day.date))
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .foregroundColor(MoldoPalette.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 56)
    }

    private var signedOutContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "diamond.fill")
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(MoldoPalette.coral)
            Spacer(minLength: 2)
            Text("집중을 시작해 보세요")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(MoldoPalette.heading)
            Text("앱에서 로그인하면 기록을 볼 수 있어요")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(MoldoPalette.secondaryText)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func avatar(size: CGFloat) -> some View {
        ZStack {
            Circle().fill(MoldoPalette.avatarBackground)
            if let path = entry.avatarPath,
               !path.isEmpty,
               let image = UIImage(contentsOfFile: path) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .padding(3)
            } else if let image = UIImage(named: "MoldoWidgetDefaultAvatar") {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .padding(3)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("장착한 원석 캐릭터")
    }

    private var progress: Double {
        guard entry.goalSeconds > 0 else { return 0 }
        return min(Double(entry.todayGoalFocusedSeconds) / Double(entry.goalSeconds), 1)
    }

    private var freeFocusedSeconds: Int {
        max(entry.todayFocusedSeconds - entry.todayGoalFocusedSeconds, 0)
    }

    private var progressText: String {
        let goal = entry.goalSeconds > 0 ? "\(Int(progress * 100))%" : "목표 없음"
        guard freeFocusedSeconds > 0 else { return goal }
        return "\(goal) · 자유 집중 \(formatFocus(freeFocusedSeconds))"
    }

    private func formatFocus(_ seconds: Int) -> String {
        let hours = seconds / 3_600
        let minutes = (seconds % 3_600) / 60
        if hours > 0 { return "\(hours)시간 \(minutes)분" }
        return "\(minutes)분"
    }

    private func weekday(_ day: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: day) else { return "-" }
        let labels = ["일", "월", "화", "수", "목", "금", "토"]
        return labels[Calendar.autoupdatingCurrent.component(.weekday, from: date) - 1]
    }
}

private enum MoldoPalette {
    static let background = Color(red: 22 / 255, green: 22 / 255, blue: 42 / 255)
    static let avatarBackground = Color(red: 38 / 255, green: 37 / 255, blue: 63 / 255)
    static let heading = Color(red: 247 / 255, green: 243 / 255, blue: 238 / 255)
    static let secondaryText = Color(red: 184 / 255, green: 181 / 255, blue: 196 / 255)
    static let coral = Color(red: 255 / 255, green: 126 / 255, blue: 103 / 255)
    static let violet = Color(red: 151 / 255, green: 123 / 255, blue: 237 / 255)
    static let track = Color(red: 57 / 255, green: 55 / 255, blue: 78 / 255)
}

private extension View {
    @ViewBuilder
    func moldoWidgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            containerBackground(for: .widget) { MoldoPalette.background }
        } else {
            background(MoldoPalette.background)
        }
    }
}

struct MoldoHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: widgetKind, provider: MoldoHomeProvider()) { entry in
            MoldoHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("몰두 기록")
        .description("장착한 원석과 오늘의 몰두 기록을 빠르게 확인해요.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

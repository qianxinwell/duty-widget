import SwiftUI
import WidgetKit
import AppIntents
import UIKit

// MARK: - 配置 Intent（长按小组件 -> 编辑小组件 里设置）

struct DutyConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "排班设置"
    static var description = IntentDescription("设置周期排班的起始日期、班次序列与班次时间")

    @Parameter(title: "起始日期（这天是周期第 1 天）")
    var startDate: Date?

    @Parameter(title: "班次序列（逗号分隔，每天一个）")
    var sequence: String?

    @Parameter(title: "班次时间（如 白:08:00-20:00;夜:20:00-08:00，可留空）")
    var times: String?

    init() {}

    init(startDate: Date?, sequence: String?, times: String?) {
        self.startDate = startDate
        self.sequence = sequence
        self.times = times
    }
}

// MARK: - 数据模型

struct DayCell: Identifiable {
    let id: Int
    let day: Int
    let label: String
    let isRest: Bool
    let colorIdx: Int
    let isToday: Bool
}

struct ShiftResult {
    let name: String
    let time: String?
    let rest: Bool
    let colorIdx: Int
}

struct DutyEntry: TimelineEntry {
    let date: Date
    let todayName: String
    let todayTime: String?
    let todayRest: Bool
    let todayColor: Int
    let nextText: String
    let monthTitle: String
    let cells: [DayCell]
}

// MARK: - 排班计算

enum DutyMath {
    static let palette: [Color] = [
        .blue, .orange, .purple, .green, .pink, .teal, .indigo, .brown, .cyan, .mint
    ]

    static func color(_ idx: Int) -> Color {
        let n = palette.count
        let i = ((idx % n) + n) % n
        return palette[i]
    }

    static func sequence(_ raw: String?) -> [String] {
        let s = (raw ?? "")
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\n", with: "")
        let arr = s.split(separator: ",").map { String($0) }.filter { !$0.isEmpty }
        return arr.isEmpty ? ["白", "白", "夜", "夜", "休", "休"] : arr
    }

    static func timeMap(_ raw: String?) -> [String: String] {
        var map: [String: String] = [:]
        let s = (raw ?? "")
            .replacingOccurrences(of: "；", with: ";")
            .replacingOccurrences(of: "：", with: ":")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: "–", with: "-")
        for piece in s.split(separator: ";") {
            let p = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = p.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2 && !parts[0].isEmpty {
                map[parts[0]] = parts[1]
            }
        }
        return map
    }

    static func isRest(_ name: String) -> Bool {
        let lower = name.lowercased()
        return name.contains("休") || lower.contains("off") || lower.contains("rest") || name == "×" || name == "-"
    }

    static func shift(on date: Date, start: Date, seq: [String], tmap: [String: String]) -> ShiftResult {
        let cal = Calendar.current
        let d0 = cal.startOfDay(for: start)
        let d = cal.startOfDay(for: date)
        let days = cal.dateComponents([.day], from: d0, to: d).day ?? 0
        let n = seq.count
        let idx = ((days % n) + n) % n
        let name = seq[idx]
        let colorIdx = seq.firstIndex(of: name) ?? idx
        return ShiftResult(name: name, time: tmap[name], rest: isRest(name), colorIdx: colorIdx)
    }

    static func entry(for date: Date, intent: DutyConfigIntent) -> DutyEntry {
        let cal = Calendar.current
        let start = cal.startOfDay(for: intent.startDate ?? Date())
        let seq = sequence(intent.sequence)
        let tmap = timeMap(intent.times)

        let today = shift(on: date, start: start, seq: seq, tmap: tmap)

        var nextText = "—"
        for i in 1...14 {
            if let d = cal.date(byAdding: .day, value: i, to: date) {
                let s = shift(on: d, start: start, seq: seq, tmap: tmap)
                if !s.rest {
                    let df = DateFormatter()
                    df.dateFormat = "M/d"
                    nextText = "\(df.string(from: d)) \(s.name)"
                    break
                }
            }
        }

        let comps = cal.dateComponents([.year, .month], from: date)
        let first = cal.date(from: comps) ?? date
        let range = cal.range(of: .day, in: .month, for: first) ?? 1..<29
        let weekday = cal.component(.weekday, from: first)   // 1 = Sunday
        let leading = (weekday + 5) % 7                       // Monday-first
        let total = leading + range.count

        var cells: [DayCell] = []
        for i in 0..<total {
            if i < leading {
                cells.append(DayCell(id: i, day: 0, label: "", isRest: false, colorIdx: 0, isToday: false))
            } else {
                let dayNum = i - leading + 1
                if let d = cal.date(byAdding: .day, value: dayNum - 1, to: first) {
                    let s = shift(on: d, start: start, seq: seq, tmap: tmap)
                    cells.append(DayCell(
                        id: i,
                        day: dayNum,
                        label: String(s.name.prefix(1)),
                        isRest: s.rest,
                        colorIdx: s.colorIdx,
                        isToday: cal.isDate(d, inSameDayAs: date)
                    ))
                }
            }
        }
        while cells.count % 7 != 0 {
            cells.append(DayCell(id: cells.count, day: 0, label: "", isRest: false, colorIdx: 0, isToday: false))
        }

        let monthTitle = "\(comps.year ?? 0)年\(comps.month ?? 0)月"
        return DutyEntry(
            date: date,
            todayName: today.name,
            todayTime: today.time,
            todayRest: today.rest,
            todayColor: today.colorIdx,
            nextText: nextText,
            monthTitle: monthTitle,
            cells: cells
        )
    }

    static func demo() -> DutyEntry {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let fake = DutyConfigIntent(startDate: start, sequence: "白,白,夜,夜,休,休", times: "白:08:00-20:00;夜:20:00-08:00")
        return entry(for: Date(), intent: fake)
    }
}

// MARK: - Provider

struct DutyProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DutyEntry {
        DutyMath.demo()
    }

    func snapshot(for configuration: DutyConfigIntent, in context: Context) async -> DutyEntry {
        if context.isPreview { return DutyMath.demo() }
        return DutyMath.entry(for: Date(), intent: configuration)
    }

    func timeline(for configuration: DutyConfigIntent, in context: Context) async -> Timeline<DutyEntry> {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        var entries: [DutyEntry] = []
        for i in 0..<7 {
            if let d = cal.date(byAdding: .day, value: i, to: start) {
                entries.append(DutyMath.entry(for: d, intent: configuration))
            }
        }
        let refresh = cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        return Timeline(entries: entries, policy: .after(refresh))
    }
}

// MARK: - Views

struct SmallDutyView: View {
    let entry: DutyEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("今日排班")
                .font(.caption2)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(entry.todayRest ? "休" : entry.todayName)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(entry.todayRest ? Color.secondary : DutyMath.color(entry.todayColor))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let t = entry.todayTime {
                    Text(t)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            Spacer(minLength: 0)
            Text("下次 \(entry.nextText)")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct MediumDutyView: View {
    let entry: DutyEntry
    private let cols = Array(repeating: GridItem(.flexible(), spacing: 1), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(entry.monthTitle)
                    .font(.system(size: 11, weight: .semibold))
                Spacer()
                Text("今日 \(entry.todayRest ? "休" : entry.todayName)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: cols, spacing: 1) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { w in
                    Text(w)
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(entry.cells) { c in
                    if c.day == 0 {
                        Color.clear.frame(height: 17)
                    } else {
                        VStack(spacing: 0) {
                            Text("\(c.day)")
                                .font(.system(size: 7))
                                .foregroundStyle(.secondary)
                            Text(c.label)
                                .font(.system(size: 9, weight: c.isToday ? .bold : .regular))
                                .foregroundStyle(c.isRest ? Color.secondary : DutyMath.color(c.colorIdx))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 17)
                        .background(
                            RoundedRectangle(cornerRadius: 3)
                                .fill(c.isToday
                                      ? Color.accentColor.opacity(0.18)
                                      : (c.isRest ? Color.secondary.opacity(0.08) : DutyMath.color(c.colorIdx).opacity(0.12)))
                        )
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct LockDutyView: View {
    let entry: DutyEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("今日排班")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(entry.todayRest ? "今天休息" : "今天 \(entry.todayName)")
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
            if let t = entry.todayTime {
                Text(t)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct DutyWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DutyEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallDutyView(entry: entry)
        case .systemMedium:
            MediumDutyView(entry: entry)
        case .accessoryRectangular:
            LockDutyView(entry: entry)
        default:
            SmallDutyView(entry: entry)
        }
    }
}

// MARK: - Widget

struct DutyWidget: Widget {
    let kind: String = "DutyCalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: DutyConfigIntent.self, provider: DutyProvider()) { entry in
            DutyWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("排班日历")
        .description("按你的周期排班显示今日班次与整月日历")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

@main
struct DutyWidgetBundle: WidgetBundle {
    var body: some Widget {
        DutyWidget()
    }
}

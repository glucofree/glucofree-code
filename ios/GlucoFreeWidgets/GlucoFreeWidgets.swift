import SwiftUI
import WidgetKit
import UIKit

private let appGroup = "group.dev.tracciacgm.cgmApp"

private struct Snapshot: TimelineEntry {
    let date: Date
    let values: [String: Any]
    var title: String { values["glucose"] as? String ?? "—" }
    var unit: String { values["unit"] as? String ?? "mg/dL" }
    var trend: String { values["trend"] as? String ?? "Tendenza non disponibile" }
    var accent: Color {
        let value = values["widgetAccent"] as? Int ?? values["accent"] as? Int ?? 0xff78e5bf
        return Color(argb: value)
    }
    var baseBackground: Color { Color(argb: values["widgetBackground"] as? Int ?? 0xff171b1b) }
    var backgroundOpacity: Double { Double(min(max(values["widgetBackgroundOpacity"] as? Int ?? 100, 60), 100)) / 100 }
    var background: Color { baseBackground.opacity(backgroundOpacity) }
    var points: [Double] { values["points"] as? [Double] ?? [] }
    var diaryTitle: String { values["diaryTitle"] as? String ?? "Nessun evento oggi" }
    var diaryDetail: String { values["diaryDetail"] as? String ?? "Apri il diario" }
    var diaryExtra: String { values["diaryExtra"] as? String ?? "Unico evento di oggi" }
    var carbs: String { values["carbs"] as? String ?? "0" }
    var carbsDetail: String { values["carbsDetail"] as? String ?? "registrazioni oggi" }
    var carbsSummary: String { values["carbsSummary"] as? String ?? "Nessun pasto con carboidrati" }
    init(date: Date, values: [String: Any]) { self.date = date; self.values = values }
}

private struct SnapshotProvider: TimelineProvider {
    let mode: String
    func placeholder(in context: Context) -> Snapshot {
        var values: [String: Any] = ["glucose": "108", "unit": "mg/dL", "trend": "→ Stabile", "readingAge": "Lettura delle 10:35", "points": [112.0, 120.0, 126.0, 118.0, 132.0, 140.0, 134.0, 128.0], "diaryTitle": "Colazione", "diaryDetail": "08:30 · pane e yogurt", "carbs": "42", "carbsDetail": "2 registrazioni oggi"]
        if mode == "diary" { values["glucose"] = "Colazione" }
        if mode == "carbs" { values["glucose"] = "42" }
        return Snapshot(date: .now, values: values)
    }
    func getSnapshot(in context: Context, completion: @escaping (Snapshot) -> Void) {
        completion(read())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Snapshot>) -> Void) {
        let current = read()
        completion(Timeline(entries: [current], policy: .after(Date.now.addingTimeInterval(5 * 60))))
    }
    private func read() -> Snapshot {
        Snapshot(date: .now, values: UserDefaults(suiteName: appGroup)?.dictionary(forKey: "snapshot") ?? [:])
    }
}

private struct GlucoWidgetView: View {
    let entry: Snapshot
    let mode: String
    @Environment(\.widgetFamily) private var family
    private var hasChart: Bool { mode == "chart" || mode == "overview_chart" }
    private var hasLinks: Bool { mode == "overview" || mode == "overview_chart" }
    private var heading: String {
        switch mode {
        case "glucose": "Glicemia"
        case "trend": "Glicemia · tendenza"
        case "chart": "Glicemia · 3 ore"
        case "diary": "Diario · oggi"
        case "carbs": "Carboidrati · oggi"
        default: "GlucoFree · riepilogo"
        }
    }
    private var foreground: Color {
        let components = UIColor(entry.baseBackground).cgColor.components ?? [0.09, 0.1, 0.1, 1]
        let luminance = 0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2]
        return luminance > 0.55 ? Color(red: 0.12, green: 0.15, blue: 0.14) : Color(red: 0.91, green: 0.94, blue: 0.93)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 4 : 8) {
            Text(heading)
                .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(entry.accent)
            if mode == "diary" {
                Text(entry.diaryTitle).font(.system(size: family == .systemSmall ? 17 : 23, weight: .semibold, design: .rounded)).lineLimit(2).foregroundStyle(foreground)
                Text(entry.diaryDetail).font(.system(size: 11)).lineLimit(2).foregroundStyle(foreground.opacity(0.72))
                if family != .systemSmall { Text(entry.diaryExtra).font(.system(size: 10)).lineLimit(1).foregroundStyle(foreground.opacity(0.68)) }
            } else if mode == "carbs" {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(entry.carbs).font(.system(size: family == .systemSmall ? 36 : 45, weight: .bold, design: .rounded)).foregroundStyle(entry.accent)
                    Text("g").font(.caption).foregroundStyle(foreground.opacity(0.72))
                }
                Text(entry.carbsDetail).font(.system(size: 11)).foregroundStyle(foreground.opacity(0.72))
                if family == .systemLarge { Text(entry.diaryTitle).font(.system(size: 12, weight: .medium)).lineLimit(1).foregroundStyle(foreground) }
                if family != .systemSmall { Text(entry.carbsSummary).font(.system(size: 10)).lineLimit(1).foregroundStyle(foreground.opacity(0.68)) }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(entry.title).font(.system(size: family == .systemSmall ? 32 : 40, weight: .semibold, design: .rounded).monospacedDigit()).minimumScaleFactor(0.62).lineLimit(1).foregroundStyle(entry.accent)
                    Text(entry.unit).font(.system(size: 10, weight: .medium)).foregroundStyle(foreground.opacity(0.72))
                }
                if mode != "glucose" {
                    Text(entry.trend).font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundStyle(foreground)
                }
                if mode == "glucose" { Text(entry.values["readingAge"] as? String ?? "In attesa di una lettura").font(.system(size: 10)).lineLimit(1).foregroundStyle(foreground.opacity(0.72)) }
                if hasChart { GlucoseSparkline(values: entry.points, accent: entry.accent, unit: entry.unit).frame(height: family == .systemSmall ? 48 : family == .systemMedium ? 64 : 104).padding(.top, 4) }
                if hasLinks && family == .systemLarge {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(entry.diaryTitle, systemImage: "book.closed").lineLimit(1)
                        Label("\(entry.carbs) g · \(entry.carbsDetail)", systemImage: "leaf").lineLimit(1)
                    }.font(.caption2).foregroundStyle(.secondary)
                }
                if hasLinks && family != .systemSmall {
                    HStack(spacing: 7) {
                        for item in [("house", "Home", "Panoramica", "glucofree://overview"), ("slider.horizontal.3", "Config.", "Preferenze", "glucofree://settings"), ("link", "Sensori", "Connessioni", "glucofree://connections"), ("book", "Diario", "Diario", "glucofree://diary"), ("leaf", "Carb.", "Carboidrati", "glucofree://carbs")] {
                            Link(destination: URL(string: item.3)!) { VStack(spacing: 3) { Image(systemName: item.0).font(.system(size: 13, weight: .medium)); Text(item.1).font(.system(size: 8, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity).padding(.vertical, 4) }.accessibilityLabel(item.2)
                        }
                    }.foregroundStyle(entry.accent).padding(.top, 3)
                }
                if hasLinks && family == .systemMedium { Text("Diario  ·  \(entry.diaryTitle)    Carboidrati  ·  \(entry.carbs) g").font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(foreground.opacity(0.75)) }
            }
            if family == .systemLarge && (hasChart || hasLinks) { Spacer(minLength: 0) }
        }
        .padding(family == .systemSmall ? 11 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: family == .systemSmall || hasChart || hasLinks ? .topLeading : .leading)
        .glucoWidgetBackground(entry.background)
        .widgetURL(URL(string: mode == "diary" ? "glucofree://diary" : mode == "carbs" ? "glucofree://carbs" : "glucofree://overview"))
    }
}

private extension View {
    @ViewBuilder
    func glucoWidgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(color, for: .widget)
        } else {
            background(color)
        }
    }
}

private struct GlucoseSparkline: View {
    let values: [Double]
    let accent: Color
    let unit: String
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let left: CGFloat = size.width < 150 ? 27 : 34
            let right = size.width - 4
            let top: CGFloat = 7
            let bottom = size.height - 15
            let minimumReading = values.min() ?? 100
            let maximumReading = values.max() ?? 150
            let low = max(40, min(70, floor((minimumReading - 25) / 25) * 25))
            let high = min(400, max(180, ceil((maximumReading + 25) / 25) * 25))
            func y(_ value: Double) -> CGFloat { bottom - CGFloat((min(max(value, low), high) - low) / (high - low)) * (bottom - top) }
            Canvas { context, _ in
                let band = CGRect(x: left, y: y(180), width: right - left, height: y(70) - y(180))
                context.fill(Path(band), with: .color(accent.opacity(0.08)))
                let ticks = Set([high, 250.0, 200.0, 180.0, 150.0, 100.0, 70.0, low])
                    .filter { $0 >= low && $0 <= high }
                    .sorted(by: >)
                for value in ticks {
                    let yy = y(value)
                    var grid = Path(); grid.move(to: CGPoint(x: left, y: yy)); grid.addLine(to: CGPoint(x: right, y: yy))
                    context.stroke(grid, with: .color(Color.secondary.opacity(value == 180 || value == 70 ? 0.35 : 0.17)), lineWidth: 0.7)
                    let label = unit.contains("mmol") ? String(format: "%.1f", value / 18.0182) : "\(Int(value))"
                    context.draw(Text(label).font(.system(size: 7, weight: .regular)).foregroundColor(.secondary), at: CGPoint(x: left - 3, y: yy), anchor: .trailing)
                }
                let tickY = size.height - 4
                context.draw(Text("−3 h").font(.system(size: 7)).foregroundColor(.secondary), at: CGPoint(x: left, y: tickY), anchor: .leading)
                context.draw(Text("−1,5 h").font(.system(size: 7)).foregroundColor(.secondary), at: CGPoint(x: (left + right) / 2, y: tickY))
                context.draw(Text("Ora").font(.system(size: 7)).foregroundColor(.secondary), at: CGPoint(x: right, y: tickY), anchor: .trailing)
                guard values.count > 1 else { return }
                var line = Path()
                for (index, value) in values.enumerated() {
                    let point = CGPoint(x: left + (right - left) * CGFloat(index) / CGFloat(values.count - 1), y: y(value))
                    if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                var fill = line
                fill.addLine(to: CGPoint(x: right, y: bottom)); fill.addLine(to: CGPoint(x: left, y: bottom)); fill.closeSubpath()
                context.fill(fill, with: .color(accent.opacity(0.08)))
                context.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                if let last = values.last {
                    let point = CGPoint(x: right, y: y(last))
                    context.fill(Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)), with: .color(accent))
                }
            }
        }
    }
}

private extension Color {
    init(argb: Int) {
        self.init(.sRGB, red: Double((argb >> 16) & 255) / 255, green: Double((argb >> 8) & 255) / 255, blue: Double(argb & 255) / 255, opacity: Double((argb >> 24) & 255) / 255)
    }
}

private struct GlucoFreeWidget: Widget {
    let kind: String
    let mode: String
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider(mode: mode)) { entry in GlucoWidgetView(entry: entry, mode: mode) }
            .configurationDisplayName(displayName)
            .description(description)
            .supportedFamilies(families)
    }
    private var families: [WidgetFamily] {
        switch mode {
        case "glucose", "trend": [.systemSmall, .systemMedium]
        case "chart", "overview", "overview_chart": [.systemMedium, .systemLarge]
        case "diary": [.systemSmall, .systemMedium]
        default: [.systemSmall]
        }
    }
    private var displayName: String {
        switch mode { case "glucose": "Glicemia"; case "trend": "Glicemia e tendenza"; case "chart": "Glicemia con grafico"; case "diary": "Diario"; case "carbs": "Carboidrati"; case "overview": "GlucoFree completo"; default: "GlucoFree completo con grafico" }
    }
    private var description: String { "Dati aggiornati da GlucoFree; contenuti adattati alla dimensione scelta." }
}

@main
struct GlucoFreeWidgets: WidgetBundle {
    var body: some Widget {
        GlucoFreeWidget(kind: "GlucoFreeGlucose", mode: "glucose")
        GlucoFreeWidget(kind: "GlucoFreeTrend", mode: "trend")
        GlucoFreeWidget(kind: "GlucoFreeChart", mode: "chart")
        GlucoFreeWidget(kind: "GlucoFreeDiary", mode: "diary")
        GlucoFreeWidget(kind: "GlucoFreeCarbs", mode: "carbs")
        GlucoFreeWidget(kind: "GlucoFreeOverview", mode: "overview")
        GlucoFreeWidget(kind: "GlucoFreeOverviewChart", mode: "overview_chart")
    }
}

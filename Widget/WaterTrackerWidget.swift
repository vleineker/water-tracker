import WidgetKit
import SwiftUI
import AppIntents

/// Widget de desktop do Water Tracker: o cartão é um tanque que enche conforme o dia avança
/// rumo à meta, com um "+" que registra uma garrafa. Os dados vêm do arquivo que o
/// app grava (ver `WidgetSnapshot`); o widget nunca lê as preferências do app.

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = .current
    return c
}()

private func dayKey(_ date: Date) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

private func snapshot(at date: Date) -> WidgetSnapshot {
    let saved = WidgetSnapshot.read()
        ?? WidgetSnapshot(dayKey: dayKey(date), todayML: 0, bottleML: 500, goalBottles: 4)
    return saved.current(todayKey: dayKey(date))
}

struct AddBottleIntent: AppIntent {
    static var title: LocalizedStringResource = "Bebi uma garrafa"

    /// Deixa um arquivo para o app somar e já atualiza o retrato, para o tanque
    /// subir na hora mesmo se o app demorar a responder.
    func perform() async throws -> some IntentResult {
        let now = snapshot(at: Date())
        try? FileManager.default.createDirectory(at: WidgetSnapshot.inbox, withIntermediateDirectories: true)
        let tap = WidgetSnapshot.inbox.appendingPathComponent(
            WidgetSnapshot.tapFileName(dayKey: now.dayKey, id: UUID().uuidString))
        try Data().write(to: tap)
        now.addingBottle().write()
        return .result()
    }
}

struct TankEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct TankProvider: TimelineProvider {
    func placeholder(in context: Context) -> TankEntry {
        TankEntry(date: Date(), snapshot: WidgetSnapshot(dayKey: "", todayML: 1000, bottleML: 500, goalBottles: 4))
    }

    func getSnapshot(in context: Context, completion: @escaping (TankEntry) -> Void) {
        completion(TankEntry(date: Date(), snapshot: snapshot(at: Date())))
    }

    /// Agora e a virada do dia, quando o tanque esvazia sozinho.
    func getTimeline(in context: Context, completion: @escaping (Timeline<TankEntry>) -> Void) {
        let now = Date()
        var entries = [TankEntry(date: now, snapshot: snapshot(at: now))]
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) {
            entries.append(TankEntry(date: midnight, snapshot: snapshot(at: midnight)))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Água até `level` (0 = vazio, 1 = cheio), com a superfície em onda.
struct Water: Shape {
    var level: Double
    var phase: Double

    func path(in rect: CGRect) -> Path {
        let amplitude = level <= 0 || level >= 1 ? 0 : rect.height * 0.03
        let surface = rect.maxY - rect.height * level
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for x in stride(from: rect.minX, through: rect.maxX, by: 2) {
            let angle = (x - rect.minX) / rect.width * 4 * .pi + phase
            path.addLine(to: CGPoint(x: x, y: surface + sin(angle) * amplitude))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct TankView: View {
    let snapshot: WidgetSnapshot

    /// Com outra janela em foco, o macOS esmaece os widgets do desktop: descarta o
    /// fundo do cartão e reduz as cores a tons de claro. Por isso a água fica no
    /// conteúdo (e não no fundo) e, nesse modo, usa branco translúcido no lugar do azul.
    @Environment(\.widgetRenderingMode) private var renderingMode

    /// Azul da marca (`azul` do design system do vleineker.com), igual nos dois temas.
    private static let blue = Color(red: 0x1d / 255, green: 0x69 / 255, blue: 0xb5 / 255)

    private var faded: Bool { renderingMode != .fullColor }

    private var liters: String {
        (Double(snapshot.todayML) / 1000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "pt_BR"))) + " L"
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Water(level: snapshot.progress, phase: .pi)
                .fill(faded ? Color.white.opacity(0.12) : Self.blue.opacity(0.55))
            Water(level: snapshot.progress, phase: 0)
                .fill(faded ? Color.white.opacity(0.22) : Self.blue)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int((snapshot.progress * 100).rounded()))%")
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(snapshot.bottles) de \(snapshot.goalBottles) garrafas")
                    .font(.caption)
                    // 92% de branco: 5,0:1 sobre o azul da água (70% ficava em 3,6:1).
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text(liters)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
            }
            .monospacedDigit()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)

            Button(intent: AddBottleIntent()) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(faded ? Color.white : Self.blue)
                    .frame(width: 36, height: 36)
                    .background(faded ? Color.white.opacity(0.25) : Color.white, in: Circle())
            }
            .buttonStyle(.plain)
            .padding(14)
        }
        .containerBackground(for: .widget) {
            // `surface` escuro do design system: #191b20.
            Color(red: 0x19 / 255, green: 0x1b / 255, blue: 0x20 / 255)
        }
    }
}

@main
struct WaterTrackerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.vleineker.gota.tank", provider: TankProvider()) { entry in
            TankView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Water Tracker")
        .description("Água de hoje rumo à meta. Um toque registra uma garrafa.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

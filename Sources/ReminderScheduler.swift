import Foundation
import AppKit
import UserNotifications

/// Entrega ao sistema os lembretes calculados pelo núcleo (`HydrationLog.upcomingReminders`).
///
/// Não há timer no app: cada lembrete vira um `UNNotificationRequest` com gatilho de
/// horário, então o macOS entrega mesmo com o app parado em App Nap. A lista é refeita
/// a cada garrafa somada ou removida, ajuste, virada do dia, volta do sono, mudança de
/// relógio ou fuso, e "Lembrar em 15 min".
///
/// Com o estilo Ilha nos Ajustes, nada vai para o sistema: o primeiro horário da
/// mesma lista arma o timer da `ReminderIsland`, refeito a cada recálculo.
@MainActor
final class ReminderScheduler {
    static let shared = ReminderScheduler()

    /// Quantos lembretes ficam agendados de uma vez (o macOS aceita até 64 por app).
    private static let maxPending = 24
    private static let idPrefix = "gota.reminder."

    private enum Key {
        static let lastReminderAt = "gota.reminder.lastDeliveredAt"
        static let lastDrinkAt = "gota.reminder.lastDrinkAt"
        static let snoozedUntil = "gota.reminder.snoozedUntil"
        static let scheduled = "gota.reminder.scheduled"
        static let debugGap = "gota.debugIntervalSeconds"
        /// Dia (`yyyy-MM-dd`) em que a ilha já mostrou a meta batida.
        static let islandGoalDay = "gota.island.goalShownDay"
    }

    private let defaults = UserDefaults.standard
    /// Último total visto (dia, tamanho da garrafa, ml) para perceber uma garrafa somada.
    private var lastSeen: (day: String, bottleML: Int, ml: Int)?
    private var observing = false

    private init() {}

    func start() {
        if !observing {
            observing = true
            let names: [(NotificationCenter, Notification.Name)] = [
                (NotificationCenter.default, .NSCalendarDayChanged),
                (NotificationCenter.default, .NSSystemClockDidChange),
                (NotificationCenter.default, .NSSystemTimeZoneDidChange),
                (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
                // A ilha depende de um timer do app: reconfere ao acender a tela e ao
                // voltar para a sessão, caso o timer tenha atrasado.
                (NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidWakeNotification),
                (NSWorkspace.shared.notificationCenter, NSWorkspace.sessionDidBecomeActiveNotification),
            ]
            for (center, name) in names {
                center.addObserver(forName: name, object: nil, queue: .main) { _ in
                    Task { @MainActor in ReminderScheduler.shared.recompute() }
                }
            }
        }
        recompute()
    }

    /// Recalcula e substitui todos os lembretes pendentes no sistema.
    func recompute() {
        let store = HydrationStore.shared
        store.refreshDay()
        let now = Date()
        let log = store.log
        let drank = noteDrinkIfAny(log, now: now)
        noteDeliveredScheduled(before: now)

        // Nada toca antes de 1 s: é o menor gatilho do sistema, e o horário guardado
        // precisa ser o real para um recálculo logo em seguida não contar como entregue.
        let times = log.upcomingReminders(
            after: now,
            lastReminderAt: date(Key.lastReminderAt),
            lastDrinkAt: date(Key.lastDrinkAt),
            snoozedUntil: date(Key.snoozedUntil),
            minimumGap: minimumGap(log.settings),
            limit: Self.maxPending
        ).map { max($0, now.addingTimeInterval(1)) }

        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        if log.settings.reminderStyle == .island {
            recomputeIsland(log: log, now: now, drank: drank, next: times.first)
            return
        }
        ReminderIsland.shared.stop()
        for (index, fireDate) in times.enumerated() {
            let request = UNNotificationRequest(
                identifier: Self.idPrefix + String(index),
                content: NotificationManager.reminderContent(bottles: bottles(in: log, on: fireDate), goal: log.settings.goalBottles),
                trigger: Self.trigger(for: fireDate, now: now)
            )
            center.add(request) { error in
                if let error { NSLog("Water Tracker: falha ao agendar lembrete: \(error.localizedDescription)") }
            }
        }
        defaults.set(times.map(\.timeIntervalSince1970), forKey: Key.scheduled)
        NSLog("Water Tracker: \(times.count) lembrete(s) agendado(s); próximo: \(times.first.map { "\($0)" } ?? "nenhum")")
    }

    /// "Lembrar em 15 min": vale no lugar do espaço mínimo, só se o dia seguir atrasado.
    func snooze(minutes: Int) {
        let now = Date()
        noteDelivered(at: now)
        defaults.set(now.addingTimeInterval(TimeInterval(minutes * 60)), forKey: Key.snoozedUntil)
        recompute()
    }

    /// Registra um lembrete que o Vitor viu (tocou no aviso ou em uma ação).
    func noteDelivered(at deliveredAt: Date) {
        if deliveredAt > (date(Key.lastReminderAt) ?? .distantPast) {
            defaults.set(deliveredAt, forKey: Key.lastReminderAt)
        }
    }

    // MARK: - Ilha

    /// Com a ilha, o lembrete só conta como entregue quando aparece de verdade, então
    /// a lista de agendados fica vazia (`noteDeliveredScheduled` não tem o que marcar).
    private func recomputeIsland(log: HydrationLog, now: Date, drank: Bool, next: Date?) {
        defaults.set([Double](), forKey: Key.scheduled)
        let island = ReminderIsland.shared
        island.update(bottles: log.todayBottles, goal: log.settings.goalBottles, progress: log.progress)

        if drank || !isBehind(log, now: now) {
            island.resolveReminder()
        }
        if drank {
            if log.metGoalToday, defaults.string(forKey: Key.islandGoalDay) != log.todayKey {
                defaults.set(log.todayKey, forKey: Key.islandGoalDay)
                island.showGoal()
            } else {
                island.showConfirmation()
            }
        }

        island.arm(at: next) {
            ReminderScheduler.shared.islandFired()
        }
        NSLog("Water Tracker: ilha armada; próximo: \(next.map { "\($0)" } ?? "nenhum")")
    }

    /// O timer da ilha chegou ao horário: mostra o lembrete, marca como entregue e
    /// recalcula (o próximo espera o espaço mínimo a partir de agora).
    private func islandFired() {
        let store = HydrationStore.shared
        store.refreshDay()
        guard store.log.settings.reminderStyle == .island else { return }
        noteDelivered(at: Date())
        ReminderIsland.shared.showReminder()
        recompute()
    }

    /// O dia está atrás do ritmo agora, dentro da janela ativa. Usa as mesmas regras
    /// do núcleo (`activeWindow`, `paceCrossing`), sem mudá-las.
    private func isBehind(_ log: HydrationLog, now: Date) -> Bool {
        guard let window = log.activeWindow(on: now), now >= window.start, now < window.end,
              let crossing = log.paceCrossing(on: now) else { return false }
        return crossing <= now
    }

    // MARK: - Privado

    /// O app não roda na hora da entrega, então o último lembrete agendado cujo
    /// horário já passou conta como entregue. Guardado em disco, sobrevive a reinício.
    private func noteDeliveredScheduled(before now: Date) {
        let scheduled = (defaults.array(forKey: Key.scheduled) as? [Double] ?? [])
            .map(Date.init(timeIntervalSince1970:))
        if let fired = scheduled.filter({ $0 <= now }).max() {
            noteDelivered(at: fired)
        }
    }

    /// Devolve `true` quando o total do dia subiu desde o último recálculo, venha a
    /// garrafa do painel, da notificação, da ilha, do Garmin ou do iPhone.
    @discardableResult
    private func noteDrinkIfAny(_ log: HydrationLog, now: Date) -> Bool {
        let current = (day: log.todayKey, bottleML: log.settings.bottleML, ml: log.todayML)
        var drank = false
        if let lastSeen, lastSeen.day == current.day, lastSeen.bottleML == current.bottleML,
           current.ml > lastSeen.ml {
            defaults.set(now, forKey: Key.lastDrinkAt)
            drank = true
        }
        lastSeen = current
        return drank
    }

    private func minimumGap(_ settings: Settings) -> TimeInterval {
        let debug = defaults.integer(forKey: Key.debugGap)
        return TimeInterval(debug > 0 ? debug : settings.intervalMin * 60)
    }

    private func bottles(in log: HydrationLog, on date: Date) -> Int {
        guard log.settings.bottleML > 0 else { return 0 }
        let ml = log.mlByDay[HydrationLog.dayKey(for: date, calendar: log.calendar)] ?? 0
        return ml / log.settings.bottleML
    }

    private func date(_ key: String) -> Date? {
        defaults.object(forKey: key) as? Date
    }

    /// Horário de parede para datas futuras; para "agora" (atrasado e sem espaço a
    /// esperar), um intervalo curto, porque um gatilho de calendário no passado não toca.
    private static func trigger(for fireDate: Date, now: Date) -> UNNotificationTrigger {
        let interval = fireDate.timeIntervalSince(now)
        if interval < 60 {
            return UNTimeIntervalNotificationTrigger(timeInterval: max(1, interval), repeats: false)
        }
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: fireDate
        )
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }
}

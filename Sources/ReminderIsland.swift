import AppKit
import SwiftUI

/// Onde a ilha fica: presa ao notch na tela que tem um, ou como pílula flutuante
/// logo abaixo da barra de menus na tela principal.
struct IslandGeometry: Equatable {
    var screenFrame: NSRect
    /// Centro horizontal da ilha, em coordenadas globais.
    var centerX: CGFloat
    /// Topo da janela da ilha, em coordenadas globais.
    var topY: CGFloat
    /// Largura e altura do notch; zero em tela sem notch.
    var notchWidth: CGFloat
    var notchHeight: CGFloat

    var attached: Bool { notchHeight > 0 }

    static let fallback = IslandGeometry(
        screenFrame: .zero, centerX: 0, topY: 0, notchWidth: 0, notchHeight: 0
    )

    /// Prefere a tela com notch (a embutida, mesmo com monitor externo ligado); sem
    /// ela, a tela da barra de menus (`screens.first`).
    @MainActor
    static func current() -> IslandGeometry? {
        let screens = NSScreen.screens
        guard let screen = screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? screens.first else {
            return nil
        }
        let frame = screen.frame
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let notchMinX = frame.minX + left.width
            let notchWidth = frame.width - left.width - right.width
            return IslandGeometry(
                screenFrame: frame, centerX: notchMinX + notchWidth / 2, topY: frame.maxY,
                notchWidth: notchWidth, notchHeight: screen.safeAreaInsets.top
            )
        }
        // Barra de menus escondida automaticamente: visibleFrame vai até o topo.
        let menuBar = max(0, frame.maxY - screen.visibleFrame.maxY)
        return IslandGeometry(
            screenFrame: frame, centerX: frame.midX, topY: frame.maxY - menuBar - 6,
            notchWidth: 0, notchHeight: 0
        )
    }

    /// Altura da faixa de cima: a do notch, ou 32 na pílula flutuante.
    var bandHeight: CGFloat { attached ? notchHeight : IslandStyle.floatingBand }

    /// Orelhas côncavas que ligam a ilha à borda da tela. Só presa ao notch, e zero
    /// quando escondida, para crescer de dentro do notch.
    func ear(for mode: IslandMode) -> CGFloat {
        guard attached else { return 0 }
        switch mode {
        case .hidden: return 0
        case .compact, .confirmation: return IslandStyle.earCompact
        case .reminder, .goal: return IslandStyle.earExpanded
        }
    }

    /// Tamanho do corpo preto em cada estado, sem as orelhas. Escondida e presa ao
    /// notch, ela tem o tamanho do próprio notch.
    func shapeSize(for mode: IslandMode) -> CGSize {
        switch mode {
        case .hidden:
            return attached
                ? CGSize(width: notchWidth, height: notchHeight)
                : CGSize(width: IslandStyle.floatingCompactWidth, height: bandHeight)
        case .compact:
            return CGSize(
                width: attached ? notchWidth + 2 * IslandStyle.compactSide : IslandStyle.floatingCompactWidth,
                height: bandHeight
            )
        case .confirmation:
            return CGSize(
                width: attached ? notchWidth + 2 * IslandStyle.confirmationSide : IslandStyle.floatingConfirmationWidth,
                height: bandHeight
            )
        case .reminder:
            return CGSize(width: IslandStyle.reminderWidth, height: bandHeight + IslandStyle.reminderBody)
        case .goal:
            return CGSize(width: IslandStyle.goalWidth, height: bandHeight + IslandStyle.goalBody)
        }
    }

    /// Janela da ilha: o corpo mais as orelhas dos dois lados.
    func windowFrame(for mode: IslandMode) -> NSRect {
        let size = shapeSize(for: mode)
        let width = size.width + 2 * ear(for: mode)
        return NSRect(x: centerX - width / 2, y: topY - size.height, width: width, height: size.height)
    }
}

/// Painel sem borda que não ativa o app: o clique num botão da ilha não tira o
/// foco do app em uso. Fica acima de tudo, em todos os Spaces e em tela cheia.
final class IslandPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Aceita o primeiro clique (o app nunca está ativo) e avisa quando o mouse entra
/// ou sai, mesmo com o app em segundo plano.
final class IslandHostingView: NSHostingView<ReminderIslandView> {
    var onHover: (Bool) -> Void = { _ in }
    private var trackingArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHover(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover(false)
    }
}

/// A ilha: segundo estilo de lembrete, no lugar da notificação do sistema.
///
/// Não decide quando lembrar. O `ReminderScheduler` passa a ela o primeiro horário
/// de `upcomingReminders` a cada recálculo (`arm`) e diz o que mostrar.
@MainActor
final class ReminderIsland {
    static let shared = ReminderIsland()

    /// Quanto tempo o lembrete fica expandido antes de encolher.
    private static let reminderSeconds: Double = 8
    private static let confirmationSeconds: Double = 2
    private static let goalSeconds: Double = 3
    /// Antes do disparo, o app pede ao macOS para não atrasar o timer (App Nap).
    private static let activityLead: TimeInterval = 120
    /// Tempo da animação de mola; a janela só encolhe depois dela.
    private static let settleSeconds: Double = 0.45

    let model = IslandModel()
    private var panel: IslandPanel?
    private var hostingView: IslandHostingView?

    private var fireTimer: Timer?
    private var leadTimer: Timer?
    private var fireDate: Date?
    private var onFire: () -> Void = {}
    private var activity: NSObjectProtocol?

    /// Um lembrete apareceu e ainda não foi resolvido (garrafa, adiar ou fim do atraso):
    /// a ilha descansa na forma compacta em vez de sumir.
    private var reminderPending = false
    private var modeWork: DispatchWorkItem?
    private var frameWork: DispatchWorkItem?

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in ReminderIsland.shared.reposition() }
        }
    }

    // MARK: - Agenda

    /// Troca o timer pelo horário novo (`nil` desarma). Chamado a cada recálculo.
    func arm(at date: Date?, onFire: @escaping () -> Void) {
        disarm()
        guard let date else { return }
        fireDate = date
        self.onFire = onFire
        if date.timeIntervalSinceNow > Self.activityLead {
            leadTimer = Self.timer(at: date.addingTimeInterval(-Self.activityLead)) {
                ReminderIsland.shared.beginActivity()
            }
        } else {
            beginActivity()
        }
        fireTimer = Self.timer(at: date) {
            ReminderIsland.shared.fire()
        }
    }

    /// Estilo trocado para notificação: some tudo.
    func stop() {
        disarm()
        reminderPending = false
        setMode(.hidden)
    }

    // MARK: - O que mostrar

    func update(log: HydrationLog) {
        model.bottles = log.todayBottles
        model.goal = log.settings.goalBottles
        model.progress = log.progress
        model.todayML = log.todayML
        model.goalML = log.goalML
    }

    /// Lembrete atrasado: expande e, depois de uns 8 s, encolhe para a compacta.
    /// `counts` falso é o "Testar lembrete": encolhe até sumir.
    func showReminder(counts: Bool = true) {
        if counts { reminderPending = true }
        setMode(.reminder)
        collapse(.reminder, after: Self.reminderSeconds)
    }

    func showConfirmation() {
        setMode(.confirmation)
        collapse(.confirmation, after: Self.confirmationSeconds)
    }

    func showGoal() {
        setMode(.goal)
        collapse(.goal, after: Self.goalSeconds)
    }

    /// O lembrete deixou de valer (bebeu, adiou ou o dia saiu do atraso).
    func resolveReminder() {
        reminderPending = false
        if model.mode == .compact || model.mode == .reminder {
            setMode(.hidden)
        }
    }

    // MARK: - Privado

    private var restingMode: IslandMode { reminderPending ? .compact : .hidden }

    private func fire() {
        let delay = fireDate.map { Date().timeIntervalSince($0) } ?? 0
        NSLog("Water Tracker: ilha disparou com \(Int(delay.rounded())) s de atraso")
        let action = onFire
        disarm()
        action()
    }

    private func disarm() {
        fireTimer?.invalidate()
        leadTimer?.invalidate()
        fireTimer = nil
        leadTimer = nil
        fireDate = nil
        endActivity()
    }

    private func beginActivity() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Lembrete de água na hora certa"
        )
    }

    private func endActivity() {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private static func timer(at date: Date, _ block: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(fire: date, interval: 0, repeats: false) { _ in
            Task { @MainActor in block() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    /// Lê a posição real do cursor, não o último entrou/saiu: o painel pode surgir
    /// debaixo de um cursor parado, sem evento nenhum.
    private var mouseInside: Bool {
        model.geometry.windowFrame(for: model.mode).contains(NSEvent.mouseLocation)
    }

    /// Volta ao repouso depois de `seconds`, se ainda estiver em `mode`. O estado vem
    /// por parâmetro porque, na entrada, `model.mode` só muda no ciclo seguinte.
    private func collapse(_ mode: IslandMode, after seconds: Double) {
        modeWork = later(seconds, cancelling: modeWork) { [weak self] in
            guard let self, self.model.mode == mode else { return }
            // Com o mouse em cima, o lembrete espera ele sair.
            if mode == .reminder && self.mouseInside { return }
            self.setMode(self.restingMode)
        }
    }

    private func hoverChanged(_ inside: Bool) {
        if inside, model.mode == .compact {
            setMode(.reminder)
        } else if !inside, model.mode == .reminder {
            collapse(.reminder, after: 1.5)
        }
    }

    private func later(_ seconds: Double, cancelling previous: DispatchWorkItem?,
                       _ block: @escaping @MainActor () -> Void) -> DispatchWorkItem {
        previous?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { block() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        return work
    }

    private func reposition() {
        guard let panel, panel.isVisible else { return }
        setMode(model.mode)
    }

    private func ensurePanel() -> IslandPanel {
        if let panel { return panel }
        let panel = IslandPanel()
        let hosting = IslandHostingView(rootView: ReminderIslandView(model: model))
        hosting.sizingOptions = []
        hosting.onHover = { inside in
            Task { @MainActor in ReminderIsland.shared.hoverChanged(inside) }
        }
        panel.contentView = hosting
        self.panel = panel
        self.hostingView = hosting
        model.onDrink = {
            HydrationStore.shared.add(1)
        }
        model.onSnooze = {
            ReminderIsland.shared.resolveReminder()
            ReminderScheduler.shared.snooze(minutes: 15)
        }
        return panel
    }

    /// Troca o estado com animação. A janela cresce na hora (união do tamanho velho
    /// com o novo) e só encolhe depois da mola, para a animação não ser cortada e a
    /// janela parada não cobrir a barra de menus além da forma.
    private func setMode(_ mode: IslandMode) {
        modeWork?.cancel()
        frameWork?.cancel()

        if mode == .hidden {
            guard let panel, panel.isVisible else {
                model.mode = .hidden
                return
            }
            model.mode = .hidden
            frameWork = later(Self.settleSeconds, cancelling: nil) { [weak self] in
                guard let self, self.model.mode == .hidden else { return }
                panel.orderOut(nil)
            }
            return
        }

        guard let geometry = IslandGeometry.current() else { return }
        let panel = ensurePanel()
        let target = geometry.windowFrame(for: mode)

        if panel.isVisible && model.geometry == geometry {
            panel.setFrame(panel.frame.union(target), display: true)
            model.mode = mode
        } else {
            // Entrada: desenha primeiro o estado escondido (o próprio notch) e só no
            // ciclo seguinte troca, para a mola ter de onde partir.
            model.geometry = geometry
            model.mode = .hidden
            panel.setFrame(target.union(geometry.windowFrame(for: .hidden)), display: true)
            panel.orderFrontRegardless()
            DispatchQueue.main.async { [weak self] in
                self?.model.mode = mode
            }
        }

        frameWork = later(Self.settleSeconds, cancelling: nil) { [weak self] in
            guard let self, self.model.mode == mode else { return }
            panel.setFrame(target, display: true)
        }
    }
}

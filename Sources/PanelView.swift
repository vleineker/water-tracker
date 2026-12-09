import SwiftUI
import AppKit

/// Estado de UI só do painel (engrenagem de Ajustes). `@State` não compila nesta
/// toolchain sem Xcode — espelha o padrão de `LoginItemUIState`.
@MainActor
@Observable
final class PanelUIState {
    static let shared = PanelUIState()
    var settingsExpanded = false
    var confirmingRemove = false
    private init() {}
}

extension Color {
    /// Acento único do painel: o destaque do design system do vleineker.com, `#1d69b5`
    /// no claro e `#8ccfff` no escuro. É fixo porque `Color.accentColor` segue o acento
    /// do macOS e com "Grafite" deixava o "+1 garrafa" e a barra cinzas.
    static let waterTrackerAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0x8c / 255, green: 0xcf / 255, blue: 1, alpha: 1)
            : NSColor(srgbRed: 0x1d / 255, green: 0x69 / 255, blue: 0xb5 / 255, alpha: 1)
    })

    /// Rótulo sobre o botão cheio no acento: branco no claro (5,6:1) e preto no escuro,
    /// onde branco sobre `#8ccfff` ficaria em 1,7:1.
    static let waterTrackerOnAccent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .black : .white
    })
}

struct PanelView: View {
    @Bindable var store = HydrationStore.shared
    @Bindable private var loginState = LoginItemUIState.shared
    @Bindable private var uiState = PanelUIState.shared
    @Bindable private var updater = UpdateChecker.shared
    @Bindable private var garmin = GarminSyncer.shared

    private var goalMet: Bool { store.log.metGoalToday }

    private var progress: Double { store.log.progress }

    private var todayBottles: Int { store.log.todayBottles }

    private var litersLabel: String {
        let log = store.log
        let drankL = Double(log.todayML) / 1000.0
        let goalL = Double(log.goalML) / 1000.0
        return String(format: "%.1f L de %.1f L", drankL, goalL).replacingOccurrences(of: ".", with: ",")
    }

    private var streakLabel: String {
        let streak = store.log.streak
        return streak == 1 ? "1 dia" : "\(streak) dias"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            progressBar
            litersAndStreak
            actions
            Divider()
            if uiState.settingsExpanded {
                settings
                Divider()
            }
            if store.settings.garminEnabled, let problem = garmin.problem {
                garminRow(problem)
            }
            footer
            // Molde comum dos apps vleineker: o aviso de versão fica logo acima do
            // crédito, e o crédito é a última linha do app.
            VStack(alignment: .leading, spacing: 2) {
                if let release = updater.available {
                    updateRow(release)
                }
                credit
            }
        }
        .monospacedDigit()
        .padding(.top, 12)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .frame(width: 250)
        .tint(.waterTrackerAccent)
        .onAppear {
            NotificationManager.shared.refreshStatus()
            updater.checkIfDue()
            HydrationStore.shared.importPhoneInbox()
            GarminSyncer.shared.sync(.panelOpened)
        }
        .onDisappear {
            uiState.settingsExpanded = false
            uiState.confirmingRemove = false
        }
    }

    // MARK: - [1] Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            // PENDENTE: trocar pelo logo do app (design/logo.svg, 20 pt de altura, claro e
            // escuro) junto com a troca de nome para Water Tracker.
            Text("Water Tracker").font(.headline).foregroundStyle(.primary)
            if store.settings.reminderStyle == .notification,
               NotificationManager.shared.authorizationDenied {
                Image(systemName: "bell.slash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Lembretes desativados")
            }
            Spacer()
            HStack(spacing: 5) {
                if goalMet {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(Color.waterTrackerAccent)
                }
                countText
            }
        }
    }

    private var countText: some View {
        (Text("\(todayBottles)").fontWeight(.semibold).foregroundStyle(.primary)
         + Text(" de \(store.settings.goalBottles) garrafas").foregroundStyle(.secondary))
            .font(.body)
    }

    // MARK: - [2] Barra de progresso

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(Color.waterTrackerAccent)
                    .frame(width: geo.size.width * progress)
            }
        }
        .frame(height: 4)
        .animation(.easeOut(duration: 0.2), value: todayBottles)
    }

    // MARK: - [3] Litros · Streak

    private var litersAndStreak: some View {
        HStack(spacing: 6) {
            Text(litersLabel).font(.caption).foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 3) {
                ForEach(store.log.last7Days) { day in
                    streakDot(day)
                }
            }
            Text(streakLabel).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(store.log.streak) dias seguidos com meta batida")
        .animation(.easeOut(duration: 0.2), value: todayBottles)
    }

    @ViewBuilder
    private func streakDot(_ day: StreakDay) -> some View {
        if day.met {
            Circle().fill(Color.waterTrackerAccent).frame(width: 5, height: 5)
        } else if day.isToday {
            Circle().strokeBorder(Color.waterTrackerAccent, lineWidth: 1).frame(width: 5, height: 5)
        } else {
            Circle().fill(.quaternary).frame(width: 5, height: 5)
        }
    }

    // MARK: - [4] Ações

    @ViewBuilder
    private var actions: some View {
        if uiState.confirmingRemove {
            removeConfirmation
        } else {
            HStack {
                Group {
                    if goalMet {
                        Button("+1 garrafa") { withAnimation(.easeOut(duration: 0.2)) { store.add(1) } }
                            .buttonStyle(.bordered)
                    } else {
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) { store.add(1) }
                        } label: {
                            Text("+1 garrafa").foregroundStyle(Color.waterTrackerOnAccent)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .controlSize(.regular)
                Spacer()
                if todayBottles > 0 {
                    Button("−1") { uiState.confirmingRemove = true }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .controlSize(.regular)
                        .padding(.trailing, -6)
                }
            }
        }
    }

    private var removeConfirmation: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Remove uma garrafa de hoje.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("Cancelar") { uiState.confirmingRemove = false }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Remover") {
                    withAnimation(.easeOut(duration: 0.2)) { store.add(-1) }
                    uiState.confirmingRemove = false
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.regular)
        }
    }

    // MARK: - [6] Ajustes (expandido)

    private var loginToggleBinding: Binding<Bool> {
        Binding(
            get: { loginState.enabled },
            set: { newValue in loginState.setEnabled(newValue) }
        )
    }

    private var garminToggleBinding: Binding<Bool> {
        Binding(
            get: { store.settings.garminEnabled },
            set: { newValue in
                if !newValue { GarminSyncer.shared.reset() }
                store.binding(\.garminEnabled).wrappedValue = newValue
            }
        )
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ajustes")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            settingsRow("Garrafa", value: "\(store.settings.bottleML) ml") {
                Stepper("", value: store.binding(\.bottleML), in: 100...3000, step: 50)
                    .labelsHidden()
                    .controlSize(.small)
            }
            settingsRow("Meta", value: "\(store.settings.goalBottles) garrafas") {
                Stepper("", value: store.binding(\.goalBottles), in: 1...20)
                    .labelsHidden()
                    .controlSize(.small)
            }
            settingsRow("Espaço mínimo", value: "\(store.settings.intervalMin) min") {
                Stepper("", value: store.binding(\.intervalMin), in: 15...240, step: 15)
                    .labelsHidden()
                    .controlSize(.small)
            }
            settingsRow("Início", value: String(format: "%02d:00", store.settings.startHour)) {
                Stepper("", value: store.binding(\.startHour), in: 0...23)
                    .labelsHidden()
                    .controlSize(.small)
            }
            settingsRow("Fim", value: String(format: "%02d:00", store.settings.endHour)) {
                Stepper("", value: store.binding(\.endHour), in: 0...23)
                    .labelsHidden()
                    .controlSize(.small)
            }

            HStack(spacing: 8) {
                Text("Lembrete").font(.body).foregroundStyle(.primary)
                Spacer()
                Picker("Lembrete", selection: store.binding(\.reminderStyle)) {
                    Text("Notificação").tag(ReminderStyle.notification)
                    Text("Ilha").tag(ReminderStyle.island)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            }
            .frame(height: 20)

            Toggle("Abrir ao iniciar sessão", isOn: loginToggleBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .frame(height: 20)
            Toggle("Garmin", isOn: garminToggleBinding)
                .toggleStyle(.switch)
                .controlSize(.small)
                .frame(height: 20)
                .help("Envia cada garrafa ao Garmin Connect e lê de lá o total de hoje")
            if loginState.needsApproval {
                Button("Aprovar nos Ajustes") {
                    LoginItemManager.openSettings()
                }
                .buttonStyle(.link)
            }
            if let error = loginState.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
            }

            Spacer().frame(height: 2)

            Button("Testar lembrete") {
                if store.settings.reminderStyle == .island {
                    let log = store.log
                    ReminderIsland.shared.update(
                        bottles: log.todayBottles, goal: log.settings.goalBottles, progress: log.progress
                    )
                    ReminderIsland.shared.showReminder(counts: false)
                } else {
                    NotificationManager.shared.postReminder()
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
        }
    }

    private func settingsRow<Content: View>(
        _ label: String, value: String, @ViewBuilder stepper: () -> Content
    ) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.body).foregroundStyle(.primary)
            Spacer()
            Text(value).font(.body).foregroundStyle(.secondary)
            stepper()
        }
        .frame(height: 20)
    }

    // MARK: - Nova versão (só quando a release do GitHub é mais nova)

    private func updateRow(_ release: UpdateChecker.Release) -> some View {
        Button {
            NSWorkspace.shared.open(release.url)
        } label: {
            Text("Nova versão \(release.version) disponível")
                .font(.caption)
                .foregroundStyle(Color.waterTrackerAccent)
        }
        .buttonStyle(.borderless)
        .help("Abre a página da versão nova")
    }

    // MARK: - Garmin (só com o interruptor ligado e depois de um erro)

    private func garminRow(_ problem: GarminProblem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                    .foregroundStyle(.secondary)
                Text(garminLine(problem)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if problem == .sessionMissing {
                Text(GarminHelper.loginCommand)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Copiar comando") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(GarminHelper.loginCommand, forType: .string)
                }
                .buttonStyle(.link)
            }
        }
        .font(.caption)
    }

    private func garminLine(_ problem: GarminProblem) -> String {
        let pending = store.garminQueue.count
        guard pending > 0 else { return problem.message }
        return problem.message + (pending == 1 ? " 1 registro na fila." : " \(pending) registros na fila.")
    }

    // MARK: - Crédito (última linha do app, igual nos apps vleineker)

    private var credit: some View {
        Button {
            NSWorkspace.shared.open(URL(string: "https://vleineker.com")!)
        } label: {
            Text("um app vleineker").font(.caption).foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .help("Abre vleineker.com")
    }

    // MARK: - [6] Rodapé

    private var footer: some View {
        HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { uiState.settingsExpanded.toggle() }
            } label: {
                Image(systemName: "gearshape")
                    .imageScale(.medium)
                    .frame(width: 20, height: 20)
                    .foregroundStyle(uiState.settingsExpanded ? .primary : .secondary)
                    .background(
                        uiState.settingsExpanded ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: 5)
                    )
            }
            .buttonStyle(.borderless)
            .padding(.leading, -4)
            Spacer()
            Button("Sair") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .keyboardShortcut("q")
            .padding(.trailing, -6)
        }
    }
}

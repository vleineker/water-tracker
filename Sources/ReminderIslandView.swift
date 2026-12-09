import SwiftUI
import AppKit

/// O que a ilha mostra. `compact` é o estado de repouso enquanto um lembrete segue
/// pendente; os outros três aparecem expandidos.
enum IslandMode: Equatable {
    case hidden
    case compact
    case reminder
    case confirmation
    case goal
}

/// Estado observado pela tela da ilha. `@State` não compila nesta toolchain sem
/// Xcode, então tudo que a tela lê mora aqui (mesmo padrão do `PanelUIState`).
@MainActor
@Observable
final class IslandModel {
    var mode: IslandMode = .hidden
    var geometry = IslandGeometry.fallback
    var bottles = 0
    var goal = 4
    var progress: Double = 0
    @ObservationIgnored var onDrink: () -> Void = {}
    @ObservationIgnored var onSnooze: () -> Void = {}
}

/// Medidas e cores da ilha. O fundo é sempre preto, então o acento é o `#8ccfff`
/// fixo, sem seguir o tema claro do macOS.
enum IslandStyle {
    static let accent = Color(.sRGB, red: 0x8c / 255, green: 0xcf / 255, blue: 1, opacity: 1)
    static let onAccent = Color.black
    static let bubble = Color(.sRGB, red: 0xe8 / 255, green: 0x62 / 255, blue: 0x2a / 255, opacity: 1)
    static let secondary = Color(white: 0.62)

    static let padding: CGFloat = 14
    /// Raio dos cantos da ilha expandida. Exceção ao teto de 8 px do design system,
    /// como a pílula compacta (raio = altura ÷ 2).
    static let expandedRadius: CGFloat = 24
    /// Raio de dentro = raio de fora − padding.
    static let innerRadius: CGFloat = expandedRadius - padding

    static let expandedWidth: CGFloat = 340
    static let reminderHeight: CGFloat = 122
    static let shortHeight: CGFloat = 58
    /// Largura de cada lado do notch na forma compacta.
    static let compactSide: CGFloat = 42
    /// Forma compacta sem notch: pílula flutuante.
    static let pillSize = CGSize(width: 92, height: 28)

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)
}

struct ReminderIslandView: View {
    let model: IslandModel

    var body: some View {
        let size = model.geometry.shapeSize(for: model.mode)
        let shape = islandShape(height: size.height)
        content
            .frame(width: size.width, height: size.height)
            .background(shape.fill(Color.black))
            .clipShape(shape)
            .opacity(model.mode == .hidden && !model.geometry.attached ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .monospacedDigit()
            .animation(IslandStyle.spring, value: model.mode)
            .animation(.easeOut(duration: 0.2), value: model.bottles)
    }

    /// Presa ao notch: topo reto, colado na borda da tela. Flutuante: cantos todos
    /// arredondados. Compacta é pílula (raio = altura ÷ 2); expandida usa o raio fixo.
    private func islandShape(height: CGFloat) -> UnevenRoundedRectangle {
        let expanded = model.mode != .compact && model.mode != .hidden
        let radius = expanded ? IslandStyle.expandedRadius : height / 2
        let top: CGFloat = model.geometry.attached ? 0 : radius
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: radius,
            bottomTrailingRadius: radius, topTrailingRadius: top,
            style: .continuous
        )
    }

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .hidden:
            Color.clear
        case .compact:
            compact.transition(.opacity)
        case .reminder:
            expanded(reminder).transition(.opacity)
        case .confirmation:
            expanded(confirmation).transition(.opacity)
        case .goal:
            expanded(goalReached).transition(.opacity)
        }
    }

    // MARK: - Compacta

    private var countLabel: some View {
        Text("\(model.bottles)/\(model.goal)")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
    }

    /// Com notch, a gota fica à esquerda e a contagem à direita dele; sem notch, as
    /// duas lado a lado na pílula.
    private var compact: some View {
        HStack(spacing: 8) {
            drop(size: 14)
            if model.geometry.attached { Spacer(minLength: 0) }
            countLabel
        }
        .padding(.horizontal, model.geometry.attached ? 13 : 12)
    }

    // MARK: - Expandida

    private func expanded<Content: View>(_ inner: Content) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.geometry.notchHeight)
            inner
                .padding(IslandStyle.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var bottlesLabel: some View {
        Text("\(model.bottles) de \(model.goal) garrafas")
            .font(.system(size: 12))
            .foregroundStyle(IslandStyle.secondary)
    }

    private var reminder: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                drop(size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Hora de beber água")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                    bottlesLabel
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 10)
            progressBar
            Spacer(minLength: 12)
            HStack(spacing: 12) {
                Button(action: model.onDrink) {
                    Text("Bebi uma garrafa")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(IslandStyle.onAccent)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: IslandStyle.innerRadius, style: .continuous)
                                .fill(IslandStyle.accent)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(action: model.onSnooze) {
                    Text("Lembrar em 15 min")
                        .font(.system(size: 12))
                        .foregroundStyle(IslandStyle.accent)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.16))
                Capsule().fill(IslandStyle.accent)
                    .frame(width: geo.size.width * model.progress)
            }
        }
        .frame(height: 4)
    }

    private var confirmation: some View {
        HStack(spacing: 10) {
            drop(size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("Garrafa registrada")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                bottlesLabel
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }

    private var goalReached: some View {
        HStack(spacing: 10) {
            drop(size: 22, bubble: true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Meta do dia batida")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                bottlesLabel
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(IslandStyle.accent)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Gota

    /// A mesma gota da barra de menus, pintada no acento. Com `bubble`, leva o ponto
    /// laranja do ícone do app.
    private func drop(size: CGFloat, bubble: Bool = false) -> some View {
        Image(nsImage: MenuBarIcon.image(progress: bubble ? 1 : model.progress))
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(IslandStyle.accent)
            .frame(width: size, height: size)
            .overlay(alignment: .topLeading) {
                if bubble {
                    Circle()
                        .fill(IslandStyle.bubble)
                        .frame(width: size * 0.2, height: size * 0.2)
                        .offset(x: size * 0.34, y: size * 0.5)
                }
            }
    }
}

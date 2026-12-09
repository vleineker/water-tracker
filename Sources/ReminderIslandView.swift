import SwiftUI
import AppKit

/// O que a ilha mostra. `compact` é o estado de repouso enquanto um lembrete segue
/// pendente; `reminder` e `goal` expandem; `confirmation` só alarga a compacta.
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
    var todayML = 0
    var goalML = 0
    @ObservationIgnored var onDrink: () -> Void = {}
    @ObservationIgnored var onSnooze: () -> Void = {}
}

/// Medidas e cores da ilha (versão A de `design/island-v2/variants.html`). O fundo é
/// sempre preto, então o acento é o `#8ccfff` fixo, sem seguir o tema do macOS.
enum IslandStyle {
    static let accent = Color(.sRGB, red: 0x8c / 255, green: 0xcf / 255, blue: 1, opacity: 1)
    static let onAccent = Color.black
    static let bubble = Color(.sRGB, red: 0xe8 / 255, green: 0x62 / 255, blue: 0x2a / 255, opacity: 1)
    static let secondary = Color(white: 0.6)
    static let chip = Color(.sRGB, red: 0x2b / 255, green: 0x2b / 255, blue: 0x2d / 255, opacity: 1)

    /// Padding da ilha expandida. Exceção ao teto de 8 px do design system: cantos
    /// de baixo com raio 30, e o raio de dentro = raio de fora − padding, então os
    /// botões de 30 pt saem em pílula (raio 15).
    static let padding: CGFloat = 15
    static let expandedRadius: CGFloat = 30
    static let innerRadius: CGFloat = expandedRadius - padding
    static let buttonHeight: CGFloat = 2 * innerRadius
    /// Padding lateral da faixa compacta.
    static let bandPadding: CGFloat = 14

    static let earCompact: CGFloat = 8
    static let earExpanded: CGFloat = 10

    /// Largura de cada lado do notch: compacta e confirmação.
    static let compactSide: CGFloat = 41
    static let confirmationSide: CGFloat = 60
    static let reminderWidth: CGFloat = 372
    static let reminderBody: CGFloat = 104
    static let goalWidth: CGFloat = 300
    static let goalBody: CGFloat = 86

    /// Pílula flutuante, em tela sem notch.
    static let floatingBand: CGFloat = 32
    static let floatingCompactWidth: CGFloat = 96
    static let floatingConfirmationWidth: CGFloat = 132

    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)
}

/// Forma da ilha: corpo com cantos de baixo arredondados e, presa ao notch, topo reto
/// com orelhas côncavas que a ligam à borda da tela. Flutuante, cantos de cima também
/// arredondados. O `rect` inclui as orelhas, `ear` de cada lado.
struct IslandShape: Shape {
    var ear: CGFloat
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(ear, AnimatablePair(topRadius, bottomRadius)) }
        set {
            ear = newValue.first
            topRadius = newValue.second.first
            bottomRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let body = rect.insetBy(dx: ear, dy: 0)
        let limit = min(body.width, body.height) / 2
        let bottom = max(0, min(bottomRadius, limit))
        let top = max(0, min(topRadius, limit))
        let earSize = max(0, min(ear, body.height - bottom))

        var path = Path()
        if earSize > 0 {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: body.maxX, y: rect.minY + earSize),
                              control: CGPoint(x: body.maxX, y: rect.minY))
        } else {
            path.move(to: CGPoint(x: body.minX + top, y: body.minY))
            path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.minY),
                        tangent2End: CGPoint(x: body.maxX, y: body.maxY), radius: top)
        }
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.maxY),
                    tangent2End: CGPoint(x: body.minX, y: body.maxY), radius: bottom)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.maxY),
                    tangent2End: CGPoint(x: body.minX, y: body.minY), radius: bottom)
        if earSize > 0 {
            path.addLine(to: CGPoint(x: body.minX, y: rect.minY + earSize))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY),
                              control: CGPoint(x: body.minX, y: rect.minY))
        } else {
            path.addArc(tangent1End: CGPoint(x: body.minX, y: body.minY),
                        tangent2End: CGPoint(x: body.maxX, y: body.minY), radius: top)
        }
        path.closeSubpath()
        return path
    }
}

struct ReminderIslandView: View {
    let model: IslandModel

    private var geometry: IslandGeometry { model.geometry }
    private var expanded: Bool { model.mode == .reminder || model.mode == .goal }

    var body: some View {
        let size = geometry.shapeSize(for: model.mode)
        let ear = geometry.ear(for: model.mode)
        let bottom = expanded ? IslandStyle.expandedRadius : size.height / 2
        let shape = IslandShape(ear: ear, topRadius: geometry.attached ? 0 : bottom, bottomRadius: bottom)
        content
            .padding(.horizontal, ear)
            .frame(width: size.width + 2 * ear, height: size.height)
            .background(shape.fill(Color.black))
            .clipShape(shape)
            .opacity(model.mode == .hidden && !geometry.attached ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            .monospacedDigit()
            .animation(IslandStyle.spring, value: model.mode)
            .animation(.easeOut(duration: 0.2), value: model.bottles)
    }

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .hidden:
            Color.clear
        case .compact:
            band(leading: drop(size: 15), trailing: count).transition(.opacity)
        case .confirmation:
            band(
                leading: HStack(spacing: 6) {
                    drop(size: 15)
                    Text("+1").font(.system(size: 13, weight: .semibold)).foregroundStyle(IslandStyle.accent)
                },
                trailing: count
            )
            .transition(.opacity)
        case .reminder:
            VStack(spacing: 0) {
                band(leading: drop(size: 16), trailing: count)
                reminder
            }
            .transition(.opacity)
        case .goal:
            VStack(spacing: 0) {
                band(leading: drop(size: 16), trailing: checkmark(size: 16))
                goalReached
            }
            .transition(.opacity)
        }
    }

    // MARK: - Faixa do notch

    /// A linha da altura do notch: o primeiro item à esquerda dele, o segundo à
    /// direita. Na pílula flutuante, as pontas da pílula.
    private func band<Leading: View, Trailing: View>(leading: Leading, trailing: Trailing) -> some View {
        HStack(spacing: 8) {
            leading
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, expanded ? IslandStyle.padding : IslandStyle.bandPadding)
        .frame(height: geometry.bandHeight)
    }

    private var count: some View {
        Text("\(model.bottles)/\(model.goal)")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
    }

    // MARK: - Expandida

    private func liters(_ ml: Int) -> String {
        String(format: "%.1f", Double(ml) / 1000).replacingOccurrences(of: ".", with: ",")
    }

    private var reminder: some View {
        VStack(spacing: 0) {
            Text("Hora de beber água")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.top, 6)
            Text("\(model.bottles) de \(model.goal) garrafas · \(liters(model.todayML)) de \(liters(model.goalML)) L")
                .font(.system(size: 12))
                .foregroundStyle(IslandStyle.secondary)
                .padding(.top, 2)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                pillButton("Bebi uma garrafa", filled: true, action: model.onDrink)
                pillButton("Daqui a 15 min", filled: false, action: model.onSnooze)
            }
        }
        .padding([.horizontal, .bottom], IslandStyle.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pillButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: filled ? .semibold : .medium))
                .foregroundStyle(filled ? IslandStyle.onAccent : Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: IslandStyle.buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: IslandStyle.innerRadius, style: .continuous)
                        .fill(filled ? IslandStyle.accent : IslandStyle.chip)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var goalReached: some View {
        VStack(spacing: 0) {
            drop(size: 30, fill: 1, bubble: true)
            Text("Meta do dia batida")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.top, 6)
            Text("\(model.bottles) de \(model.goal) garrafas · \(liters(model.todayML)) L")
                .font(.system(size: 12))
                .foregroundStyle(IslandStyle.secondary)
                .padding(.top, 2)
        }
        .padding([.horizontal, .bottom], IslandStyle.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 4)
    }

    private func checkmark(size: CGFloat) -> some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: size))
            .symbolRenderingMode(.palette)
            .foregroundStyle(IslandStyle.onAccent, IslandStyle.accent)
    }

    // MARK: - Gota

    /// A mesma gota da barra de menus, pintada no acento. Com `bubble`, leva o ponto
    /// laranja do ícone do app.
    private func drop(size: CGFloat, fill: Double? = nil, bubble: Bool = false) -> some View {
        Image(nsImage: MenuBarIcon.image(progress: fill ?? model.progress))
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(IslandStyle.accent)
            .frame(width: size, height: size)
            .overlay(alignment: .topLeading) {
                if bubble {
                    Circle()
                        .fill(IslandStyle.bubble)
                        .frame(width: size * 0.22, height: size * 0.22)
                        .offset(x: size * 0.33, y: size * 0.5)
                }
            }
    }
}

import AppKit
import SwiftUI

// MARK: - Paleta de cores

extension NSColor {
    static let claudeOrange = NSColor(srgbRed: 215 / 255, green: 119 / 255, blue: 87 / 255, alpha: 1)
}

extension Color {
    /// Laranja do Claude Code (#D77757).
    static let claudeOrange = Color(nsColor: .claudeOrange)
    /// Verde-menta do Google Antigravity (#34D399).
    static let antigravityMint = Color(red: 52 / 255, green: 211 / 255, blue: 153 / 255)
    /// Âmbar quente da memória RAM do Mac (#F5B73B).
    static let memoryAmber = Color(red: 245 / 255, green: 183 / 255, blue: 59 / 255)
    /// Azul celeste para CPU e telemetria de processamento (#38BDF8).
    static let cpuSky = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)

    /// Superfície escura fosca dos cards e do popover.
    static let obsidianSurface = Color(red: 11 / 255, green: 12 / 255, blue: 14 / 255)
    /// Sub-card rebaixado dentro de superfícies escuras.
    static let obsidianInset = Color.white.opacity(0.045)
    /// Borda hairline sutil para definição de hardware.
    static let obsidianBorder = Color.white.opacity(0.09)
}

// MARK: - Textura Dot-Matrix sutil

/// Grade de micro-pontos com fade radial no canto superior esquerdo, trazendo
/// textura tátil discreta sobre fundos escuros sem competir com os dados.
struct DotMatrixBackground: View {
    var tint: Color = .white
    var opacity: Double = 0.09
    var spacing: CGFloat = 7
    var dotSize: CGFloat = 1.5

    var body: some View {
        Canvas { context, size in
            let cols = Int(ceil(size.width / spacing))
            let rows = Int(ceil(size.height / spacing))
            let radius = max(size.width * 0.7, size.height * 1.1)
            let bucketWeights: [Double] = [0.16, 0.38, 0.65, 0.92]
            var buckets = [Path](repeating: Path(), count: 4)

            for row in 0...rows {
                for col in 0...cols {
                    let x = CGFloat(col) * spacing + spacing * 0.5
                    let y = CGFloat(row) * spacing + spacing * 0.5
                    let dist = hypot(x, y)
                    let fade = max(0, 1 - dist / radius)
                    guard fade > 0.05 else { continue }
                    let weight = fade * fade
                    let idx = min(3, max(0, Int(weight * 4)))
                    let rect = CGRect(x: x - dotSize / 2, y: y - dotSize / 2,
                                      width: dotSize, height: dotSize)
                    buckets[idx].addEllipse(in: rect)
                }
            }

            for i in 0..<4 where !buckets[i].isEmpty {
                context.fill(buckets[i], with: .color(tint.opacity(opacity * bucketWeights[i])))
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

// MARK: - Mascote animado do Claude Code

/// O mascote do banner do Claude Code (`▐▛███▜▌` / `▝▜█████▛▘` / `▘▘ ▝▝`),
/// redesenhado em pixels com micro-animação em loop (piscada dupla, passinhos
/// alternando braços/pés e pequeno salto). Respeita Reduzir Movimento.
struct ClaudeMascot: View {
    private enum Frame: CaseIterable, Hashable {
        case idle
        case blink
        case stepLeft
        case stepRight
        case hop

        var pixels: [String] {
            switch self {
            case .idle:
                return [
                    "000111111111111000",
                    "000110111111011000",
                    "011111111111111110",
                    "000111111111111000",
                    "000010100001010000",
                ]
            case .blink:
                return [
                    "000111111111111000",
                    "000111111111111000",
                    "011111111111111110",
                    "000111111111111000",
                    "000010100001010000",
                ]
            case .stepLeft:
                return [
                    "000111111111111000",
                    "010110111111011000",
                    "001111111111111110",
                    "000111111111111000",
                    "000100100001001000",
                ]
            case .stepRight:
                return [
                    "000111111111111000",
                    "000110111111011010",
                    "011111111111111100",
                    "000111111111111000",
                    "000010010010010000",
                ]
            case .hop:
                return [
                    "000111111111111000",
                    "010110111111011010",
                    "001111111111111100",
                    "000111111111111000",
                    "000010100001010000",
                ]
            }
        }

        var verticalOffsetFactor: CGFloat {
            switch self {
            case .hop: return -0.9
            case .stepLeft, .stepRight: return -0.35
            case .idle, .blink: return 0
            }
        }
    }

    /// Sequência de 24 quadros (~4,3 s em 0,18 s/quadro): repouso, piscada,
    /// caminhada/aceno, saltinho feliz e piscada dupla.
    private static let sequence: [Frame] = [
        .idle, .idle, .idle, .idle, .idle, .idle,
        .blink,
        .idle, .idle, .idle,
        .stepLeft, .idle, .stepRight, .idle, .stepLeft, .idle,
        .hop,
        .idle, .idle, .idle, .idle,
        .blink, .idle, .blink
    ]

    private static let frameInterval: TimeInterval = 0.24

    private static let framePaths: [Frame: Path] = {
        var map: [Frame: Path] = [:]
        for frame in Frame.allCases {
            var path = Path()
            for (row, line) in frame.pixels.enumerated() {
                for (column, bit) in line.enumerated() where bit == "1" {
                    path.addRect(CGRect(x: CGFloat(column), y: CGFloat(row), width: 1, height: 1))
                }
            }
            map[frame] = path
        }
        return map
    }()

    var color: Color
    var pixel: CGFloat = 1.5
    var animated: Bool = true

    private var pixelHeight: CGFloat { pixel * 2 }
    private var spriteWidth: CGFloat { 18 * pixel }
    private var spriteHeight: CGFloat { 5 * pixelHeight }

    var body: some View {
        if animated && !Preferences.reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            TimelineView(.periodic(from: .now, by: Self.frameInterval)) { context in
                let step = Int(context.date.timeIntervalSinceReferenceDate / Self.frameInterval)
                let frame = Self.sequence[abs(step) % Self.sequence.count]
                draw(frame: frame)
            }
        } else {
            draw(frame: .idle)
        }
    }

    private func draw(frame: Frame) -> some View {
        Canvas { context, _ in
            guard let path = Self.framePaths[frame] else { return }
            var ctx = context
            ctx.translateBy(x: 0, y: frame.verticalOffsetFactor * pixel)
            ctx.scaleBy(x: pixel, y: pixelHeight)
            ctx.fill(path, with: .color(color))
        }
        .frame(width: spriteWidth, height: spriteHeight)
    }
}

// MARK: - Ícone vetorial animado do Google Antigravity

/// Estrela de quatro pontas com levitação suave e micro-centelha em órbita,
/// remetendo à leveza do Antigravity sem distrair. Respeita Reduzir Movimento.
struct AntigravityIcon: View {
    private static let frameInterval: TimeInterval = 0.16

    var color: Color
    var size: CGFloat = 14
    var animated: Bool = true

    var body: some View {
        if animated && !Preferences.reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            TimelineView(.periodic(from: .now, by: Self.frameInterval)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                draw(phase: t)
            }
        } else {
            draw(phase: nil)
        }
    }

    private func draw(phase: TimeInterval?) -> some View {
        let pulse: Double
        let floatY: CGFloat
        let tilt: Angle
        let orbitAngle: Double
        let sparkAlpha: Double

        if let t = phase {
            pulse = 1.0 + 0.06 * sin(t * 2.1)
            floatY = CGFloat(sin(t * 1.7) * 0.75)
            tilt = Angle.degrees(sin(t * 1.3) * 6.0)
            orbitAngle = t * 1.6
            let wave = 0.5 + 0.5 * sin(t * 3.4 + 1.2)
            sparkAlpha = 0.45 + 0.55 * wave
        } else {
            pulse = 1.0
            floatY = 0
            tilt = .zero
            orbitAngle = -0.75
            sparkAlpha = 0.75
        }

        return Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let cx = w / 2
            let cy = h / 2 + floatY
            let outer = min(w, h) * 0.44 * CGFloat(pulse)
            let inner = outer * 0.27

            var star = Path()
            star.move(to: CGPoint(x: cx, y: cy - outer))
            star.addQuadCurve(to: CGPoint(x: cx + outer, y: cy),
                              control: CGPoint(x: cx + inner, y: cy - inner))
            star.addQuadCurve(to: CGPoint(x: cx, y: cy + outer),
                              control: CGPoint(x: cx + inner, y: cy + inner))
            star.addQuadCurve(to: CGPoint(x: cx - outer, y: cy),
                              control: CGPoint(x: cx - inner, y: cy + inner))
            star.addQuadCurve(to: CGPoint(x: cx, y: cy - outer),
                              control: CGPoint(x: cx - inner, y: cy - inner))
            star.closeSubpath()

            // Aplica leve balanço ao redor do centro da estrela
            var rotatedContext = context
            rotatedContext.translateBy(x: cx, y: cy)
            rotatedContext.rotate(by: tilt)
            rotatedContext.translateBy(x: -cx, y: -cy)
            rotatedContext.fill(star, with: .color(color))

            // Micro-centelha orbitando suavemente em torno da estrela
            let orbitR = min(w, h) * 0.43
            let sx = w / 2 + CGFloat(cos(orbitAngle)) * orbitR
            let sy = h / 2 + CGFloat(sin(orbitAngle)) * orbitR * 0.72
            let sr = max(1.1, min(w, h) * 0.085)
            let sparkRect = CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2)
            context.fill(Path(ellipseIn: sparkRect), with: .color(color.opacity(sparkAlpha)))
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Anel circular de progresso (Notch expandido, Dock lateral e Popover)

/// Medidor circular com trilha sutil, arco colorido com ponta arredondada e
/// ícone centralizado — inspirado nos displays de Dynamic Island e Side Notch.
struct CircularRingGauge<Icon: View>: View {
    let fraction: Double
    let color: Color
    var size: CGFloat = 42
    var lineWidth: CGFloat = 3.2
    @ViewBuilder var icon: () -> Icon

    private var clamped: Double { min(max(fraction, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.04))
                .padding(lineWidth)

            Circle()
                .stroke(Color.white.opacity(0.11), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped > 0 ? max(clamped, 0.02) : 0)
                .stroke(
                    LinearGradient(
                        colors: [color.opacity(0.7), color],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(clamped > 0 ? 0.35 : 0), radius: 4, x: 0, y: 1)
                .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.45), value: clamped)

            icon()
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Barra de progresso tátil em cápsula

/// Trilha rebaixada com cápsula preenchida em gradiente suave e brilho discreto.
/// Evita `.animation` direto no `GeometryReader` e inserção condicional do fill
/// para nunca distorcer a abertura do popover ou do card flutuante.
struct TactileProgressBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6

    private var clamped: Double { min(max(fraction, 0), 1) }

    var body: some View {
        GeometryReader { geometry in
            let fillWidth = clamped > 0 ? max(height, geometry.size.width * clamped) : 0
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                    .overlay(
                        Capsule()
                            .stroke(Color.black.opacity(0.35), lineWidth: 0.5)
                    )

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.72), color],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.28), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .frame(width: fillWidth)
                    .opacity(clamped > 0 ? 1 : 0)
                    .shadow(color: color.opacity(clamped > 0 ? 0.32 : 0), radius: 4, x: 0, y: 1)
                    .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.35), value: clamped)
            }
        }
        .frame(height: height)
    }
}

/// Sparkline minimalista em SVG/Canvas com preenchimento translúcido para histórico de CPU.
struct MiniSparkline: View {
    let values: [Double]
    var color: Color = .cpuSky
    var height: CGFloat = 24

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard values.count >= 2, w > 4, h > 4 else { return }

            let step = w / CGFloat(max(values.count - 1, 1))
            var line = Path()
            var area = Path()

            for (index, raw) in values.enumerated() {
                let x = CGFloat(index) * step
                let clamped = min(1, max(0, raw))
                let y = h - 2 - CGFloat(clamped) * (h - 5)
                if index == 0 {
                    line.move(to: CGPoint(x: x, y: y))
                    area.move(to: CGPoint(x: x, y: h))
                    area.addLine(to: CGPoint(x: x, y: y))
                } else {
                    line.addLine(to: CGPoint(x: x, y: y))
                    area.addLine(to: CGPoint(x: x, y: y))
                }
            }
            area.addLine(to: CGPoint(x: w, y: h))
            area.closeSubpath()

            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.32), color.opacity(0.02)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: h)
                )
            )
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        .frame(height: height)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.5)
        )
    }
}

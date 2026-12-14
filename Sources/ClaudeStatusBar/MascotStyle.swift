import SwiftUI

// MARK: - Opções de personalização do mascote

enum MascotColorPreset: String, CaseIterable, Identifiable, Sendable, Codable {
    case claudeOrange
    case mint
    case sky
    case violet
    case pink
    case amber
    case crimson
    case indigo
    case snow
    case obsidian

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .claudeOrange: return .claudeOrange
        case .mint: return .antigravityMint
        case .sky: return Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)
        case .violet: return Color(red: 167 / 255, green: 139 / 255, blue: 250 / 255)
        case .pink: return Color(red: 244 / 255, green: 114 / 255, blue: 182 / 255)
        case .amber: return .memoryAmber
        case .crimson: return Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
        case .indigo: return Color(red: 99 / 255, green: 102 / 255, blue: 241 / 255)
        case .snow: return Color(red: 238 / 255, green: 240 / 255, blue: 244 / 255)
        case .obsidian: return Color(red: 38 / 255, green: 42 / 255, blue: 52 / 255)
        }
    }

    var shadow: Color {
        switch self {
        case .claudeOrange: return Color(red: 168 / 255, green: 80 / 255, blue: 53 / 255)
        case .mint: return Color(red: 24 / 255, green: 158 / 255, blue: 112 / 255)
        case .sky: return Color(red: 28 / 255, green: 132 / 255, blue: 188 / 255)
        case .violet: return Color(red: 115 / 255, green: 88 / 255, blue: 202 / 255)
        case .pink: return Color(red: 190 / 255, green: 68 / 255, blue: 132 / 255)
        case .amber: return Color(red: 189 / 255, green: 128 / 255, blue: 24 / 255)
        case .crimson: return Color(red: 175 / 255, green: 28 / 255, blue: 28 / 255)
        case .indigo: return Color(red: 67 / 255, green: 56 / 255, blue: 202 / 255)
        case .snow: return Color(red: 175 / 255, green: 181 / 255, blue: 194 / 255)
        case .obsidian: return Color(red: 18 / 255, green: 20 / 255, blue: 26 / 255)
        }
    }

    var title: String {
        switch self {
        case .claudeOrange: return L("Claude Orange")
        case .mint: return L("Mint")
        case .sky: return L("Sky")
        case .violet: return L("Violet")
        case .pink: return L("Pink")
        case .amber: return L("Amber")
        case .crimson: return L("Crimson")
        case .indigo: return L("Indigo")
        case .snow: return L("White")
        case .obsidian: return L("Stealth")
        }
    }
}

enum MascotAccessoryColor: String, CaseIterable, Identifiable, Sendable, Codable {
    case royalBlue
    case crimson
    case emerald
    case gold
    case purple
    case carbon
    case coral

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .royalBlue: return Color(red: 43 / 255, green: 89 / 255, blue: 176 / 255)
        case .crimson: return Color(red: 225 / 255, green: 56 / 255, blue: 56 / 255)
        case .emerald: return Color(red: 16 / 255, green: 185 / 255, blue: 129 / 255)
        case .gold: return Color(red: 245 / 255, green: 183 / 255, blue: 59 / 255)
        case .purple: return Color(red: 147 / 255, green: 51 / 255, blue: 234 / 255)
        case .carbon: return Color(red: 45 / 255, green: 49 / 255, blue: 58 / 255)
        case .coral: return .claudeOrange
        }
    }

    var shade: Color {
        switch self {
        case .royalBlue: return Color(red: 22 / 255, green: 52 / 255, blue: 115 / 255)
        case .crimson: return Color(red: 158 / 255, green: 24 / 255, blue: 24 / 255)
        case .emerald: return Color(red: 5 / 255, green: 132 / 255, blue: 92 / 255)
        case .gold: return Color(red: 184 / 255, green: 110 / 255, blue: 8 / 255)
        case .purple: return Color(red: 102 / 255, green: 26 / 255, blue: 172 / 255)
        case .carbon: return Color(red: 20 / 255, green: 22 / 255, blue: 28 / 255)
        case .coral: return Color(red: 168 / 255, green: 80 / 255, blue: 53 / 255)
        }
    }
}

enum MascotHat: String, CaseIterable, Identifiable, Sendable, Codable {
    case none
    case cap
    case backwardsCap
    case beanie
    case headphones
    case wizardHat
    case chefHat
    case detectiveHat
    case cowboyHat
    case racingHelmet
    case catEars
    case vikingHelmet
    case halo
    case antenna
    case crown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return L("None")
        case .cap: return L("Cap")
        case .backwardsCap: return L("Backwards cap")
        case .beanie: return L("Beanie")
        case .headphones: return L("Headset")
        case .wizardHat: return L("Wizard hat")
        case .chefHat: return L("Chef hat")
        case .detectiveHat: return L("Detective")
        case .cowboyHat: return L("Cowboy")
        case .racingHelmet: return L("F1 Helmet")
        case .catEars: return L("Cat ears")
        case .vikingHelmet: return L("Viking")
        case .halo: return L("Halo")
        case .antenna: return L("Antenna")
        case .crown: return L("Crown")
        }
    }

    var usesAccentColor: Bool {
        switch self {
        case .cap, .backwardsCap, .beanie, .headphones, .wizardHat, .racingHelmet:
            return true
        case .none, .chefHat, .detectiveHat, .cowboyHat, .catEars, .vikingHelmet, .halo, .antenna, .crown:
            return false
        }
    }
}

enum MascotEyewear: String, CaseIterable, Identifiable, Sendable, Codable {
    case none
    case glasses
    case sunglasses
    case visor
    case goggles
    case monocle
    case vrHeadset
    case eyePatch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return L("None")
        case .glasses: return L("Glasses")
        case .sunglasses: return L("Sunglasses")
        case .visor: return L("Visor")
        case .goggles: return L("Goggles")
        case .monocle: return L("Monocle")
        case .vrHeadset: return L("VR")
        case .eyePatch: return L("Eyepatch")
        }
    }
}

enum MascotExtra: String, CaseIterable, Identifiable, Sendable, Codable {
    case none
    case labCoat
    case skateboard
    case raceCar
    case vikingBoat
    case heart
    case soccerBall
    case sparkler
    case lasso
    case bowtie
    case scarf
    case cape
    case backpack
    case goldChain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return L("None")
        case .labCoat: return L("Lab coat")
        case .skateboard: return L("Skateboard")
        case .raceCar: return L("Race car")
        case .vikingBoat: return L("Viking boat")
        case .heart: return L("Heart")
        case .soccerBall: return L("Soccer")
        case .sparkler: return L("Sparkler")
        case .lasso: return L("Lasso")
        case .bowtie: return L("Bowtie")
        case .scarf: return L("Scarf")
        case .cape: return L("Cape")
        case .backpack: return L("Backpack")
        case .goldChain: return L("Gold chain")
        }
    }

    var usesAccentColor: Bool {
        switch self {
        case .bowtie, .scarf, .cape, .backpack:
            return true
        default:
            return false
        }
    }

    /// Multiplicador de velocidade ao passear na base da tela (veículos andam mais rápido!).
    var walkSpeedMultiplier: CGFloat {
        switch self {
        case .raceCar: return 2.25
        case .skateboard: return 1.65
        case .vikingBoat: return 1.2
        default: return 1.0
        }
    }
}

struct MascotAppearance: Equatable, Sendable, Codable {
    var bodyColor: MascotColorPreset = .claudeOrange
    var hat: MascotHat = .none
    var hatColor: MascotAccessoryColor = .royalBlue
    var eyewear: MascotEyewear = .none
    var extra: MascotExtra = .none

    var usesAccentColor: Bool {
        hat.usesAccentColor || extra.usesAccentColor
    }
}

struct MascotPreset: Identifiable, Sendable {
    let id: String
    let title: String
    let appearance: MascotAppearance

    static let all: [MascotPreset] = [
        MascotPreset(
            id: "classic",
            title: L("Classic"),
            appearance: MascotAppearance()
        ),
        MascotPreset(
            id: "detective",
            title: L("Detective"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .detectiveHat, hatColor: .carbon, eyewear: .monocle, extra: .none)
        ),
        MascotPreset(
            id: "skater",
            title: L("Skater"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .backwardsCap, hatColor: .crimson, eyewear: .sunglasses, extra: .skateboard)
        ),
        MascotPreset(
            id: "f1",
            title: L("F1 Racer"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .racingHelmet, hatColor: .carbon, eyewear: .none, extra: .raceCar)
        ),
        MascotPreset(
            id: "scientist",
            title: L("Scientist"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .catEars, hatColor: .royalBlue, eyewear: .goggles, extra: .labCoat)
        ),
        MascotPreset(
            id: "cowboy",
            title: L("Cowboy"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .cowboyHat, hatColor: .gold, eyewear: .none, extra: .lasso)
        ),
        MascotPreset(
            id: "viking",
            title: L("Viking"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .vikingHelmet, hatColor: .royalBlue, eyewear: .none, extra: .vikingBoat)
        ),
        MascotPreset(
            id: "wizard",
            title: L("Wizard"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .wizardHat, hatColor: .royalBlue, eyewear: .none, extra: .sparkler)
        ),
        MascotPreset(
            id: "chef",
            title: L("Chef"),
            appearance: MascotAppearance(bodyColor: .claudeOrange, hat: .chefHat, hatColor: .royalBlue, eyewear: .none, extra: .bowtie)
        ),
        MascotPreset(
            id: "cyber",
            title: L("Cyber"),
            appearance: MascotAppearance(bodyColor: .obsidian, hat: .headphones, hatColor: .purple, eyewear: .visor, extra: .cape)
        )
    ]
}

/// Estado comportamental do mascote na tela.
enum MascotActivity: Equatable, Sendable {
    case idle
    case walking
    case thinking
    case coding
    case reading
    case asking
    case delegating
    case parachuting
    case celebrating
    case hanging
    case sitting
    case angry
    case sweating
    case lowBattery
    case sleeping
    case petting
    case dizzy
    case focusing
    case shooting
    case dancing
}

/// Visual dos mini-robôs subagentes (inspirados nas referências pixel art CRT).
enum SubagentBotStyle: String, Equatable, Sendable {
    case cyanBot
    case crtBot
}

// MARK: - Sprite Pixel Art do Mascote Principal

/// Renderizador modular em pixel art do mascote do Claude (grade lógica 38×26):
/// - Corpo 3D em dois tons, 4 perninhas animadas, sombra no chão (ou ondas no barco).
/// - 15 chapéus/acessórios de cabeça, 8 tipos de óculos/visor e 14 extras/veículos/trajes.
/// - Props contextuais por atividade: caneca de café + laptop (codando), frigideira com faíscas
///   ou pontos de pensamento, lupa (lendo), varinha mágica (delegando), paraquedas azul e creme
///   e controle remoto com foguete decolando (comemorando).
struct PixelMascotSprite: View {
    var appearance: MascotAppearance
    var activity: MascotActivity
    var facingLeft: Bool = false
    var pixel: CGFloat = 2.5
    var animated: Bool = true

    private static let gridCols: CGFloat = 38
    private static let gridRows: CGFloat = 26

    // Origem do corpo dentro da grade 38×26 (espaço amplo para veículos, paraquedas, foguete e chapéus).
    private static let bodyLeft = 11
    private static let bodyTop = 12

    private var frameInterval: TimeInterval {
        let base: TimeInterval
        switch activity {
        case .walking, .shooting, .dancing, .celebrating, .parachuting, .dizzy, .angry, .coding, .delegating, .petting:
            base = 0.16
        case .thinking, .reading, .asking, .sweating, .hanging:
            base = 0.28
        case .idle, .sitting, .sleeping, .focusing, .lowBattery:
            base = 1.0
        }
        return ProcessInfo.processInfo.isLowPowerModeEnabled ? min(1.2, base * 2) : base
    }

    var body: some View {
        if animated && !Preferences.reduceMotion {
            let interval = frameInterval
            TimelineView(.periodic(from: .now, by: interval)) { context in
                let tick = abs(Int(context.date.timeIntervalSinceReferenceDate / interval))
                render(tick: tick)
            }
        } else {
            render(tick: 0)
        }
    }

    private func render(tick: Int) -> some View {
        Canvas { context, size in
            let p = pixel
            let phase = tick % 24
            let yBob = computeBob(tick: tick, phase: phase)
            let bx = Self.bodyLeft
            let by = Self.bodyTop

            // Sombra suave no chão (escondida no paraquedas, pendurado, sentado e no barco viking que tem ondas)
            let hideFloorShadow = activity == .parachuting
                || activity == .hanging
                || activity == .sitting
                || appearance.extra == .vikingBoat
            if !hideFloorShadow {
                let shadowScale: CGFloat = yBob < -1.0 ? 0.82 : 1.0
                let baseW: CGFloat = appearance.extra == .raceCar ? 24.0 : 15.0
                let shadowW = baseW * p * shadowScale
                let centerX = CGFloat(bx + 6) * p
                let shadowY = CGFloat(by + 10) * p
                let shadowRect = CGRect(x: centerX - shadowW / 2,
                                        y: shadowY,
                                        width: shadowW,
                                        height: 1.6 * p)
                context.fill(Path(ellipseIn: shadowRect), with: .color(.black.opacity(0.30)))
            }

            var ctx = context
            if facingLeft {
                ctx.translateBy(x: size.width, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }

            var pendingColor: Color?
            var pendingPath = Path()

            func flush() {
                if let c = pendingColor, !pendingPath.isEmpty {
                    ctx.fill(pendingPath, with: .color(c))
                }
                pendingColor = nil
                pendingPath = Path()
            }

            func px(_ col: Int, _ row: Int, _ w: Int = 1, _ h: Int = 1, _ color: Color, bob: Bool = true) {
                let dy = bob ? yBob * p : 0
                let rect = CGRect(x: CGFloat(col) * p,
                                  y: CGFloat(row) * p + dy,
                                  width: CGFloat(w) * p,
                                  height: CGFloat(h) * p)
                if pendingColor != color {
                    flush()
                    pendingColor = color
                }
                pendingPath.addRect(rect)
            }

            let mainBody = appearance.bodyColor.color
            let shade = appearance.bodyColor.shadow
            let hidesVehicle = activity == .parachuting
                || activity == .hanging
                || activity == .sitting
                || activity == .angry
                || activity == .sweating
                || activity == .lowBattery
                || activity == .sleeping
                || activity == .petting
                || activity == .dizzy
                || activity == .focusing
                || activity == .shooting
                || activity == .dancing
            let isInVehicle = (appearance.extra == .raceCar || appearance.extra == .vikingBoat) && !hidesVehicle

            if activity == .parachuting {
                drawParachute(bx: bx, by: by, px: px)
            }

            // Extras atrás do corpo (capa, mochila, vela do barco viking)
            drawBackgroundExtra(tick: tick, bx: bx, by: by, hidesVehicle: hidesVehicle, px: px)

            // Corpo principal em dois tons
            let bodyElevation = appearance.extra == .skateboard && !hidesVehicle ? -2 : 0
            let effectiveBy = by + bodyElevation

            px(bx, effectiveBy, 12, 8, mainBody)
            px(bx, effectiveBy + 1, 1, 7, shade)
            px(bx + 1, effectiveBy + 7, 10, 1, shade)

            // Braços (com elevação quando em cima do skate)
            drawArms(tick: tick, bx: bx, by: effectiveBy, main: mainBody, shade: shade, px: px)

            // Pernas (ocultas dentro do carro de F1 / barco viking)
            if !isInVehicle {
                drawLegs(tick: tick, bx: bx, by: effectiveBy, main: mainBody, shade: shade, px: px)
            }

            // Olhos
            drawEyes(tick: tick, phase: phase, bx: bx, by: effectiveBy, px: px)

            // Traje / gravata / cachecol / corrente / veículos (camada frontal)
            drawForegroundExtra(tick: tick, bx: bx, by: effectiveBy, px: px)

            // Óculos / Visor / Monóculo / VR
            drawEyewear(bx: bx, by: effectiveBy, px: px)

            // Chapéus / Fones / Orelhas / Coroa
            drawHat(tick: tick, bx: bx, by: effectiveBy, px: px)

            // Props por atividade (café+laptop, frigideira, varinha, lupa, foguete)
            drawActivityProps(tick: tick, bx: bx, by: effectiveBy, px: px)
            flush()
        }
        .frame(width: Self.gridCols * pixel, height: Self.gridRows * pixel)
    }

    private func computeBob(tick: Int, phase: Int) -> CGFloat {
        switch activity {
        case .walking:
            if appearance.extra == .raceCar { return (tick % 2 == 0) ? -0.35 : 0 }
            if appearance.extra == .vikingBoat { return CGFloat(sin(Double(tick) * 0.45) * 0.65) }
            if appearance.extra == .skateboard { return (tick % 4 == 2) ? -0.45 : 0 }
            return (tick % 4 == 1 || tick % 4 == 3) ? -0.9 : 0
        case .coding:
            return (tick % 4 == 0) ? -0.35 : 0
        case .asking:
            return (tick % 4 < 2) ? -1.3 : 0
        case .delegating:
            return (tick % 6 < 3) ? -0.7 : 0
        case .parachuting:
            return CGFloat(sin(Double(tick) * 0.35) * 0.6)
        case .hanging:
            return CGFloat(sin(Double(tick) * 0.42) * 0.35)
        case .sitting:
            return (phase % 8 < 4) ? 0 : -0.35
        case .angry:
            return (tick % 2 == 0) ? -1.2 : 0.2
        case .sweating:
            return (tick % 2 == 0) ? -0.4 : 0.2
        case .lowBattery:
            return (phase % 12 < 6) ? 0.5 : 0.2
        case .sleeping:
            return (phase % 16 < 8) ? 0.6 : 0.2
        case .petting:
            return (tick % 4 < 2) ? -0.8 : 0
        case .dizzy:
            return CGFloat(sin(Double(tick) * 0.9) * 0.7)
        case .focusing:
            return (phase == 16) ? -0.25 : 0
        case .shooting:
            return (tick % 2 == 0) ? 0 : -1
        case .dancing:
            return (tick % 2 == 0) ? -1.4 : 0.2
        case .celebrating:
            return (tick % 4 < 2) ? -1.1 : 0
        case .thinking:
            return (tick % 8 < 4) ? -0.45 : 0
        case .reading, .idle:
            if appearance.extra == .vikingBoat { return CGFloat(sin(Double(tick) * 0.35) * 0.5) }
            return (phase == 16) ? -0.5 : 0
        }
    }

    // MARK: Braços & Pernas

    private func drawArms(
        tick: Int,
        bx: Int,
        by: Int,
        main: Color,
        shade: Color,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let coat = Color(red: 242 / 255, green: 244 / 255, blue: 248 / 255)
        let armColor = appearance.extra == .labCoat ? coat : main
        let armShade = appearance.extra == .labCoat ? Color(red: 203 / 255, green: 210 / 255, blue: 222 / 255) : shade

        switch activity {
        case .coding:
            let typeShift = tick % 2
            px(bx - 2, by + 4, 2, 2, armColor, true)
            px(bx - 2, by + 5, 2, 1, armShade, true)
            px(bx + 12, by + 3 + typeShift, 3, 2, armColor, true)
        case .asking, .celebrating:
            let wave = tick % 2
            px(bx - 2, by + 1 + wave, 2, 2, armColor, true)
            if activity == .celebrating {
                px(bx + 12, by + 4, 2, 2, armColor, true)
            } else {
                px(bx + 12, by + 2 - wave, 2, 2, armColor, true)
            }
        case .parachuting:
            px(bx - 2, by + 1, 2, 2, armColor, true)
            px(bx + 12, by + 1, 2, 2, armColor, true)
        case .hanging:
            // Braços erguidos segurando a borda superior da tela (mãos fixas enquanto o corpo balança)
            px(bx - 2, by + 1, 2, 2, armColor, true)
            px(bx - 2, by - 3, 2, 4, armColor, false)
            px(bx - 2, by - 4, 3, 1, armShade, false)
            px(bx + 12, by + 1, 2, 2, armColor, true)
            px(bx + 12, by - 3, 2, 4, armColor, false)
            px(bx + 11, by - 4, 3, 1, armShade, false)
        case .delegating:
            px(bx - 2, by + 4, 2, 2, armColor, true)
            px(bx + 12, by + 2, 2, 2, armColor, true)
            px(bx + 14, by + 1, 1, 2, armColor, true)
        case .walking where appearance.extra == .skateboard:
            // Braços abertos equilibrando no skate
            let balance = tick % 4 < 2 ? 0 : 1
            px(bx - 3, by + 2 + balance, 3, 2, armColor, true)
            px(bx + 12, by + 3 - balance, 3, 2, armColor, true)
        case .walking:
            let swing = tick % 4
            px(bx - 2, by + (swing < 2 ? 3 : 4), 2, 2, armColor, true)
            px(bx + 12, by + (swing < 2 ? 4 : 3), 2, 2, armColor, true)
        case .sitting:
            // Braços apoiados na borda do status
            px(bx - 2, by + 5, 2, 2, armColor, true)
            px(bx + 12, by + 5, 2, 2, armColor, true)
        case .angry:
            // Punhos cerrados sacudindo com raiva
            let shake = tick % 2
            px(bx - 2, by + 1 + shake, 2, 2, armColor, true)
            px(bx + 12, by + 2 - shake, 2, 2, armColor, true)
        case .sweating:
            let fan = tick % 2
            px(bx - 2, by + 4, 2, 2, armColor, true)
            px(bx + 12, by + 2 + fan, 2, 2, armColor, true)
        case .lowBattery, .sleeping:
            px(bx - 2, by + 5, 2, 2, armColor, true)
            px(bx + 12, by + 5, 2, 2, armColor, true)
        case .petting:
            let cheer = tick % 2
            px(bx - 2, by + 2 + cheer, 2, 2, armColor, true)
            px(bx + 12, by + 2 + cheer, 2, 2, armColor, true)
        case .dizzy:
            let wave = tick % 2
            px(bx - 2, by + 2 + wave, 2, 2, armColor, true)
            px(bx + 12, by + 4 - wave, 2, 2, armColor, true)
        case .focusing:
            px(bx - 2, by + 4, 2, 2, armColor, true)
            px(bx + 12, by + 4, 2, 2, armColor, true)
        case .shooting:
            let kick = tick % 2 == 0 ? 0 : -1
            px(bx - 2, by + 4, 2, 2, armColor, true)
            px(bx + 12 + kick, by + 3, 2, 2, armColor, true)
        case .dancing:
            let beat = tick % 4 < 2
            px(bx - 2, by + (beat ? 1 : 4), 2, 2, armColor, true)
            px(bx + 12, by + (beat ? 4 : 1), 2, 2, armColor, true)
        default:
            if appearance.extra == .heart || appearance.extra == .lasso {
                px(bx - 2, by + 4, 2, 2, armColor, true)
                px(bx + 12, by + 2, 2, 2, armColor, true)
            } else {
                px(bx - 2, by + 4, 2, 2, armColor, true)
                px(bx + 12, by + 4, 2, 2, armColor, true)
            }
        }
    }

    private func drawLegs(
        tick: Int,
        bx: Int,
        by: Int,
        main: Color,
        shade: Color,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let legPositions = [bx + 1, bx + 3, bx + 8, bx + 10]
        if activity == .walking && appearance.extra != .skateboard {
            let step = tick % 4
            for (index, col) in legPositions.enumerated() {
                let raised = (step == 1 && (index == 1 || index == 3))
                    || (step == 3 && (index == 0 || index == 2))
                let h = raised ? 1 : 2
                px(col, by + 8, 1, h, index == 0 ? shade : main, true)
            }
        } else if activity == .parachuting {
            let sway = tick % 2
            for (index, col) in legPositions.enumerated() {
                px(col + (index % 2 == 0 ? sway : -sway), by + 8, 1, 2, index == 0 ? shade : main, true)
            }
        } else if activity == .hanging {
            let swingTable = [-1, 0, 1, 0]
            for (index, col) in legPositions.enumerated() {
                let offset = swingTable[(tick + index) % 4]
                let stretch = (tick + index) % 4 == 1 ? 3 : 2
                px(col + offset, by + 8, 1, stretch, index == 0 ? shade : main, true)
            }
        } else if activity == .sitting {
            // Pernas penduradas na ponta do status balançando devagar fora de fase
            let swing = [0, 1, 0, -1]
            let sittingCols = [bx + 2, bx + 4, bx + 7, bx + 9]
            for (index, col) in sittingCols.enumerated() {
                let step = (tick / 2 + index)
                let dx = swing[step % 4]
                let len = step % 2 == 0 ? 3 : 2
                px(col + dx, by + 8, 1, len, index == 0 ? shade : main, true)
            }
        } else if activity == .angry {
            // Sapateado furioso no chão
            let stomp = tick % 2
            for (index, col) in legPositions.enumerated() {
                let h = (index % 2 == stomp) ? 1 : 2
                px(col, by + 8, 1, h, index == 0 ? shade : main, true)
            }
        } else {
            for (index, col) in legPositions.enumerated() {
                px(col, by + 8, 1, 2, index == 0 ? shade : main, true)
            }
        }
    }

    // MARK: Olhos

    private func drawEyes(
        tick: Int,
        phase: Int,
        bx: Int,
        by: Int,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let eye: Color = appearance.bodyColor == .obsidian
            ? Color(red: 56 / 255, green: 217 / 255, blue: 248 / 255)
            : Color.black.opacity(0.90)

        let isBlinking = (activity == .idle || activity == .walking || activity == .hanging || activity == .sitting)
            && (phase == 6 || phase == 21 || phase == 23 || (activity == .hanging && (phase == 5 || phase == 14)))
        if isBlinking {
            px(bx + 2, by + 3, 2, 1, eye, true)
            px(bx + 8, by + 3, 2, 1, eye, true)
            return
        }

        if activity == .angry {
            // Sobrancelhas franzidas em V + olhar bravo + bochechas vermelhas
            px(bx + 1, by + 1, 2, 1, eye, true)
            px(bx + 3, by + 2, 1, 1, eye, true)
            px(bx + 9, by + 1, 2, 1, eye, true)
            px(bx + 8, by + 2, 1, 1, eye, true)
            px(bx + 2, by + 3, 2, 1, eye, true)
            px(bx + 8, by + 3, 2, 1, eye, true)
            let flush = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255).opacity(0.8)
            px(bx + 1, by + 5, 2, 1, flush, true)
            px(bx + 9, by + 5, 2, 1, flush, true)
            return
        }

        if activity == .shooting {
            let glowEye = Color(red: 248 / 255, green: 113 / 255, blue: 113 / 255)
            px(bx + 1, by + 1, 2, 1, eye, true)
            px(bx + 3, by + 2, 1, 1, eye, true)
            px(bx + 9, by + 1, 2, 1, eye, true)
            px(bx + 8, by + 2, 1, 1, eye, true)
            px(bx + 2, by + 3, 2, 1, glowEye, true)
            px(bx + 8, by + 3, 2, 1, glowEye, true)
            return
        }

        if activity == .sleeping {
            px(bx + 2, by + 4, 2, 1, eye, true)
            px(bx + 8, by + 4, 2, 1, eye, true)
            let blush = Color(red: 235 / 255, green: 100 / 255, blue: 92 / 255).opacity(0.6)
            px(bx + 1, by + 5, 2, 1, blush, true)
            px(bx + 9, by + 5, 2, 1, blush, true)
            return
        }

        if activity == .lowBattery {
            px(bx + 2, by + 3, 2, 1, eye, true)
            px(bx + 2, by + 4, 1, 1, eye.opacity(0.75), true)
            px(bx + 8, by + 3, 2, 1, eye, true)
            px(bx + 9, by + 4, 1, 1, eye.opacity(0.75), true)
            return
        }

        if activity == .petting && appearance.eyewear == .none {
            px(bx + 2, by + 3, 1, 1, eye, true)
            px(bx + 3, by + 2, 1, 1, eye, true)
            px(bx + 4, by + 3, 1, 1, eye, true)
            px(bx + 8, by + 3, 1, 1, eye, true)
            px(bx + 9, by + 2, 1, 1, eye, true)
            px(bx + 10, by + 3, 1, 1, eye, true)
            let blush = Color(red: 244 / 255, green: 114 / 255, blue: 182 / 255).opacity(0.8)
            px(bx + 1, by + 5, 2, 1, blush, true)
            px(bx + 9, by + 5, 2, 1, blush, true)
            return
        }

        if activity == .dancing && appearance.eyewear == .none {
            px(bx + 2, by + 3, 1, 1, eye, true)
            px(bx + 3, by + 2, 1, 1, eye, true)
            px(bx + 4, by + 3, 1, 1, eye, true)
            px(bx + 8, by + 3, 1, 1, eye, true)
            px(bx + 9, by + 2, 1, 1, eye, true)
            px(bx + 10, by + 3, 1, 1, eye, true)
            let blush = Color(red: 251 / 255, green: 146 / 255, blue: 60 / 255).opacity(0.75)
            px(bx + 1, by + 5, 2, 1, blush, true)
            px(bx + 9, by + 5, 2, 1, blush, true)
            return
        }

        if activity == .dizzy {
            if tick % 2 == 0 {
                px(bx + 2, by + 2, 1, 1, eye, true)
                px(bx + 4, by + 2, 1, 1, eye, true)
                px(bx + 3, by + 3, 1, 1, eye, true)
                px(bx + 2, by + 4, 1, 1, eye, true)
                px(bx + 4, by + 4, 1, 1, eye, true)
                px(bx + 8, by + 2, 1, 1, eye, true)
                px(bx + 10, by + 2, 1, 1, eye, true)
                px(bx + 9, by + 3, 1, 1, eye, true)
                px(bx + 8, by + 4, 1, 1, eye, true)
                px(bx + 10, by + 4, 1, 1, eye, true)
            } else {
                px(bx + 2, by + 2, 2, 1, eye, true)
                px(bx + 3, by + 3, 2, 1, eye, true)
                px(bx + 8, by + 3, 2, 1, eye, true)
                px(bx + 9, by + 2, 2, 1, eye, true)
            }
            return
        }

        if activity == .sweating {
            px(bx + 2, by + 2, 2, 2, eye, true)
            px(bx + 8, by + 2, 2, 2, eye, true)
            return
        }

        if activity == .focusing {
            px(bx + 2, by + 2, 2, 2, eye, true)
            px(bx + 8, by + 2, 2, 2, eye, true)
            return
        }

        if activity == .sitting && phase >= 10 && phase <= 15 && appearance.eyewear == .none {
            // Expressão relaxada aproveitando a vista no status
            px(bx + 2, by + 3, 1, 1, eye, true)
            px(bx + 3, by + 2, 1, 1, eye, true)
            px(bx + 4, by + 3, 1, 1, eye, true)
            px(bx + 8, by + 3, 1, 1, eye, true)
            px(bx + 9, by + 2, 1, 1, eye, true)
            px(bx + 10, by + 3, 1, 1, eye, true)
            return
        }

        if activity == .coding && appearance.eyewear == .none {
            px(bx + 2, by + 3, 1, 1, eye, true)
            px(bx + 3, by + 2, 1, 1, eye, true)
            px(bx + 4, by + 3, 1, 1, eye, true)
            px(bx + 8, by + 3, 1, 1, eye, true)
            px(bx + 9, by + 2, 1, 1, eye, true)
            px(bx + 10, by + 3, 1, 1, eye, true)
            return
        }

        if appearance.hat == .headphones && activity == .idle && appearance.eyewear == .none {
            px(bx + 2, by + 3, 2, 1, eye, true)
            px(bx + 8, by + 3, 2, 1, eye, true)
            let blush = Color(red: 235 / 255, green: 100 / 255, blue: 92 / 255)
            px(bx + 2, by + 4, 2, 1, blush, true)
            px(bx + 8, by + 4, 2, 1, blush, true)
            return
        }

        if appearance.hat == .chefHat && activity == .thinking && appearance.eyewear == .none {
            px(bx + 2, by + 2, 1, 2, eye, true)
            px(bx + 8, by + 3, 1, 2, eye, true)
            px(bx + 8, by + 1, 2, 1, eye, true)
            return
        }

        let gazeShift = (activity == .hanging && phase >= 9 && phase <= 13 && appearance.eyewear == .none) ? 1 : 0
        px(bx + 2 + gazeShift, by + 2, 1, 2, eye, true)
        if activity == .delegating {
            px(bx + 8, by + 3, 2, 1, eye, true)
            px(bx + 9, by + 2, 1, 1, eye, true)
        } else {
            px(bx + 9 + gazeShift, by + 2, 1, 2, eye, true)
        }
    }

    // MARK: Óculos & Rosto

    private func drawEyewear(
        bx: Int,
        by: Int,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        switch appearance.eyewear {
        case .none:
            break
        case .glasses:
            let frame = Color(red: 28 / 255, green: 32 / 255, blue: 40 / 255)
            let lens = Color.white.opacity(0.32)
            px(bx, by + 1, 5, 1, frame, true)
            px(bx, by + 4, 5, 1, frame, true)
            px(bx, by + 2, 1, 2, frame, true)
            px(bx + 4, by + 2, 1, 2, frame, true)
            px(bx + 1, by + 2, 3, 2, lens, true)

            px(bx + 5, by + 2, 2, 1, frame, true)

            px(bx + 7, by + 1, 5, 1, frame, true)
            px(bx + 7, by + 4, 5, 1, frame, true)
            px(bx + 7, by + 2, 1, 2, frame, true)
            px(bx + 11, by + 2, 1, 2, frame, true)
            px(bx + 8, by + 2, 3, 2, lens, true)

        case .sunglasses:
            let dark = Color(red: 14 / 255, green: 16 / 255, blue: 21 / 255)
            let glint = Color.white.opacity(0.84)
            px(bx, by + 1, 12, 1, dark, true)
            px(bx, by + 2, 5, 2, dark, true)
            px(bx + 1, by + 4, 3, 1, dark, true)
            px(bx + 7, by + 2, 5, 2, dark, true)
            px(bx + 8, by + 4, 3, 1, dark, true)
            px(bx + 1, by + 2, 1, 1, glint, true)
            px(bx + 2, by + 3, 1, 1, glint, true)
            px(bx + 8, by + 2, 1, 1, glint, true)
            px(bx + 9, by + 3, 1, 1, glint, true)

        case .visor:
            let rim = Color(red: 26 / 255, green: 30 / 255, blue: 40 / 255)
            let cyan = Color(red: 56 / 255, green: 217 / 255, blue: 248 / 255)
            px(bx - 1, by + 1, 14, 4, rim, true)
            px(bx, by + 2, 12, 2, cyan, true)
            px(bx + 1, by + 2, 3, 1, .white.opacity(0.85), true)

        case .goggles:
            // Referências 9 e 10: óculos de proteção de cientista com aro escuro e lente azulada
            let rim = Color(red: 40 / 255, green: 44 / 255, blue: 52 / 255)
            let lens = Color(red: 186 / 255, green: 230 / 255, blue: 253 / 255).opacity(0.45)
            px(bx - 1, by + 1, 14, 1, rim, true)
            px(bx - 1, by + 2, 1, 2, rim, true)
            px(bx + 12, by + 2, 1, 2, rim, true)
            px(bx, by + 4, 5, 1, rim, true)
            px(bx + 7, by + 4, 5, 1, rim, true)
            px(bx + 5, by + 2, 2, 2, rim, true)
            px(bx + 1, by + 2, 3, 2, lens, true)
            px(bx + 8, by + 2, 3, 2, lens, true)

        case .monocle:
            // Lupa/monóculo dourado sobre o olho direito + correntinha
            let gold = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            let lens = Color(red: 125 / 255, green: 211 / 255, blue: 252 / 255).opacity(0.45)
            px(bx + 7, by + 1, 5, 1, gold, true)
            px(bx + 7, by + 4, 5, 1, gold, true)
            px(bx + 7, by + 2, 1, 2, gold, true)
            px(bx + 11, by + 2, 1, 2, gold, true)
            px(bx + 8, by + 2, 3, 2, lens, true)
            px(bx + 11, by + 5, 1, 2, gold.opacity(0.85), true)

        case .vrHeadset:
            let shell = Color(red: 24 / 255, green: 27 / 255, blue: 34 / 255)
            let strap = Color(red: 52 / 255, green: 58 / 255, blue: 70 / 255)
            let glow = Color(red: 167 / 255, green: 139 / 255, blue: 250 / 255)
            px(bx - 1, by + 2, 1, 2, strap, true)
            px(bx + 12, by + 2, 1, 2, strap, true)
            px(bx, by + 1, 12, 4, shell, true)
            px(bx + 1, by + 2, 4, 1, glow, true)
            px(bx + 7, by + 2, 4, 1, Color(red: 56 / 255, green: 217 / 255, blue: 248 / 255), true)

        case .eyePatch:
            let black = Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255)
            px(bx, by + 1, 6, 1, black, true)
            px(bx + 1, by + 2, 4, 3, black, true)
            px(bx + 6, by + 1, 5, 1, black.opacity(0.85), true)
        }
    }

    // MARK: Chapéus & Acessórios de Cabeça

    private func drawHat(
        tick: Int,
        bx: Int,
        by: Int,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let main = appearance.hatColor.color
        let shade = appearance.hatColor.shade

        switch appearance.hat {
        case .none:
            break
        case .cap:
            px(bx + 1, by - 3, 10, 1, main, true)
            px(bx, by - 2, 12, 2, main, true)
            px(bx, by - 1, 15, 1, shade, true)
            px(bx + 4, by - 2, 2, 1, .white.opacity(0.85), true)
        case .backwardsCap:
            px(bx + 1, by - 3, 10, 1, main, true)
            px(bx, by - 2, 12, 2, main, true)
            px(bx - 3, by - 1, 15, 1, shade, true)
            px(bx + 5, by - 2, 2, 1, .white.opacity(0.78), true)
        case .beanie:
            px(bx + 5, by - 5, 2, 2, .white.opacity(0.94), true)
            px(bx + 2, by - 3, 8, 1, main, true)
            px(bx, by - 2, 12, 2, main, true)
            px(bx - 1, by - 1, 14, 1, shade, true)
        case .headphones:
            px(bx + 2, by - 3, 8, 1, shade, true)
            px(bx + 1, by - 2, 10, 1, main, true)
            px(bx, by - 1, 2, 2, main, true)
            px(bx + 10, by - 1, 2, 2, main, true)
            px(bx - 1, by + 1, 2, 4, main, true)
            px(bx - 2, by + 2, 1, 2, shade, true)
            px(bx + 11, by + 1, 2, 4, main, true)
            px(bx + 13, by + 2, 1, 2, shade, true)
            if activity == .idle || activity == .walking {
                let noteY = (tick % 6 < 3) ? 0 : -1
                let noteGold = Color(red: 245 / 255, green: 205 / 255, blue: 86 / 255)
                px(bx + 4, by - 7 + noteY, 2, 1, noteGold, false)
                px(bx + 4, by - 6 + noteY, 1, 2, noteGold, false)
                px(bx + 8, by - 5 - noteY, 1, 1, noteGold.opacity(0.85), false)
            }
        case .wizardHat:
            let band = Color(red: 244 / 255, green: 229 / 255, blue: 184 / 255)
            px(bx - 1, by - 1, 14, 1, shade, true)
            px(bx + 1, by - 2, 10, 1, band, true)
            px(bx + 2, by - 4, 8, 2, main, true)
            px(bx + 3, by - 6, 6, 2, main, true)
            px(bx + 4, by - 7, 4, 1, main, true)
            px(bx + 3, by - 8, 2, 1, main, true)
        case .chefHat:
            let white = Color(red: 248 / 255, green: 246 / 255, blue: 242 / 255)
            let cream = Color(red: 225 / 255, green: 217 / 255, blue: 205 / 255)
            px(bx + 1, by - 1, 10, 1, cream, true)
            px(bx + 1, by - 3, 10, 2, white, true)
            px(bx, by - 5, 12, 2, white, true)
            px(bx + 1, by - 6, 3, 1, white, true)
            px(bx + 5, by - 7, 3, 2, white, true)
            px(bx + 9, by - 6, 3, 1, white, true)
            px(bx + 1, by - 4, 2, 2, cream.opacity(0.6), true)
        case .detectiveHat:
            // Referência Sticker #1: fedora preto com fita marrom
            let hatBlack = Color(red: 24 / 255, green: 26 / 255, blue: 31 / 255)
            let bandBrown = Color(red: 132 / 255, green: 84 / 255, blue: 42 / 255)
            px(bx - 2, by - 1, 16, 1, hatBlack, true)
            px(bx + 1, by - 2, 10, 1, bandBrown, true)
            px(bx + 2, by - 4, 8, 2, hatBlack, true)
            px(bx + 3, by - 5, 6, 1, hatBlack, true)
        case .cowboyHat:
            // Referência Sticker #6: chapéu de cowboy marrom com aba larga
            let brown = Color(red: 120 / 255, green: 72 / 255, blue: 32 / 255)
            let darkBrown = Color(red: 78 / 255, green: 44 / 255, blue: 18 / 255)
            px(bx - 3, by - 2, 2, 1, brown, true)
            px(bx + 13, by - 2, 2, 1, brown, true)
            px(bx - 2, by - 1, 16, 1, brown, true)
            px(bx + 1, by - 2, 10, 1, darkBrown, true)
            px(bx + 2, by - 4, 8, 2, brown, true)
            px(bx + 3, by - 5, 2, 1, brown, true)
            px(bx + 7, by - 5, 2, 1, brown, true)
        case .racingHelmet:
            // Referência Sticker #8: capacete de corrida F1 com viseira aberta
            let stripe = Color.white.opacity(0.92)
            px(bx + 1, by - 3, 10, 1, main, true)
            px(bx, by - 2, 12, 2, main, true)
            px(bx + 5, by - 3, 2, 3, stripe, true)
            px(bx - 1, by, 1, 5, shade, true)
            px(bx + 12, by, 1, 5, shade, true)
            px(bx, by + 5, 12, 1, shade, true)
        case .catEars:
            // Referência Sticker #10: orelhinhas fofas no topo da cabeça
            let ear = appearance.bodyColor.color
            let inner = Color(red: 248 / 255, green: 240 / 255, blue: 244 / 255)
            px(bx, by - 3, 3, 3, ear, true)
            px(bx + 1, by - 2, 1, 2, inner, true)
            px(bx + 9, by - 3, 3, 3, ear, true)
            px(bx + 10, by - 2, 1, 2, inner, true)
        case .vikingHelmet:
            let steel = Color(red: 132 / 255, green: 142 / 255, blue: 158 / 255)
            let darkSteel = Color(red: 78 / 255, green: 86 / 255, blue: 98 / 255)
            let horn = Color(red: 247 / 255, green: 238 / 255, blue: 214 / 255)
            px(bx + 2, by - 3, 8, 2, steel, true)
            px(bx, by - 1, 12, 1, darkSteel, true)
            px(bx + 5, by - 3, 2, 3, darkSteel, true)
            // Chifres laterais
            px(bx - 2, by - 2, 2, 2, horn, true)
            px(bx - 3, by - 4, 2, 2, horn, true)
            px(bx + 12, by - 2, 2, 2, horn, true)
            px(bx + 13, by - 4, 2, 2, horn, true)
        case .halo:
            let gold = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            let lift = (tick % 6 < 3) ? 0 : -1
            px(bx + 2, by - 5 + lift, 8, 1, gold, false)
            px(bx + 1, by - 4 + lift, 1, 1, gold, false)
            px(bx + 10, by - 4 + lift, 1, 1, gold, false)
            px(bx + 2, by - 3 + lift, 8, 1, gold.opacity(0.85), false)
        case .antenna:
            let silver = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255)
            let tip: Color = (tick % 4 < 2) ? .antigravityMint : Color(red: 56 / 255, green: 232 / 255, blue: 255 / 255)
            px(bx + 5, by - 4, 2, 4, silver, true)
            px(bx + 4, by - 6, 4, 2, tip, true)
        case .crown:
            let gold = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            let darkGold = Color(red: 202 / 255, green: 138 / 255, blue: 4 / 255)
            px(bx + 1, by - 4, 2, 3, gold, true)
            px(bx + 5, by - 5, 2, 4, gold, true)
            px(bx + 9, by - 4, 2, 3, gold, true)
            px(bx + 1, by - 2, 10, 2, gold, true)
            px(bx + 1, by - 1, 10, 1, darkGold, true)
            px(bx + 5, by - 2, 2, 1, Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255), true)
        }
    }

    // MARK: Extras de Fundo (Capa, Mochila, Vela do Barco)

    private func drawBackgroundExtra(
        tick: Int,
        bx: Int,
        by: Int,
        hidesVehicle: Bool,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let accent = appearance.hatColor.color
        let accentShade = appearance.hatColor.shade

        switch appearance.extra {
        case .cape:
            let wave = tick % 4 < 2 ? 0 : -1
            px(bx - 3 + wave, by + 2, 3, 6, accent, true)
            px(bx - 5 + wave, by + 5, 3, 4, accentShade, true)
        case .backpack:
            px(bx - 4, by + 2, 4, 5, accent, true)
            px(bx - 4, by + 5, 4, 2, accentShade, true)
            px(bx - 3, by + 1, 2, 1, accentShade, true)
        case .vikingBoat:
            guard !hidesVehicle else { break }
            // Referência Sticker #7: mastro e vela listrada rosa/branco atrás do mascote
            let mast = Color(red: 112 / 255, green: 72 / 255, blue: 32 / 255)
            let pinkSail = Color(red: 196 / 255, green: 108 / 255, blue: 158 / 255)
            let creamSail = Color(red: 250 / 255, green: 244 / 255, blue: 238 / 255)
            let billow = tick % 6 < 3 ? 0 : 1
            px(bx + 13, by - 4, 1, 12, mast, true)
            px(bx + 11, by - 3, 7 + billow, 2, pinkSail, true)
            px(bx + 12, by - 1, 7 + billow, 2, creamSail, true)
            px(bx + 11, by + 1, 6 + billow, 2, pinkSail, true)
            px(bx + 12, by + 3, 5, 1, creamSail, true)
        default:
            break
        }
    }

    // MARK: Extras Frontais (Jaleco, Skate, F1, Barco, Coração, Bola, Faísca, Laço, Gravata...)

    private func drawForegroundExtra(
        tick: Int,
        bx: Int,
        by: Int,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let accent = appearance.hatColor.color
        let accentShade = appearance.hatColor.shade

        let hidesProps = activity == .parachuting
            || activity == .hanging
            || activity == .sitting
            || activity == .angry
            || activity == .sweating
            || activity == .lowBattery
            || activity == .sleeping
            || activity == .petting
            || activity == .dizzy
            || activity == .focusing
            || activity == .shooting
            || activity == .dancing

        switch appearance.extra {
        case .none, .cape, .backpack:
            break

        case .labCoat:
            // Referências 9 & 10: jaleco branco com abertura e bolsinho
            let white = Color(red: 242 / 255, green: 244 / 255, blue: 248 / 255)
            let coatShade = Color(red: 204 / 255, green: 211 / 255, blue: 222 / 255)
            px(bx, by + 5, 5, 3, white, true)
            px(bx + 7, by + 5, 5, 3, white, true)
            px(bx + 5, by + 6, 2, 2, coatShade, true)
            px(bx + 8, by + 6, 2, 1, coatShade, true)

        case .skateboard:
            guard !hidesProps else { break }
            // Referência Sticker #2: skate com deck roxo/escuro + rodinhas amarelas
            let deck = Color(red: 46 / 255, green: 34 / 255, blue: 62 / 255)
            let stripe = Color.white.opacity(0.9)
            let wheel = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            let wheelRim = Color(red: 202 / 255, green: 138 / 255, blue: 4 / 255)
            px(bx - 2, by + 9, 16, 1, stripe, true)
            px(bx - 1, by + 10, 14, 1, deck, true)
            let spin = tick % 2 == 0
            px(bx + 1, by + 11, 2, 2, spin ? wheel : wheelRim, true)
            px(bx + 9, by + 11, 2, 2, spin ? wheelRim : wheel, true)

        case .raceCar:
            guard !hidesProps else { break }
            // Referência Sticker #8: Fórmula 1 branco/preto envolvendo o mascote
            let carWhite = Color(red: 242 / 255, green: 244 / 255, blue: 248 / 255)
            let carBlack = Color(red: 24 / 255, green: 27 / 255, blue: 34 / 255)
            let trim = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
            // Aerofólio traseiro, chassi longo e bico dianteiro
            px(bx - 6, by + 5, 2, 3, carBlack, true)
            px(bx - 4, by + 6, 20, 2, carWhite, true)
            px(bx - 2, by + 5, 14, 1, carBlack, true)
            px(bx + 12, by + 6, 7, 1, carWhite, true)
            px(bx + 16, by + 7, 5, 1, trim, true)
            // Rodas F1
            let spin = tick % 2 == 0
            px(bx - 3, by + 7, 4, 3, carBlack, true)
            px(bx - 2, by + 8, 2, 1, spin ? .gray : .white.opacity(0.75), true)
            px(bx + 11, by + 7, 4, 3, carBlack, true)
            px(bx + 12, by + 8, 2, 1, spin ? .white.opacity(0.75) : .gray, true)
            // Faísca de escape atrás quando andando
            if activity == .walking && tick % 2 == 0 {
                px(bx - 8, by + 7, 2, 1, .memoryAmber, false)
            }

        case .vikingBoat:
            guard !hidesProps else { break }
            // Referência Sticker #7: casco de madeira + ondas azuis embaixo
            let wood = Color(red: 138 / 255, green: 92 / 255, blue: 38 / 255)
            let darkWood = Color(red: 86 / 255, green: 54 / 255, blue: 22 / 255)
            let waveA = Color(red: 125 / 255, green: 211 / 255, blue: 252 / 255)
            let waveB = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)
            px(bx - 4, by + 5, 2, 2, wood, true)
            px(bx + 14, by + 5, 2, 2, wood, true)
            px(bx - 3, by + 6, 18, 2, wood, true)
            px(bx - 2, by + 8, 16, 2, darkWood, true)
            let ripple = tick % 4 < 2 ? 0 : 1
            px(bx - 4 + ripple, by + 10, 20, 1, waveA, false)
            px(bx - 3 - ripple, by + 11, 18, 1, waveB, false)

        case .bowtie:
            px(bx + 4, by + 6, 1, 2, accent, true)
            px(bx + 5, by + 6, 2, 1, accentShade, true)
            px(bx + 7, by + 6, 1, 2, accent, true)

        case .scarf:
            let wave = tick % 4 < 2 ? 0 : 1
            px(bx, by + 6, 12, 2, accent, true)
            px(bx + 1, by + 7, 3, 1, accentShade, true)
            px(bx - 2, by + 7 + wave, 2, 3, accent, true)

        case .goldChain:
            let gold = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            let shine = Color.white.opacity(0.9)
            px(bx + 2, by + 5, 2, 1, gold, true)
            px(bx + 4, by + 6, 4, 1, gold, true)
            px(bx + 8, by + 5, 2, 1, gold, true)
            px(bx + 5, by + 7, 2, 2, gold, true)
            if tick % 6 < 2 {
                px(bx + 5, by + 7, 1, 1, shine, true)
            }

        case .heart:
            // Referência Sticker #4: coração vermelho pixel art flutuando acima da mão
            guard activity != .coding && !hidesProps else { break }
            let red = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
            let pulse = (tick % 6 < 3) ? 0 : -1
            let hx = bx + 13
            let hy = by - 3 + pulse
            px(hx, hy, 2, 1, red, false)
            px(hx + 3, hy, 2, 1, red, false)
            px(hx, hy + 1, 5, 2, red, false)
            px(hx + 1, hy + 3, 3, 1, red, false)
            px(hx + 2, hy + 4, 1, 1, red, false)

        case .soccerBall:
            // Referência Sticker #5: bola de futebol preta e branca quicando na frente
            guard !hidesProps else { break }
            let bounce = (tick % 4 == 1) ? -1 : 0
            let sx = bx + 15
            let sy = by + 6 + bounce
            let white = Color.white.opacity(0.95)
            let black = Color(red: 20 / 255, green: 22 / 255, blue: 26 / 255)
            px(sx, sy, 4, 4, white, false)
            px(sx + 1, sy, 2, 1, black, false)
            px(sx, sy + 2, 1, 2, black, false)
            px(sx + 2, sy + 2, 2, 1, black, false)

        case .sparkler:
            // Referência Sticker #3: vareta com faíscas brilhando
            guard activity != .coding && activity != .celebrating && !hidesProps else { break }
            let stick = Color(red: 36 / 255, green: 38 / 255, blue: 44 / 255)
            let sparkA = Color.white.opacity(0.95)
            let sparkB = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            px(bx + 14, by + 4, 4, 1, stick, true)
            let f = tick % 3
            px(bx + 18, by + 3, 2, 2, sparkA, true)
            px(bx + 17 + f, by + 1, 1, 1, sparkB, true)
            px(bx + 20, by + 2 + (f % 2), 1, 1, sparkB, true)
            px(bx + 19 - (f % 2), by + 6, 1, 1, sparkA, true)
            px(bx + 21, by + 4, 1, 1, sparkB, true)

        case .lasso:
            // Referência Sticker #6: laço dourado girando acima da mão
            guard activity != .coding && !hidesProps else { break }
            let rope = Color(red: 217 / 255, green: 162 / 255, blue: 72 / 255)
            let sway = (tick % 4 < 2) ? 0 : 1
            px(bx + 14, by - 1, 1, 3, rope, true)
            px(bx + 12 + sway, by - 5, 6, 1, rope, false)
            px(bx + 11 + sway, by - 4, 1, 2, rope, false)
            px(bx + 18 + sway, by - 4, 1, 2, rope, false)
            px(bx + 12 + sway, by - 2, 6, 1, rope, false)
        }
    }

    // MARK: Paraquedas & Props de Atividade

    private func drawParachute(
        bx: Int,
        by: Int,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        let blue = Color(red: 43 / 255, green: 86 / 255, blue: 158 / 255)
        let cream = Color(red: 247 / 255, green: 234 / 255, blue: 204 / 255)
        let cord = Color(red: 24 / 255, green: 26 / 255, blue: 32 / 255)

        px(bx - 1, by - 11, 14, 1, blue, true)
        px(bx - 3, by - 10, 18, 2, blue, true)
        px(bx - 4, by - 8, 20, 2, blue, true)
        px(bx + 2, by - 10, 8, 2, cream, true)
        px(bx + 1, by - 8, 10, 1, cream, true)

        px(bx - 3, by - 6, 1, 3, cord, true)
        px(bx - 2, by - 3, 1, 4, cord, true)
        px(bx + 1, by - 6, 1, 6, cord, true)
        px(bx + 10, by - 6, 1, 6, cord, true)
        px(bx + 14, by - 6, 1, 3, cord, true)
        px(bx + 13, by - 3, 1, 4, cord, true)
    }

    private func drawActivityProps(
        tick: Int,
        bx: Int,
        by: Int,
        px: (_ col: Int, _ row: Int, _ w: Int, _ h: Int, _ color: Color, _ bob: Bool) -> Void
    ) {
        switch activity {
        case .coding:
            let mug = Color(red: 245 / 255, green: 232 / 255, blue: 206 / 255)
            let mugShade = Color(red: 205 / 255, green: 185 / 255, blue: 152 / 255)
            let coffee = Color(red: 52 / 255, green: 28 / 255, blue: 16 / 255)
            let steam = Color(red: 240 / 255, green: 212 / 255, blue: 164 / 255)

            px(bx - 6, by + 2, 4, 4, mug, true)
            px(bx - 6, by + 2, 1, 4, mugShade, true)
            px(bx - 5, by + 2, 2, 1, coffee, true)
            let steamShift = tick % 3
            px(bx - 5, by - steamShift, 1, 1, steam.opacity(0.85), false)
            px(bx - 3, by - 1 - ((steamShift + 1) % 2), 1, 1, steam.opacity(0.75), false)

            let laptopDark = Color(red: 26 / 255, green: 28 / 255, blue: 32 / 255)
            let laptopMid = Color(red: 46 / 255, green: 50 / 255, blue: 58 / 255)
            px(bx + 11, by + 9, 8, 1, laptopDark, false)
            px(bx + 14, by + 3, 9, 6, laptopDark, false)
            px(bx + 15, by + 3, 8, 1, laptopMid, false)
            let glow = (tick % 4 < 2) ? 0.92 : 0.65
            px(bx + 17, by + 5, 1, 1, .white.opacity(glow), false)
            px(bx + 19, by + 5, 1, 1, .white.opacity(glow), false)
            px(bx + 18, by + 6, 1, 1, .white.opacity(glow), false)

        case .thinking:
            if appearance.hat == .chefHat {
                let pan = Color(red: 26 / 255, green: 29 / 255, blue: 34 / 255)
                let panLight = Color(red: 64 / 255, green: 70 / 255, blue: 80 / 255)
                let sizzle = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
                px(bx + 13, by + 5, 3, 1, pan, true)
                px(bx + 16, by + 4, 6, 2, pan, true)
                px(bx + 17, by + 6, 4, 1, panLight, true)
                let s = tick % 3
                px(bx + 17, by + 1 + s, 1, 1, sizzle, false)
                px(bx + 20, by + 2 - (s % 2), 1, 1, sizzle, false)
                px(bx + 18, by - 1 + (s % 2), 1, 1, .claudeOrange, false)
            } else {
                let active = tick % 4
                px(bx + 3, by - 3, 1, 1, .white.opacity(active >= 1 ? 0.92 : 0.25), false)
                px(bx + 6, by - 3, 1, 1, .white.opacity(active >= 2 ? 0.92 : 0.25), false)
                px(bx + 9, by - 3, 1, 1, .white.opacity(active >= 3 ? 0.92 : 0.25), false)
            }

        case .reading:
            let rim = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255)
            let glass = Color(red: 125 / 255, green: 211 / 255, blue: 252 / 255).opacity(0.68)
            px(bx + 14, by + 1, 4, 4, rim, true)
            px(bx + 15, by + 2, 2, 2, glass, true)
            px(bx + 13, by + 5, 1, 2, rim, true)

        case .asking:
            let badge = Color.memoryAmber
            let pulseY = tick % 2 == 0 ? 0 : 1
            px(bx + 5, by - 6 + pulseY, 2, 2, badge, false)
            px(bx + 5, by - 3 + pulseY, 2, 1, badge, false)

        case .delegating:
            let wood = Color(red: 88 / 255, green: 56 / 255, blue: 38 / 255)
            let gold = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            px(bx + 15, by, 1, 1, wood, true)
            px(bx + 16, by - 1, 1, 1, wood, true)
            px(bx + 17, by - 2, 1, 1, wood, true)
            let sparkle = tick % 2 == 0
            px(bx + 17, by - 5, 3, 1, gold, false)
            px(bx + 18, by - 6, 1, 3, gold, false)
            if sparkle {
                px(bx + 15, by - 7, 1, 1, gold.opacity(0.8), false)
                px(bx + 21, by - 4, 1, 1, .white.opacity(0.9), false)
                px(bx + 20, by - 7, 1, 1, .antigravityMint, false)
            }

        case .celebrating:
            let remote = Color(red: 36 / 255, green: 40 / 255, blue: 48 / 255)
            let redBtn = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
            px(bx + 13, by + 5, 3, 2, remote, true)
            px(bx + 14, by + 4, 1, 1, redBtn, true)

            let lift = (tick % 6 < 3) ? -1 : 0
            let rx = bx + 19
            let ry = by - 5 + lift
            let navy = Color(red: 32 / 255, green: 72 / 255, blue: 146 / 255)
            let white = Color(red: 244 / 255, green: 247 / 255, blue: 252 / 255)
            let cyan = Color(red: 125 / 255, green: 211 / 255, blue: 252 / 255)
            let flameA = Color(red: 249 / 255, green: 115 / 255, blue: 22 / 255)
            let flameB = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)

            px(rx + 2, ry, 1, 1, navy, false)
            px(rx + 1, ry + 1, 3, 2, navy, false)
            px(rx + 1, ry + 3, 3, 5, white, false)
            px(rx + 2, ry + 4, 1, 2, cyan, false)
            px(rx, ry + 6, 1, 3, navy, false)
            px(rx + 4, ry + 6, 1, 3, navy, false)
            px(rx + 1, ry + 8, 3, 1, remote, false)
            px(rx + 2, ry + 9, 1, 2, flameA, false)
            let flicker = tick % 2
            px(rx + 1, ry + 10 + flicker, 1, 1, flameB, false)
            px(rx + 3, ry + 11 - flicker, 1, 1, flameB, false)

        case .angry:
            // Símbolo de veia saltada (💢) pulsando + vaporzinho de raiva em cima da cabeça
            let red = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
            let pop = tick % 4 < 2 ? 0 : -1
            let ax = bx + 13
            let ay = by - 3 + pop
            px(ax, ay, 2, 1, red, false)
            px(ax + 3, ay, 2, 1, red, false)
            px(ax + 1, ay + 1, 1, 1, red, false)
            px(ax + 3, ay + 1, 1, 1, red, false)
            px(ax, ay + 3, 2, 1, red, false)
            px(ax + 3, ay + 3, 2, 1, red, false)
            px(ax + 1, ay + 2, 1, 1, red, false)
            px(ax + 3, ay + 2, 1, 1, red, false)

            let steam = Color.white.opacity(tick % 4 < 2 ? 0.72 : 0.42)
            let drift = tick % 3
            px(bx + 2, by - 3 - drift, 2, 1, steam, false)
            px(bx + 8, by - 4 - ((drift + 1) % 3), 2, 1, steam, false)

        case .sweating:
            // Gotinhas de suor azul ciano + mini leque abanando
            let drop = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)
            let fall = tick % 3
            px(bx + 1, by + 1 + fall, 1, 2, drop, false)
            px(bx + 10, by + ((fall + 1) % 3), 1, 2, drop, false)
            let fanPaper = Color.white.opacity(0.92)
            let fanStick = Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255)
            let tilt = tick % 2
            px(bx + 14, by + 3, 1, 2, fanStick, true)
            px(bx + 13, by + tilt, 4, 3, fanPaper, true)

        case .lowBattery:
            // Bateria vermelha crítica piscando
            let red = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
            let frame = Color.white.opacity(0.85)
            let bxPos = bx + 14
            let byPos = by + 2
            px(bxPos, byPos, 6, 4, frame, true)
            px(bxPos + 6, byPos + 1, 1, 2, frame, true)
            px(bxPos + 1, byPos + 1, 4, 2, Color.black.opacity(0.8), true)
            if tick % 4 < 2 {
                px(bxPos + 1, byPos + 1, 1, 2, red, true)
            }

        case .sleeping:
            // Letras "Zzz" subindo devagar
            let zColor = Color(red: 147 / 255, green: 197 / 255, blue: 253 / 255)
            let drift = tick % 4
            let zx = bx + 13
            let zy = by - 1 - drift
            px(zx, zy, 3, 1, zColor.opacity(0.95), false)
            px(zx + 1, zy + 1, 1, 1, zColor.opacity(0.95), false)
            px(zx, zy + 2, 3, 1, zColor.opacity(0.95), false)
            if tick % 6 < 4 {
                px(zx + 4, zy - 4, 2, 1, zColor.opacity(0.65), false)
                px(zx + 4, zy - 2, 2, 1, zColor.opacity(0.65), false)
            }

        case .petting:
            // Coração vermelho saltando feliz acima da cabeça
            let red = Color(red: 244 / 255, green: 63 / 255, blue: 94 / 255)
            let rise = tick % 3
            let hx = bx + 4
            let hy = by - 7 - rise
            px(hx, hy, 2, 1, red, false)
            px(hx + 3, hy, 2, 1, red, false)
            px(hx, hy + 1, 5, 2, red, false)
            px(hx + 1, hy + 3, 3, 1, red, false)
            px(hx + 2, hy + 4, 1, 1, red, false)

        case .dizzy:
            // Estrelinhas amarelas girando ao redor da cabeça
            let star = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)
            let orbit = tick % 4
            let positions = [0, 4, 9, 5]
            let sxA = bx + 1 + positions[orbit]
            let sxB = bx + 1 + positions[(orbit + 2) % 4]
            px(sxA, by - 4, 2, 2, star, false)
            px(sxB, by - 6, 2, 1, Color.white.opacity(0.9), false)

        case .focusing:
            // Pontinho de foco Pomodoro brilhando ao lado
            let glow = tick % 4 < 2 ? Color.claudeOrange : Color.memoryAmber
            px(bx + 14, by + 1, 2, 2, glow, true)

        case .shooting:
            // Pistola de plasma retrô com recuo e clarão no cano + veia de raiva 💢
            let gunMetal = Color(red: 36 / 255, green: 42 / 255, blue: 54 / 255)
            let gunGrip = Color(red: 24 / 255, green: 27 / 255, blue: 34 / 255)
            let coreGlow = tick % 2 == 0
                ? Color(red: 56 / 255, green: 217 / 255, blue: 248 / 255)
                : Color(red: 251 / 255, green: 146 / 255, blue: 60 / 255)
            let muzzle = Color(red: 253 / 255, green: 224 / 255, blue: 71 / 255)
            let red = Color(red: 239 / 255, green: 68 / 255, blue: 68 / 255)
            let kick = tick % 2 == 0 ? 0 : -1
            let gx = bx + 13 + kick
            let gy = by + 2

            px(gx, gy + 1, 2, 3, gunGrip, true)
            px(gx + 1, gy, 6, 2, gunMetal, true)
            px(gx + 2, gy, 2, 1, coreGlow, true)
            if tick % 2 == 0 {
                px(gx + 7, gy, 2, 2, muzzle, true)
                px(gx + 9, gy, 1, 1, Color.white.opacity(0.95), true)
            }

            let pop = tick % 4 < 2 ? 0 : -1
            px(bx - 1, by - 4 + pop, 1, 1, red, false)
            px(bx + 1, by - 4 + pop, 1, 1, red, false)
            px(bx, by - 3 + pop, 1, 1, red, false)
            px(bx - 1, by - 2 + pop, 1, 1, red, false)
            px(bx + 1, by - 2 + pop, 1, 1, red, false)

        case .dancing:
            // Fones pixel art se ainda não estiver usando fones + notas musicais subindo
            if appearance.hat != .headphones {
                let band = Color(red: 36 / 255, green: 42 / 255, blue: 54 / 255)
                let pad = Color(red: 56 / 255, green: 189 / 255, blue: 248 / 255)
                px(bx + 1, by - 1, 10, 1, band, true)
                px(bx - 1, by + 1, 1, 4, pad, true)
                px(bx + 12, by + 1, 1, 4, pad, true)
            }
            let noteA = Color(red: 245 / 255, green: 205 / 255, blue: 86 / 255)
            let noteB = Color(red: 56 / 255, green: 217 / 255, blue: 248 / 255)
            let lift = tick % 4
            px(bx - 4, by - 2 - lift, 2, 1, noteA, false)
            px(bx - 4, by - 1 - lift, 1, 2, noteA, false)
            px(bx + 14, by - 4 - ((lift + 2) % 4), 2, 1, noteB, false)
            px(bx + 15, by - 3 - ((lift + 2) % 4), 1, 2, noteB, false)

        case .idle, .walking, .parachuting, .hanging, .sitting:
            break
        }
    }
}

// MARK: - Sprite dos Mini-Robôs Subagentes (Referências 2 e 3)

struct SubagentBotSprite: View {
    var style: SubagentBotStyle
    var parachuting: Bool = false
    var pixel: CGFloat = 2.4
    var animated: Bool = true

    private static let gridCols: CGFloat = 22
    private static let gridRows: CGFloat = 22

    var body: some View {
        if animated && !Preferences.reduceMotion {
            TimelineView(.periodic(from: .now, by: 0.24)) { context in
                let tick = abs(Int(context.date.timeIntervalSinceReferenceDate / 0.24))
                render(tick: tick)
            }
        } else {
            render(tick: 0)
        }
    }

    private func render(tick: Int) -> some View {
        Canvas { context, _ in
            let p = pixel
            let bob: CGFloat = parachuting
                ? CGFloat(sin(Double(tick) * 0.4) * 0.6)
                : ((tick % 4 == 0) ? -0.5 : 0)

            func px(_ col: Int, _ row: Int, _ w: Int = 1, _ h: Int = 1, _ color: Color) {
                let rect = CGRect(x: CGFloat(col) * p,
                                  y: CGFloat(row) * p + bob * p,
                                  width: CGFloat(w) * p,
                                  height: CGFloat(h) * p)
                context.fill(Path(rect), with: .color(color))
            }

            if !parachuting {
                let shadowRect = CGRect(x: 5 * p, y: 20 * p, width: 12 * p, height: 1.5 * p)
                context.fill(Path(ellipseIn: shadowRect), with: .color(.black.opacity(0.28)))
            } else {
                let blue = Color(red: 43 / 255, green: 86 / 255, blue: 158 / 255)
                let cream = Color(red: 247 / 255, green: 234 / 255, blue: 204 / 255)
                let cord = Color(red: 24 / 255, green: 26 / 255, blue: 32 / 255)
                px(5, 0, 12, 1, blue)
                px(3, 1, 16, 2, blue)
                px(7, 1, 8, 2, cream)
                px(5, 3, 1, 4, cord)
                px(16, 3, 1, 4, cord)
            }

            let outline = Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255)
            let bx = 5
            let by = 7

            switch style {
            case .cyanBot:
                let cream = Color(red: 235 / 255, green: 230 / 255, blue: 215 / 255)
                let creamShade = Color(red: 198 / 255, green: 192 / 255, blue: 175 / 255)
                let screen = Color(red: 28 / 255, green: 30 / 255, blue: 34 / 255)
                let cyan = Color(red: 56 / 255, green: 232 / 255, blue: 255 / 255)

                px(bx - 2, by + 2, 2, 1, outline)
                px(bx - 3, by + 2, 1, 1, cyan)
                px(bx + 12, by + 2, 2, 1, outline)
                px(bx + 14, by + 2, 1, 1, cyan)

                px(bx, by, 12, 7, outline)
                px(bx + 1, by + 1, 10, 5, cream)
                px(bx + 1, by + 1, 2, 5, creamShade)

                px(bx + 4, by + 2, 6, 3, screen)
                if tick % 12 != 11 {
                    px(bx + 5, by + 3, 1, 2, cyan)
                    px(bx + 8, by + 3, 1, 2, cyan)
                }

                px(bx + 2, by + 7, 8, 5, outline)
                px(bx + 3, by + 7, 6, 4, cream)
                px(bx + 3, by + 7, 2, 4, creamShade)
                px(bx + 3, by + 12, 2, 1, outline)
                px(bx + 7, by + 12, 2, 1, outline)

            case .crtBot:
                let beige = Color(red: 244 / 255, green: 236 / 255, blue: 204 / 255)
                let beigeShade = Color(red: 165 / 255, green: 152 / 255, blue: 122 / 255)
                let teal = Color(red: 29 / 255, green: 92 / 255, blue: 88 / 255)
                let yellow = Color(red: 250 / 255, green: 235 / 255, blue: 120 / 255)

                px(bx, by, 12, 8, outline)
                px(bx + 1, by + 1, 10, 6, beige)
                px(bx + 1, by + 1, 2, 6, beigeShade)
                px(bx - 1, by + 3, 1, 2, beigeShade)

                px(bx + 3, by + 2, 7, 4, teal)
                if tick % 10 != 9 {
                    px(bx + 4, by + 3, 1, 1, yellow)
                    px(bx + 8, by + 3, 1, 1, yellow)
                }
                px(bx + 5, by + 4, 1, 1, yellow)
                px(bx + 7, by + 4, 1, 1, yellow)
                px(bx + 5, by + 5, 3, 1, yellow)

                px(bx + 2, by + 8, 8, 4, outline)
                px(bx + 3, by + 8, 6, 3, beige)
                px(bx + 3, by + 8, 2, 3, beigeShade)
                px(bx + 3, by + 12, 1, 1, outline)
                px(bx + 8, by + 12, 1, 1, outline)
            }

            if !parachuting && tick % 4 < 2 {
                px(bx + 12, by - 1, 1, 1, .antigravityMint)
            }
        }
        .frame(width: Self.gridCols * pixel, height: Self.gridRows * pixel)
    }
}

import AppKit

/// Efeitos sonoros leves do macOS para feedback opcional do mascote e Pomodoro.
@MainActor
enum MascotSoundEffect {
    case jump
    case angry
    case complete
    case reminder
    case pomodoroEnd
    case pet
    case laser

    static func play(_ effect: MascotSoundEffect) {
        guard Preferences.mascotSoundsEnabled else { return }
        let name: NSSound.Name
        let volume: Float
        switch effect {
        case .jump:
            name = "Pop"
            volume = 0.24
        case .angry:
            name = "Basso"
            volume = 0.28
        case .complete:
            name = "Glass"
            volume = 0.26
        case .reminder:
            name = "Tink"
            volume = 0.28
        case .pomodoroEnd:
            name = "Hero"
            volume = 0.32
        case .pet:
            name = "Purr"
            volume = 0.20
        case .laser:
            name = "Morse"
            volume = 0.26
        }
        guard let sound = NSSound(named: name) else { return }
        sound.volume = volume
        sound.play()
    }
}

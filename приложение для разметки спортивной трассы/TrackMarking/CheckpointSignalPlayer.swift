import AVFoundation
import Foundation

/// Воспроизводит отдельный звуковой сигнал для каждой достигнутой временной точки.
@MainActor
final class CheckpointSignalPlayer: NSObject, AVAudioPlayerDelegate {
    private let session = AVAudioSession.sharedInstance()
    private var player: AVAudioPlayer?
    // Количество сигналов, которые ещё предстоит запустить.
    private var pendingCount = 0
    private var sessionActive = false
    private var interrupted = false
    private var observer: NSObjectProtocol?

    override init() {
        super.init()
        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] notification in
            guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            Task { @MainActor [weak self] in self?.handleInterruption(type) }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        player?.stop()
        if sessionActive { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
    }

    /// Добавляет сигналы в очередь. Один пакет GPS может пересечь несколько точек.
    func enqueue(_ count: Int) {
        pendingCount += count
        playNext()
    }

    // Следующий сигнал стартует после завершения предыдущего.
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        playNext()
    }

    /// Включает аудиосеанс по необходимости и запускает очередной тон.
    private func playNext() {
        guard !interrupted, player?.isPlaying != true else { return }
        guard pendingCount > 0 else {
            deactivateSession()
            return
        }

        do {
            if !sessionActive {
                try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
                try session.setActive(true)
                sessionActive = true
            }
            if player == nil {
                let tone = try AVAudioPlayer(data: Self.tone)
                tone.delegate = self
                player = tone
            }
            player?.currentTime = 0
            if player?.play() == true {
                pendingCount -= 1
            } else {
                deactivateSession()
            }
        } catch {
            deactivateSession()
        }
    }

    private func deactivateSession() {
        guard sessionActive else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        sessionActive = false
    }

    // Системное прерывание приостанавливает очередь до разрешения воспроизведения.
    private func handleInterruption(_ type: AVAudioSession.InterruptionType) {
        switch type {
        case .began:
            interrupted = true
            sessionActive = false
            player?.stop()
        case .ended:
            interrupted = false
            playNext()
        @unknown default:
            break
        }
    }

    // One short PCM tone followed by silence so consecutive checkpoints sound distinct.
    private static let tone: Data = {
        let sampleRate: UInt32 = 22_050
        let toneFrames = 3_087
        let totalFrames = 5_292
        let fadeFrames = 110
        let pcmBytes = UInt32(totalFrames * MemoryLayout<Int16>.size)
        var wav = Data()

        // Числовые поля заголовка WAV записываются в порядке little-endian.
        func append<T: FixedWidthInteger>(_ value: T) {
            var littleEndian = value.littleEndian
            withUnsafeBytes(of: &littleEndian) { wav.append(contentsOf: $0) }
        }

        wav.append(contentsOf: "RIFF".utf8)
        append(UInt32(36) + pcmBytes)
        wav.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1)) // PCM
        append(UInt16(1)) // Mono
        append(sampleRate)
        append(sampleRate * 2)
        append(UInt16(2)) // Block alignment
        append(UInt16(16))
        wav.append(contentsOf: "data".utf8)
        append(pcmBytes)

        for frame in 0..<totalFrames {
            if frame < toneFrames {
                // Короткие нарастание и затухание уменьшают щелчки на краях тона.
                let envelope = Double(min(frame, toneFrames - 1 - frame, fadeFrames)) / Double(fadeFrames)
                let angle = 2 * Double.pi * 880 * Double(frame) / Double(sampleRate)
                append(Int16(sin(angle) * envelope * 16_000))
            } else {
                append(Int16(0))
            }
        }
        return wav
    }()
}

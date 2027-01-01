import AVFoundation

/// The typewriter's key, carriage and bell, synthesised once — no sound files.
@MainActor
final class TypeSounds {
    static let shared = TypeSounds()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private var keys: [AVAudioPCMBuffer] = []
    private var bell: AVAudioPCMBuffer?
    private var ready = false
    private var resting: Task<Void, Never>?

    func key() {
        guard prepare(), let buffer = keys.randomElement() else { return }
        play(buffer)
    }

    func ring() {
        guard prepare(), let bell else { return }
        play(bell)
    }

    private func play(_ buffer: AVAudioPCMBuffer) {
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        player.play()
        // An idle engine keeps the sound hardware awake.
        resting?.cancel()
        resting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            if Task.isCancelled { return }
            self?.engine.pause()
        }
    }

    private func prepare() -> Bool {
        guard let format else { return false }
        if !ready {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            keys = (0..<4).compactMap { _ in
                let pitch = Double.random(in: 150...210)
                return Self.render(format, seconds: 0.07) { t in
                    let knock = sin(2 * .pi * pitch * t) * exp(-t * 90) * 0.5
                    let snap = Double.random(in: -1...1) * exp(-t * 160) * 0.55
                    return knock + snap
                }
            }
            bell = Self.render(format, seconds: 0.9) { t in
                let ting = (sin(2 * .pi * 2093 * t) + 0.4 * sin(2 * .pi * 5230 * t)) * exp(-t * 6) * 0.18
                let slide = t > 0.05 && t < 0.3 ? Double.random(in: -1...1) * 0.07 : 0
                return ting + slide
            }
            ready = true
        }
        if !engine.isRunning {
            do { try engine.start() } catch { return false }
        }
        return true
    }

    private static func render(
        _ format: AVAudioFormat, seconds: Double, _ wave: (Double) -> Double
    ) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(seconds * format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = count
        for index in 0..<Int(count) {
            samples[index] = Float(wave(Double(index) / format.sampleRate))
        }
        return buffer
    }
}

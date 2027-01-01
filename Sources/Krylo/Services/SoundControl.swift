import AppKit
import CoreAudio

/// System volume and screen brightness for the two sliders on the home page.
///
/// Read only while the panel is open: a slider nobody sees needs no watching.
@MainActor
final class SoundControl: ObservableObject {
    @Published private(set) var volume: Double = 0
    @Published private(set) var isMuted = false
    /// nil when the display does not say — most external monitors.
    @Published private(set) var brightness: Double?

    private var poll: Task<Void, Never>?

    func setActive(_ active: Bool) {
        poll?.cancel()
        poll = nil
        guard active else { return }
        poll = Task { [weak self] in
            while !Task.isCancelled {
                self?.read()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func read() {
        if let device = Self.outputDevice() {
            if let value = Self.volume(of: device), abs(value - volume) > 0.004 { volume = value }
            let muted = Self.muted(device)
            if muted != isMuted { isMuted = muted }
        }
        let light = Brightness.value
        if light != brightness { brightness = light }
    }

    func setVolume(_ value: Double) {
        let held = min(max(value, 0), 1)
        volume = held
        guard let device = Self.outputDevice() else { return }
        Self.setVolume(held, of: device)
        if isMuted, held > 0 { setMuted(false) }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        guard let device = Self.outputDevice() else { return }
        var flag: UInt32 = muted ? 1 : 0
        var address = Self.property(kAudioDevicePropertyMute)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &flag)
    }

    func setBrightness(_ value: Double) {
        let held = min(max(value, 0.02), 1)
        brightness = held
        Brightness.set(held)
    }

    // MARK: - CoreAudio

    private static func property(
        _ selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
    }

    private static func outputDevice() -> AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device
        )
        return status == noErr && device != 0 ? device : nil
    }

    /// The main element where the device has one, else the channels' average —
    /// many Bluetooth headphones only have channels.
    private static func volume(of device: AudioDeviceID) -> Double? {
        if let main = scalar(device, element: kAudioObjectPropertyElementMain) { return Double(main) }
        let channels = [1, 2].compactMap { scalar(device, element: AudioObjectPropertyElement($0)) }
        guard !channels.isEmpty else { return nil }
        return Double(channels.reduce(0, +)) / Double(channels.count)
    }

    private static func scalar(_ device: AudioDeviceID, element: AudioObjectPropertyElement) -> Float32? {
        var address = property(kAudioDevicePropertyVolumeScalar, element: element)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func setVolume(_ value: Double, of device: AudioDeviceID) {
        var level = Float32(value)
        let size = UInt32(MemoryLayout<Float32>.size)
        var main = property(kAudioDevicePropertyVolumeScalar)
        if AudioObjectHasProperty(device, &main) {
            AudioObjectSetPropertyData(device, &main, 0, nil, size, &level)
            return
        }
        for channel in 1...2 {
            var side = property(kAudioDevicePropertyVolumeScalar, element: AudioObjectPropertyElement(channel))
            if AudioObjectHasProperty(device, &side) {
                AudioObjectSetPropertyData(device, &side, 0, nil, size, &level)
            }
        }
    }

    private static func muted(_ device: AudioDeviceID) -> Bool {
        var address = property(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &address) else { return false }
        var flag: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &flag) == noErr && flag != 0
    }
}

/// Brightness of the Mac's own screen. There is no public way to set it, so
/// this asks the same private framework the brightness keys use, looked up at
/// run time: if Apple removes it the slider disappears and nothing breaks.
@MainActor
enum Brightness {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let library = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY
    )
    private static let getter: Getter? = {
        guard let library, let symbol = dlsym(library, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: Getter.self)
    }()
    private static let setter: Setter? = {
        guard let library, let symbol = dlsym(library, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: Setter.self)
    }()

    private static var display: CGDirectDisplayID? {
        NSScreen.screens.compactMap(\.displayID).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var value: Double? {
        guard let getter, let display else { return nil }
        var level: Float = 0
        return getter(display, &level) == 0 ? Double(level) : nil
    }

    static func set(_ value: Double) {
        guard let setter, let display else { return }
        _ = setter(display, Float(value))
    }
}

import AppKit
import Combine
import CoreAudio
import IOKit.ps
import SwiftUI

/// Something that just happened, shown under the folded notch for a few
/// seconds: headphones connected, the charger plugged in, a download.
struct NotchEvent: Equatable {
    let symbol: String
    let tint: Color
    let title: String
    var detail = ""
    var progress: Double?
    /// Where the panel opens if it is opened while this is shown.
    var tab: NotchViewModel.Tab?
    /// Chats that have come home, by the colours of their profiles.
    var planets: [Color] = []
    /// Per cent left of a limit, drawn as its small orbit.
    var left: Int?

    /// Whether the detail is a word or a number that fits beside the cutout.
    var short: Bool { detail.count <= 11 }
}

/// Watches for such moments. Nothing here polls: the system calls back.
@MainActor
final class NotchEvents: ObservableObject {
    @Published private(set) var current: NotchEvent?

    private var hiding: Task<Void, Never>?
    private var started = false
    private var cancellables = Set<AnyCancellable>()

    /// The C callback of the power source has no room for a reference.
    private static weak var active: NotchEvents?

    func start() {
        guard !started else { return }
        started = true
        Self.active = self
        watchSound()
        watchPower()
        watchDownloads()
        // Switched off it lets go of the folder, and switched off from the
        // start it never asks for it.
        ConfigStore.shared.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.watchDownloads() } }
            }
            .store(in: &cancellables)
    }

    func show(_ event: NotchEvent, for seconds: Double = 3.5) {
        current = event
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
            self?.current = nil
        }
    }

    /// What can be tried from Settings without headphones, a charger or a
    /// file at hand.
    enum Sample: String, CaseIterable, Identifiable {
        case headphones, charger, download, chat, limits
        var id: String { rawValue }
        var title: String {
            switch self {
            case .headphones: localized("Headphones")
            case .charger: localized("Charger")
            case .download: localized("Download")
            case .chat: localized("Claude Chat")
            case .limits: localized("Claude Limit")
            }
        }
    }

    private var playing: Task<Void, Never>?

    func play(_ sample: Sample) {
        playing?.cancel()
        switch sample {
        case .headphones:
            show(NotchEvent(symbol: "headphones", tint: Look.sky, title: "AirPods Pro", detail: localized("Connected")))
        case .charger:
            show(NotchEvent(
                symbol: "bolt.fill", tint: Look.good, title: localized("Charging"), detail: "80 %", progress: 0.8
            ))
        case .chat:
            show(NotchEvent(
                symbol: "checkmark", tint: Look.sky, title: "Orebody",
                detail: localized("answered in %@", localized("%d min", 4)), tab: .agent, planets: [Look.defaultAccent]
            ))
        case .limits:
            show(NotchEvent(
                symbol: "gauge.with.dots.needle.0percent", tint: Look.bad, title: localized("Claude: %d%% left", 9),
                detail: localized("for the week"), tab: .agent, left: 9
            ))
        case .download:
            playing = Task { [weak self] in
                for step in 1...5 {
                    let value = Double(step) / 5
                    self?.show(Self.downloading("Presentation.pdf", value))
                    try? await Task.sleep(for: .seconds(0.8))
                    if Task.isCancelled { return }
                }
                self?.show(Self.downloaded("Presentation.pdf"))
            }
        }
    }

    private static func downloading(_ name: String, _ value: Double) -> NotchEvent {
        NotchEvent(
            symbol: "arrow.down.circle.fill", tint: Look.mint, title: name,
            detail: "\(Int(value * 100)) %", progress: value
        )
    }

    private static func downloaded(_ name: String) -> NotchEvent {
        NotchEvent(symbol: "checkmark.circle.fill", tint: Look.good, title: name, detail: localized("Downloaded"))
    }

    func dismiss() {
        hiding?.cancel()
        current = nil
    }

    // MARK: - Headphones

    /// Bluetooth sound devices by name. Through CoreAudio rather than
    /// Bluetooth itself, which would ask for a permission to say the same.
    private var wireless: Set<String> = []

    private func watchSound() {
        wireless = Self.wirelessDevices()
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main
        ) { @Sendable [weak self] _, _ in
            Task { @MainActor in self?.soundChanged() }
        }
    }

    private func soundChanged() {
        let now = Self.wirelessDevices()
        let joined = now.subtracting(wireless)
        let gone = wireless.subtracting(now)
        wireless = now
        guard ConfigStore.shared.eventHeadphones else { return }
        if let name = joined.first {
            show(NotchEvent(symbol: "headphones", tint: Look.sky, title: name, detail: localized("Connected")))
        } else if let name = gone.first {
            show(NotchEvent(symbol: "headphones", tint: Look.text2, title: name, detail: localized("Disconnected")))
        }
    }

    private static func wirelessDevices() -> Set<String> {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else { return [] }
        var names: Set<String> = []
        for device in devices {
            var transport: UInt32 = 0
            var length = UInt32(MemoryLayout<UInt32>.size)
            var kind = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyTransportType,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectGetPropertyData(device, &kind, 0, nil, &length, &transport) == noErr,
                  transport == kAudioDeviceTransportTypeBluetooth
                    || transport == kAudioDeviceTransportTypeBluetoothLE
            else { continue }
            var label = AudioObjectPropertyAddress(
                mSelector: kAudioObjectPropertyName,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(device, &label, 0, nil, &nameSize, &name) == noErr,
                  let text = name?.takeRetainedValue() as String? else { continue }
            names.insert(text)
        }
        return names
    }

    // MARK: - Charger

    private var battery: SystemMonitor.Battery?

    private func watchPower() {
        battery = SystemMonitor.readBattery()
        guard battery != nil else { return }
        let source = IOPSNotificationCreateRunLoopSource({ _ in
            Task { @MainActor in NotchEvents.active?.powerChanged() }
        }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    private func powerChanged() {
        guard let now = SystemMonitor.readBattery() else { return }
        let before = battery
        battery = now
        guard ConfigStore.shared.eventCharging, let before else { return }
        let level = Double(now.percent) / 100
        let percent = "\(now.percent) %"
        if now.onPower != before.onPower {
            show(NotchEvent(
                symbol: now.onPower ? "bolt.fill" : "powerplug",
                tint: now.onPower ? Look.good : Look.text2,
                title: now.onPower ? localized("Charging") : localized("On Battery"),
                detail: percent,
                progress: level
            ))
        } else if !now.onPower {
            for mark in [20, 10, 5] where now.percent <= mark && before.percent > mark {
                show(NotchEvent(
                    symbol: "battery.25percent", tint: Look.bad,
                    title: localized("Battery is low"), detail: percent, progress: level
                ), for: 6)
                return
            }
        }
    }

    // MARK: - Downloads

    private var downloadToken: Any?

    /// Browsers publish the progress of what they save — it is what draws the
    /// bar under a file in Finder. Only names and percents are heard here, no
    /// file is opened, but macOS asks about the folder all the same.
    private func watchDownloads() {
        guard ConfigStore.shared.eventDownloads else {
            if let downloadToken { Progress.removeSubscriber(downloadToken) }
            downloadToken = nil
            return
        }
        guard downloadToken == nil else { return }
        guard let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return }
        downloadToken = Progress.addSubscriber(forFileURL: folder) { @Sendable [weak self] progress in
            let name = progress.fileURL?.lastPathComponent ?? ""
            let box = ProgressBox(progress)
            Task { @MainActor in self?.follow(box, name: name) }
            return { @Sendable in
                Task { @MainActor in self?.downloadEnded(box) }
            }
        }
    }

    private func follow(_ box: ProgressBox, name: String) {
        guard ConfigStore.shared.eventDownloads else { return }
        Task { [weak self] in
            // Small files are done before anyone could read about them.
            try? await Task.sleep(for: .seconds(1))
            while !box.ended, let self {
                let value = box.progress.fractionCompleted
                let title = Self.clean(box.progress.fileURL?.lastPathComponent ?? name)
                self.show(Self.downloading(title, value))
                box.shown = true
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func downloadEnded(_ box: ProgressBox) {
        box.ended = true
        guard box.shown, ConfigStore.shared.eventDownloads, !box.progress.isCancelled else { return }
        show(Self.downloaded(Self.clean(box.progress.fileURL?.lastPathComponent ?? "")))
    }

    private static func clean(_ name: String) -> String {
        var text = name
        for tail in [".crdownload", ".download", ".part"] where text.hasSuffix(tail) {
            text = String(text.dropLast(tail.count))
        }
        return text
    }
}

/// `Progress` is thread-safe but not marked so; the flags are only touched on
/// the main actor.
private final class ProgressBox: @unchecked Sendable {
    let progress: Progress
    var ended = false
    var shown = false

    init(_ progress: Progress) { self.progress = progress }
}

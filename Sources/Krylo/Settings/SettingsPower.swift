import SwiftUI

/// Rows of the power schedule section. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    var powerQueueRow: some View {
        let queues = PowerStore.queues
        let index = queues.firstIndex(of: config.powerQueue) ?? 0
        return HStack(spacing: 11) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(localized("Queue"))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            stepButton("minus", enabled: index > 0) { config.powerQueue = queues[index - 1] }
            Text(config.powerQueue)
                .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 30)
            stepButton("plus", enabled: index < queues.count - 1) { config.powerQueue = queues[index + 1] }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
    }

    var powerWarnRow: some View {
        let available = (config.liveActivity && config.powerWarnInNotch) || config.powerNotify
        return HStack(spacing: 11) {
            Image(systemName: "timer")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(localized("Warn Before"))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                ForEach(ConfigStore.powerWarnChoices, id: \.self) { minutes in
                    let selected = minutes == config.powerWarnMinutes
                    Button {
                        config.powerWarnMinutes = minutes
                    } label: {
                        Text(localized("%d min", minutes))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(selected ? Color.white : Theme.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 27)
                            .background(Capsule().fill(selected ? Look.control : Color.clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .disabled(!available)
        .opacity(available ? 1 : 0.4)
    }
}

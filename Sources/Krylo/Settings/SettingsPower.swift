import SwiftUI

/// Rows of the power schedule section. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    var powerQueueRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(localized("Queue"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(PowerStore.queues, id: \.self) { queue in
                    let selected = queue == config.powerQueue
                    Button { config.powerQueue = queue } label: {
                        Text(verbatim: queue)
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(selected ? Look.ink : Color.white)
                            .frame(width: 46, height: 30)
                            .background(Capsule().fill(selected ? accent : Look.chip))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var powerWarnRow: some View {
        let available = (config.liveActivity && config.powerWarnInNotch) || config.powerNotify
        return row(title: localized("Warn Before")) {
            pills(
                ConfigStore.powerWarnChoices, title: { localized("%d min", $0) }, selection: config.powerWarnMinutes
            ) { config.powerWarnMinutes = $0 }
        }
        .disabled(!available)
        .opacity(available ? 1 : 0.4)
    }
}

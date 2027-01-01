import Foundation

/// How the load is put into words.
@MainActor
enum SystemPane {
    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded())) %"
    }

    static func gigabytes(_ bytes: UInt64) -> String {
        String(format: "%.1f", Double(bytes) / 1_073_741_824) + " " + localized("GB")
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        let kb = bytesPerSecond / 1024
        if kb < 1 { return "0 " + localized("KB/s") }
        if kb < 1024 { return String(format: "%.0f ", kb) + localized("KB/s") }
        return String(format: "%.1f ", kb / 1024) + localized("MB/s")
    }

    static func batterySymbol(_ battery: SystemMonitor.Battery) -> String {
        if battery.isCharging { return "battery.100percent.bolt" }
        switch battery.percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    static func batteryNote(_ battery: SystemMonitor.Battery) -> String {
        if battery.isCharging {
            if let minutes = battery.minutesToFull {
                return localized("full in %@", duration(minutes))
            }
            return localized("Charging")
        }
        if battery.onPower { return localized("On power") }
        if let minutes = battery.minutesToEmpty {
            return localized("%@ left", duration(minutes))
        }
        return localized("Estimating…")
    }

    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return localized("%d min", m) }
        return m == 0 ? localized("%d h", h) : localized("%d h %d min", h, m)
    }
}

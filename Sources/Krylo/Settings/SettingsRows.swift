import SwiftUI

/// Building blocks every settings section is made of. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    @ViewBuilder
    func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Look.text2)
                .padding(.leading, 12)
                .padding(.bottom, 4)
            VStack(spacing: 0) {
                rows()
            }
            .padding(4)
            .tile()
        }
    }

    func toggleRow(symbol: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .toggleStyle(NotchToggleStyle())
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
    }

    func actionRow(
        symbol: String,
        title: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 22)
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 8)
            .frame(height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }

    func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(enabled ? Color.white : Theme.tertiary)
                .frame(width: 22, height: 20)
                .background(Capsule().fill(Look.control))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    /// The refusal to write over a broken file (#7) is only honest if it is
    /// said out loud — same reasoning as `SnippetsPane.brokenNotice`.
    var configBrokenNotice: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.yellow.opacity(0.85))
            Text(localized("config.json is broken — click to open; nothing is overwritten"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { ConfigStore.reveal() }
        .padding(.horizontal, 12)
        .frame(height: 38)
    }
}

extension SettingsPane {
    /// A name on the left, anything on the right.
    func row<Value: View>(symbol: String, title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Look.text2)
                .frame(width: 22)
            Text(verbatim: title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            value()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }

    func sliderRow(
        symbol: String, title: String, value: Binding<Double>, range: ClosedRange<Double>, label: String
    ) -> some View {
        row(symbol: symbol, title: title) {
            Slider(value: value, in: range)
                .controlSize(.small)
                .frame(width: 200)
            Text(verbatim: label)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(Look.text2)
                .frame(width: 56, alignment: .trailing)
        }
    }

    /// An explanation under a section, in plain words.
    func hint(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12.5))
            .foregroundStyle(Look.text2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
    }
}

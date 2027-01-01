import SwiftUI

/// Building blocks every settings section is made of. Split out of `SettingsPane.swift`;
/// the state they read lives there.
extension SettingsPane {
    /// Rows on one plate with hairlines between them.
    func section<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        Group(subviews: rows()) { subviews in
            VStack(spacing: 0) {
                ForEach(Array(subviews.enumerated()), id: \.offset) { index, subview in
                    if index > 0 { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
                    subview
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Look.group))
    }

    /// Words to choose from, the chosen one lit.
    func pills<Value: Hashable>(
        _ values: [Value], title: (Value) -> String, selection: Value, pick: @escaping (Value) -> Void
    ) -> some View {
        let options = values.map { (value: $0, title: title($0)) }
        return HStack(spacing: 6) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { pick(option.value) } label: {
                    Text(verbatim: option.title)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(selected ? Look.ink : Color.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(selected ? accent : Look.chip))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    func toggleRow(title: String, note: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 11) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                if let note {
                    Text(verbatim: note).font(.system(size: 12.5)).foregroundStyle(Look.text2)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .toggleStyle(NotchToggleStyle())
                .labelsHidden()
        }
        .frame(minHeight: 44)
    }

    func actionRow(
        title: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Text(title)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                Spacer(minLength: 8)
            }
            .frame(minHeight: 44)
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
                .background(Capsule().fill(Look.chip))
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
        .frame(minHeight: 44)
    }
}

extension SettingsPane {
    /// A name on the left, anything on the right.
    func row<Value: View>(title: String, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 11) {
            Text(verbatim: title)
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            value()
        }
        .frame(minHeight: 44)
    }

    func sliderRow(
        title: String, value: Binding<Double>, range: ClosedRange<Double>, label: String
    ) -> some View {
        row(title: title) {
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

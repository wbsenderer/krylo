import AppKit
import SwiftUI

/// One sheet of paper in the typewriter, kept in `typewriter.txt`.
@MainActor
final class TypewriterStore: ObservableObject {
    /// Characters to a line, and where the bell rings before its end.
    nonisolated static let columns = 46

    @Published private(set) var text = ""
    /// Bumped with every key, for the hammer.
    @Published private(set) var strikes = 0

    private static let file = Support.file("typewriter.txt")
    private let saves = DebouncedWrite()
    private var window: FullScreenWindow?

    init() {
        text = (try? String(contentsOf: Self.file, encoding: .utf8)) ?? ""
    }

    /// The field behind the paper has changed.
    func typed(_ next: String) {
        guard next != text else { return }
        let grew = next.count > text.count
        let before = Self.wrap(text).count
        text = next
        strikes += 1
        if ConfigStore.shared.typeSound {
            if grew, Self.wrap(next).count > before { TypeSounds.shared.ring() } else { TypeSounds.shared.key() }
        }
        saves.schedule { [weak self] in self?.persist() }
    }

    func newSheet() {
        text = ""
        if ConfigStore.shared.typeSound { TypeSounds.shared.ring() }
        saves.schedule { [weak self] in self?.persist() }
    }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func flush() { saves.flush() }

    private func persist() {
        try? text.write(to: Self.file, atomically: true, encoding: .utf8)
    }

    // MARK: - Lines

    /// The sheet as lines: at every Return, and where a word would run past
    /// the margin.
    nonisolated static func wrap(_ text: String) -> [String] {
        var lines: [String] = []
        for paragraph in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = ""
            for character in paragraph {
                line.append(character)
                guard line.count > columns else { continue }
                if let space = line.lastIndex(of: " "), space != line.startIndex {
                    let next = line.index(after: space)
                    lines.append(String(line[..<space]))
                    line = String(line[next...])
                } else {
                    let last = line.removeLast()
                    lines.append(line)
                    line = String(last)
                }
            }
            lines.append(line)
        }
        return lines
    }

    // MARK: - Full screen

    func showFullScreen(notes: NoteStore) {
        guard window == nil else { return }
        let window = FullScreenWindow.make()
        self.window = window
        window.onClose = { [weak self] in self?.hideFullScreen() }
        window.present(TypewriterDesk(store: self, notes: notes) { [weak self] in self?.hideFullScreen() })
    }

    func hideFullScreen() {
        window?.dismiss()
        window = nil
    }
}

extension NotchViewModel {
    func showTypewriterFullScreen() {
        fold()
        typewriter.showFullScreen(notes: notes)
    }
}

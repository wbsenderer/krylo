import Foundation

/// Small one-off cleanups after an update, done before anything else reads a
/// file or a preference.
enum Migration {
    static func run() {
        sweepNotchGIFs()
        renameMenuBarItem()
    }

    /// The GIF companion is gone. Its picture was the app's own copy, made
    /// when it was picked (`notch-<time>.gif` next to `config.json`) — the
    /// original stays wherever the user had it — so the copy goes too.
    private static func sweepNotchGIFs() {
        let fm = FileManager.default
        let folder = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Krylo", isDirectory: true)
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names where name.hasPrefix("notch-") && name.hasSuffix(".gif") {
            try? fm.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// macOS keeps the menu bar icon's place, and whether it was dragged off,
    /// under the item's name. The name has changed; what the user chose has
    /// not.
    private static func renameMenuBarItem() {
        let defaults = UserDefaults.standard
        for (key, value) in defaults.dictionaryRepresentation() {
            guard key.hasPrefix("NSStatusItem "), key.hasSuffix("MenuBarIcon"),
                  !key.hasSuffix(" KryloMenuBarIcon") else { continue }
            let words = key.split(separator: " ").dropLast().joined(separator: " ")
            if defaults.object(forKey: words + " KryloMenuBarIcon") == nil {
                defaults.set(value, forKey: words + " KryloMenuBarIcon")
            }
            defaults.removeObject(forKey: key)
        }
    }
}

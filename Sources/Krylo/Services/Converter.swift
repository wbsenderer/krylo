import AppKit
import AVFoundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Turns files into other formats with what macOS already carries. Nothing
/// leaves the Mac. Results go to Krylo's own folder — the originals are never
/// touched — and from there onto the shelf.
enum Converter {
    enum Format: String, CaseIterable, Identifiable, Sendable {
        case png, jpg, heic, tiff, pdf, mp4, gif, m4a, wav, txt

        var id: String { rawValue }
        var title: String { rawValue.uppercased() }

        var symbol: String {
            switch self {
            case .png, .jpg, .heic, .tiff: "photo"
            case .pdf: "doc.richtext"
            case .mp4, .gif: "film"
            case .m4a, .wav: "waveform"
            case .txt: "doc.plaintext"
            }
        }
    }

    enum Failure: Error { case unreadable, unsupported, failed }

    /// What a file can become, its own format left out.
    static func formats(for url: URL) -> [Format] {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return [] }
        let own = url.pathExtension.lowercased()
        let list: [Format]
        if type.conforms(to: .pdf) {
            list = [.png, .jpg, .txt]
        } else if type.conforms(to: .image) {
            list = [.png, .jpg, .heic, .tiff, .pdf]
        } else if type.conforms(to: .movie) {
            list = [.mp4, .gif, .m4a]
        } else if type.conforms(to: .audio) {
            list = [.m4a, .wav]
        } else {
            list = []
        }
        return list.filter { $0.rawValue != own && !($0 == .jpg && own == "jpeg") && !($0 == .tiff && own == "tif") }
    }

    static let folder = Support.directory("Converted")

    /// "Photo.png", "Photo 2.png"…
    private static func target(for url: URL, _ format: Format) -> URL {
        let base = url.deletingPathExtension().lastPathComponent
        var candidate = folder.appendingPathComponent("\(base).\(format.rawValue)")
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) \(number).\(format.rawValue)")
            number += 1
        }
        return candidate
    }

    static func convert(_ url: URL, to format: Format) async throws -> URL {
        let output = target(for: url, format)
        let type = UTType(filenameExtension: url.pathExtension) ?? .data
        if type.conforms(to: .pdf) {
            try pdf(url, to: format, output)
        } else if type.conforms(to: .image) {
            try image(url, to: format, output)
        } else if type.conforms(to: .movie) || type.conforms(to: .audio) {
            try await media(url, to: format, output)
        } else {
            throw Failure.unsupported
        }
        return output
    }

    // MARK: - Pictures

    private static func image(_ url: URL, to format: Format, _ output: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw Failure.unreadable }
        if format == .pdf {
            guard let picture = NSImage(contentsOf: url), let page = PDFPage(image: picture) else {
                throw Failure.unreadable
            }
            let document = PDFDocument()
            document.insert(page, at: 0)
            guard document.write(to: output) else { throw Failure.failed }
            return
        }
        let type: UTType
        switch format {
        case .png: type = .png
        case .jpg: type = .jpeg
        case .heic: type = .heic
        case .tiff: type = .tiff
        default: throw Failure.unsupported
        }
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, type.identifier as CFString, 1, nil
        ) else { throw Failure.unsupported }
        // From the source, not from a decoded picture: orientation and the
        // colour profile come along.
        let options = [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary
        CGImageDestinationAddImageFromSource(destination, source, 0, options)
        guard CGImageDestinationFinalize(destination) else { throw Failure.failed }
    }

    // MARK: - PDF

    private static func pdf(_ url: URL, to format: Format, _ output: URL) throws {
        guard let document = PDFDocument(url: url) else { throw Failure.unreadable }
        if format == .txt {
            let text = document.string ?? ""
            guard !text.isEmpty else { throw Failure.unreadable }
            try text.write(to: output, atomically: true, encoding: .utf8)
            return
        }
        // The first page, at twice its printed size.
        guard let page = document.page(at: 0)?.pageRef else { throw Failure.unreadable }
        let box = page.getBoxRect(.cropBox)
        let scale: CGFloat = 2
        let width = Int(box.width * scale), height = Int(box.height * scale)
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { throw Failure.failed }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.drawPDFPage(page)
        guard let picture = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(
                  output as CFURL, (format == .jpg ? UTType.jpeg : UTType.png).identifier as CFString, 1, nil
              )
        else { throw Failure.failed }
        CGImageDestinationAddImage(destination, picture, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.failed }
    }

    // MARK: - Sound and video

    private static func media(_ url: URL, to format: Format, _ output: URL) async throws {
        switch format {
        case .mp4:
            try await export(url, preset: AVAssetExportPresetHighestQuality, type: .mp4, output)
        case .m4a:
            try await export(url, preset: AVAssetExportPresetAppleM4A, type: .m4a, output)
        case .wav:
            try await run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16", url.path, output.path])
        case .gif:
            try await gif(url, output)
        default:
            throw Failure.unsupported
        }
    }

    private static func export(_ url: URL, preset: String, type: AVFileType, _ output: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw Failure.unsupported }
        try await session.export(to: output, as: type)
    }

    /// Ten frames a second, at most fifteen seconds and 480 points wide: a GIF
    /// past that is heavier than the video it came from.
    private static func gif(_ url: URL, _ output: URL) async throws {
        let asset = AVURLAsset(url: url)
        let length = min(try await asset.load(.duration).seconds, 15)
        guard length > 0 else { throw Failure.unreadable }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        let tolerance = CMTime(value: 1, timescale: 30)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        let count = max(1, Int(length * 10))
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, UTType.gif.identifier as CFString, count, nil
        ) else { throw Failure.failed }
        let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(destination, loop)
        let delay = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary
        for index in 0..<count {
            let time = CMTime(seconds: Double(index) / 10, preferredTimescale: 600)
            let frame = try await generator.image(at: time).image
            CGImageDestinationAddImage(destination, frame, delay)
        }
        guard CGImageDestinationFinalize(destination) else { throw Failure.failed }
    }

    private static func run(_ tool: String, _ arguments: [String]) async throws {
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            let task = Process()
            task.executableURL = URL(fileURLWithPath: tool)
            task.arguments = arguments
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            task.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try task.run()
            } catch {
                task.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else { throw Failure.failed }
    }
}

/// The steps a file goes through once it is dropped on the notch or picked on
/// the shelf: what to do with it, which format, done.
@MainActor
final class TrayFlow: ObservableObject {
    enum Step: Equatable {
        case list
        /// What to do with these files.
        case choose([URL])
        case formats(URL)
        case working(String)
        case failed(String)
    }

    @Published private(set) var step: Step = .list
    private var task: Task<Void, Never>?
    private unowned let shelf: ShelfStore

    init(shelf: ShelfStore) { self.shelf = shelf }

    func choose(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        step = .choose(urls)
    }

    func back() {
        task?.cancel()
        task = nil
        step = .list
    }

    func pick() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK { keep(panel.urls) }
    }

    func keep(_ urls: [URL]) {
        shelf.add(urls)
        step = .list
    }

    func airDrop(_ urls: [URL]) {
        step = .list
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            step = .failed(localized("AirDrop is not available"))
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }

    func askFormat(_ url: URL) {
        step = Converter.formats(for: url).isEmpty
            ? .failed(localized("This file cannot be converted"))
            : .formats(url)
    }

    func convert(_ url: URL, to format: Converter.Format) {
        step = .working(localized("Converting to %@", format.title))
        task = Task { [weak self] in
            do {
                let result = try await Converter.convert(url, to: format)
                if Task.isCancelled { return }
                self?.shelf.add([result])
                self?.step = .list
            } catch {
                if Task.isCancelled { return }
                NSLog("Krylo: conversion failed: \(error)")
                self?.step = .failed(localized("This file could not be converted"))
            }
        }
    }

    /// The link on the clipboard, saved as a file and put on the shelf.
    func downloadFromClipboard() {
        let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let text, let url = URL(string: text), url.scheme == "https" || url.scheme == "http" else {
            step = .failed(localized("Copy a link to a file first"))
            return
        }
        step = .working(localized("Downloading"))
        task = Task { [weak self] in
            do {
                let (temporary, response) = try await URLSession.shared.download(from: url)
                if let code = (response as? HTTPURLResponse)?.statusCode, code >= 400 {
                    throw URLError(.badServerResponse)
                }
                let name = (response.suggestedFilename ?? url.lastPathComponent)
                    .replacingOccurrences(of: "/", with: "-")
                let folder = Support.directory("Downloads")
                var target = folder.appendingPathComponent(name.isEmpty ? "file" : name)
                if FileManager.default.fileExists(atPath: target.path) {
                    let stamp = Int(Date().timeIntervalSince1970)
                    target = folder.appendingPathComponent("\(stamp) \(target.lastPathComponent)")
                }
                try FileManager.default.moveItem(at: temporary, to: target)
                if Task.isCancelled { return }
                self?.shelf.add([target])
                self?.step = .list
            } catch {
                if Task.isCancelled { return }
                self?.step = .failed(localized("The file could not be downloaded"))
            }
        }
    }
}

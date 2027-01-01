import AVFoundation
import SwiftUI

/// The camera as a mirror, on only after a press and only while on screen —
/// the green light should never come as a surprise.
struct MirrorView: View {
    @State private var isOn = false
    @State private var denied = false
    @State private var feed = CameraFeed()

    var body: some View {
        ZStack {
            if isOn {
                CameraPreview(session: feed.session)
                    .contentShape(Rectangle())
                    .onTapGesture { turnOff() }
            } else {
                EmptyTile(
                    symbol: denied ? "video.slash" : "web.camera",
                    text: denied
                        ? localized("Allow the camera in System Settings → Privacy")
                        : localized("Turn on the mirror"),
                    action: turnOn
                )
            }
        }
        .onDisappear { turnOff() }
    }

    private func turnOn() {
        Task { @MainActor in
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            denied = !allowed
            guard allowed else { return }
            // First the camera, then its picture: the preview can only be turned
            // round once it has something to show.
            await feed.start()
            isOn = true
        }
    }

    private func turnOff() {
        guard isOn else { return }
        isOn = false
        feed.stop()
    }
}

/// The capture session, run on its own queue: starting it takes long enough
/// to freeze an animation.
final class CameraFeed: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "krylo.camera")

    func start() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async { [self] in
                addCamera()
                session.startRunning()
                done.resume()
            }
        }
    }

    private func addCamera() {
        guard session.inputs.isEmpty,
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return }
        session.sessionPreset = .high
        session.addInput(input)
    }

    func stop() {
        queue.async { [self] in
            session.stopRunning()
            // Without its input the camera is let go of entirely.
            for input in session.inputs { session.removeInput(input) }
        }
    }
}

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.attach(session)
        return view
    }

    func updateNSView(_ view: PreviewView, context: Context) {}

    final class PreviewView: NSView {
        private let preview = AVCaptureVideoPreviewLayer()

        func attach(_ session: AVCaptureSession) {
            wantsLayer = true
            preview.session = session
            preview.videoGravity = .resizeAspectFill
            layer?.addSublayer(preview)
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            // Like a mirror, not like a photograph.
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            CATransaction.commit()
        }
    }
}

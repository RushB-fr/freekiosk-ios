import AVFoundation
import SwiftUI

/// What an enrollment QR code holds. The dashboard's QR is the bare token; the Android app also
/// reads `{"url": "...", "token": "..."}` and `url|token`, so the same codes work on iOS.
struct EnrollmentCode: Equatable {
    var server: String?
    var token: String

    init?(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let data = text.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           object["token"] != nil || object["url"] != nil {
            server = object["url"] as? String
            token = (object["token"] as? String) ?? (object["token"] as? NSNumber)?.stringValue ?? ""
        } else if let bar = text.firstIndex(of: "|") {
            server = String(text[..<bar])
            token = String(text[text.index(after: bar)...])
        } else {
            token = text
        }
    }
}

extension EnrollmentCode {
    /// Stricter than the init, for a screen that also reads other codes (the first-launch one): a
    /// bare token is letters and digits only, and a server is an http(s) address. Any other text
    /// (a web address, a setup QR code) is not an enrollment code.
    var isPlausible: Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        guard (4...64).contains(token.count), token.unicodeScalars.allSatisfy(allowed.contains) else { return false }
        guard let server, !server.isEmpty else { return true }
        let lower = server.lowercased()
        return (lower.hasPrefix("https://") || lower.hasPrefix("http://")) && !server.contains(where: \.isWhitespace)
    }
}

/// Full-screen camera that reads the first QR code it sees.
struct EnrollmentScanner: View {
    let scanned: (EnrollmentCode) -> Void
    let cancel: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            QRCameraView { raw in
                if let code = EnrollmentCode(raw) { scanned(code) }
            }
            .ignoresSafeArea()
            Button("Cancel", action: cancel)
                .buttonStyle(.primary)
                .padding(Spacing.xl)
        }
        .background(Color.black.ignoresSafeArea())
    }

    static var isAvailable: Bool { AVCaptureDevice.default(for: .video) != nil }
}

struct QRCameraView: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller(found: found) }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let session = AVCaptureSession()
        private let found: (String) -> Void
        private var done = false

        init(found: @escaping (String) -> Void) {
            self.found = found
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidLoad() {
            super.viewDidLoad()
            guard let camera = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = view.bounds
            view.layer.addSublayer(preview)
            DispatchQueue.global(qos: .userInitiated).async { [session] in session.startRunning() }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            view.layer.sublayers?.first?.frame = view.bounds
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            DispatchQueue.global(qos: .userInitiated).async { [session] in session.stopRunning() }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                            from connection: AVCaptureConnection) {
            guard !done, let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            done = true
            found(code)
        }
    }
}

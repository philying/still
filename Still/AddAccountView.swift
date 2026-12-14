import SwiftUI
@preconcurrency import AVFoundation
import AuthenticatorCore
import AuthenticatorApplication

struct AddAccountView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var issuer = ""
    @State private var name = ""
    @State private var secret = ""
    @State private var algorithm = OTPAlgorithm.sha1
    @State private var digits = 6
    @State private var period = 30
    @State private var showScanner = false
    @State private var failure: String?
    @State private var scanned = false
    @State private var pendingCode: String?

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                let expanded = AdaptiveLayout.resolve(width: geometry.size.width, accessibility: typeSize.isAccessibilitySize) == .expanded
                let layout = expanded ? AnyLayout(HStackLayout(alignment: .top, spacing: 32)) : AnyLayout(VStackLayout(spacing: 24))
                layout {
                    VStack(alignment: .leading, spacing: 18) {
                        if scanned {
                            Label("add.scanned", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.green)
                            Button("add.rescan", action: scan)
                        } else {
                            Text("add.headline").font(.system(.largeTitle, design: .serif))
                            Text("add.scanHint").font(.subheadline).foregroundStyle(Theme.muted)
                            Button(action: scan) {
                                Image(systemName: "viewfinder").font(.system(size: 64, weight: .ultraLight))
                                    .frame(maxWidth: .infinity, minHeight: 180).background(Theme.soft, in: RoundedRectangle(cornerRadius: 24))
                            }.accessibilityLabel("add.scan")
                            Button("add.scan", action: scan).buttonStyle(PrimaryStyle())
                        }
                    }.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 18) {
                        Text("add.manual").font(.title2)
                        field("add.issuer", text: $issuer)
                        field("add.account", text: $name)
                        VStack(alignment: .leading, spacing: 7) {
                            Text("add.secret").font(.caption).foregroundStyle(Theme.muted)
                            SecureField("add.secret", text: $secret).textInputAutocapitalization(.characters).autocorrectionDisabled()
                                .padding(13).background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                                .accessibilityIdentifier("secretField")
                        }
                        DisclosureGroup("add.advanced") {
                            Picker("add.algorithm", selection: $algorithm) { ForEach(OTPAlgorithm.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                            Picker("add.digits", selection: $digits) { Text("6").tag(6); Text("8").tag(8) }
                            Stepper("add.period \(period)", value: $period, in: 15...120, step: 15)
                        }.font(.subheadline)
                    }.frame(maxWidth: .infinity)
                }.padding(24)
            }.background(Theme.paper)
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 8) {
                Button("action.cancel", role: .cancel) { dismiss() }
                    .frame(minWidth: 44, minHeight: 44)
                Spacer(minLength: 0)
                Text("add.title").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("add.save", action: save)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .frame(minWidth: 44, minHeight: 44)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveAccountButton")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(Theme.paper)
        }
        .sheet(isPresented: $showScanner, onDismiss: {
            guard let pendingCode else { return }
            self.pendingCode = nil
            receiveCode(pendingCode)
        }) {
            ScannerSheet { code in
                pendingCode = code
                showScanner = false
            }
        }
        .alert("error.title", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("action.ok") { failure = nil }
        } message: {
            if let failure { Text(LocalizedStringKey(failure)) }
        }
    }

    private func scan() {
        showScanner = true
    }

    private func receiveCode(_ result: String) {
        do {
            let account = try OTPURI.parse(result)
            issuer = account.issuer
            name = account.name
            secret = account.secret
            algorithm = account.algorithm
            digits = account.digits
            period = account.period
            scanned = true
        } catch { failure = "error.qr" }
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.caption).foregroundStyle(Theme.muted)
            TextField(title, text: text).textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(13).background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        }
    }
    private func save() {
        do {
            try model.add(OTPAccount(issuer: issuer, name: name, secret: secret, algorithm: algorithm, digits: digits, period: period))
            secret = ""; dismiss()
        } catch AuthenticatorError.duplicateAccount { failure = "error.duplicate" }
        catch is AuthenticatorError { failure = "error.account" }
        catch { failure = "error.save" }
    }
}

struct ScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var allowed = false
    @State private var checked = false
    let onCode: (String) -> Void
    var body: some View {
        NavigationStack {
            Group {
                if allowed { CameraScanner(onCode: onCode).ignoresSafeArea(edges: .bottom) }
                else if checked {
                    ContentUnavailableView("camera.unavailable", systemImage: "camera", description: Text("camera.settings"))
                } else { ProgressView() }
            }
            .navigationTitle("add.scan")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } } }
            .task {
                #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                    onCode("otpauth://totp/Example:demo?secret=JBSWY3DPEHPK3PXP&issuer=Example")
                    return
                }
                #endif
                allowed = await AVCaptureDevice.requestAccess(for: .video)
                checked = true
            }
        }
    }
}

struct CameraScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController { ScannerController(onCode: onCode) }
    func updateUIViewController(_ uiViewController: ScannerController, context: Context) {}
    static func dismantleUIViewController(_ controller: ScannerController, coordinator: ()) { controller.stop() }
}

// AVCaptureMetadataOutput dispatches this delegate exclusively on DispatchQueue.main.
final class ScannerController: UIViewController, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private let queue = DispatchQueue(label: "design.still.camera")
    private var delivered = false
    private let onCode: (String) -> Void
    init(onCode: @escaping (String) -> Void) { self.onCode = onCode; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
        let session = session
        queue.async { session.startRunning() }
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
    func stop() { let session = session; queue.async { session.stopRunning() } }
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !delivered, let value = (metadataObjects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
        delivered = true; stop(); onCode(value)
    }
}

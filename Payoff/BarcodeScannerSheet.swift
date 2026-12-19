import SwiftUI
import AVFoundation

struct BarcodeScannerSheet: View {
    let title: String
    let continuous: Bool
    let onScan: (String) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var manualEntry: String = ""
    @State private var lastScannedMessage: String? = nil
    @State private var cameraStatus: CameraStatus = .checking
    
    enum CameraStatus {
        case checking
        case authorized
        case denied
        case unavailable
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                switch cameraStatus {
                case .checking:
                    ProgressView("Starting camera...")
                        .frame(maxWidth: .infinity, maxHeight: 300)
                case .authorized:
                    ZStack {
                        CameraPreviewRepresentable(continuous: continuous) { code in
                            lastScannedMessage = "Scanned: \(code)"
                            onScan(code)
                            if !continuous {
                                dismiss()
                            }
                        }
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.green, lineWidth: 3)
                            .frame(width: 240, height: 130)
                    }
                    .padding(.horizontal)
                    
                case .denied:
                    VStack(spacing: 10) {
                        Image(systemName: "camera.fill")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Camera Access Required")
                            .font(.headline)
                        Text("Enable camera permissions in iOS Settings to scan barcodes, or enter the code manually below.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                    
                case .unavailable:
                    VStack(spacing: 10) {
                        Image(systemName: "barcode.viewfinder")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Camera Unavailable")
                            .font(.headline)
                        Text("Running on Simulator or a device without a camera. Type a barcode or SKU below to test.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                }
                
                if let msg = lastScannedMessage {
                    Text(msg)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.green)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Manual Barcode / SKU Entry")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Enter barcode or SKU...", text: $manualEntry)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .submitLabel(.done)
                            .onSubmit(submitManual)
                        Button("Submit", action: submitManual)
                            .buttonStyle(.borderedProminent)
                            .disabled(manualEntry.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(.horizontal)
                
                Spacer()
            }
            .padding(.top)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear(perform: checkCameraPermission)
        }
    }
    
    private func submitManual() {
        let code = manualEntry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        lastScannedMessage = "Entered: \(code)"
        onScan(code)
        manualEntry = ""
        if !continuous {
            dismiss()
        }
    }
    
    private func checkCameraPermission() {
        guard AVCaptureDevice.default(for: .video) != nil else {
            cameraStatus = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraStatus = .authorized
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    cameraStatus = granted ? .authorized : .denied
                }
            }
        default:
            cameraStatus = .denied
        }
    }
}

struct CameraPreviewRepresentable: UIViewControllerRepresentable {
    let continuous: Bool
    let onCodeScanned: (String) -> Void
    
    func makeUIViewController(context: Context) -> ScannerViewController {
        let vc = ScannerViewController()
        vc.continuous = continuous
        vc.onCodeScanned = onCodeScanned
        return vc
    }
    
    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
}

final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var continuous: Bool = false
    var onCodeScanned: ((String) -> Void)?
    
    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var lastScanTime: Date = .distantPast
    private var lastScannedCode: String = ""
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupSession()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
            }
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.stopRunning()
            }
        }
    }
    
    private func setupSession() {
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video)
        guard let device,
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)
        
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        output.metadataObjectTypes = [.ean8, .ean13, .upce, .code128, .code39, .code93, .qr]
        
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        self.previewLayer = preview
    }
    
    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let code = obj.stringValue, !code.isEmpty else { return }
        
        let now = Date()
        if code == lastScannedCode && now.timeIntervalSince(lastScanTime) < 1.5 {
            return
        }
        lastScannedCode = code
        lastScanTime = now
        
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        onCodeScanned?(code)
    }
}

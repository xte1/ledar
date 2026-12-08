import AVFoundation
import CoreVideo
import Observation
import SwiftUI
import UIKit
import Vision

enum CameraStatus {
    case starting, running, denied, unavailable
}

enum HandGestureType: String, Sendable {
    case none
    case openPalm
    case point
    case pinch
    case fist
    case swipeLeft
    case swipeRight
}

struct HandSample: Sendable {
    let thumbTip: CGPoint
    let indexTip: CGPoint
    let middleTip: CGPoint?
    let ringTip: CGPoint?
    let littleTip: CGPoint?
    let wrist: CGPoint?
    let pinchRatio: CGFloat
    let depthMeters: Float?
    let isLiDARDepth: Bool
    let gesture: HandGestureType
    let imageSize: CGSize
}

@Observable
final class CameraController: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureDepthDataOutputDelegate, @unchecked Sendable {
    private(set) var status: CameraStatus = .starting
    private(set) var rotationAngle: CGFloat = 90
    private(set) var isLiDARAvailable: Bool = false
    private(set) var latestHandDistanceMeters: Float?
    private(set) var latestGesture: HandGestureType = .none

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored var onHand: (@MainActor (HandSample?) -> Void)?

    @ObservationIgnored private let queue = DispatchQueue(label: "com.vision.spatialios.camera")
    @ObservationIgnored private let videoQueue = DispatchQueue(label: "com.vision.spatialios.hands")
    @ObservationIgnored private let depthQueue = DispatchQueue(label: "com.vision.spatialios.lidar.depth")
    @ObservationIgnored private let syncQueue = DispatchQueue(label: "com.vision.spatialios.lidar.sync")

    @ObservationIgnored private let videoOutput = AVCaptureVideoDataOutput()
    @ObservationIgnored private let depthOutput = AVCaptureDepthDataOutput()
    @ObservationIgnored private var depthDataMap: CVPixelBuffer?
    @ObservationIgnored private var isConfigured = false
    @ObservationIgnored private var wantsRunning = false

    @ObservationIgnored private var recentIndexX: [(time: CFTimeInterval, x: CGFloat)] = []
    @ObservationIgnored private var lastSwipeTime: CFTimeInterval = 0

    func start() {
        wantsRunning = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if !granted {
                        self.status = .denied
                    } else if self.wantsRunning {
                        self.configureAndRun()
                    }
                }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        wantsRunning = false
        queue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func setRotation(_ angle: CGFloat) {
        rotationAngle = angle
        queue.async { [weak self] in
            self?.applyRotation(angle)
        }
    }

    private func applyRotation(_ angle: CGFloat) {
        if let vConn = videoOutput.connection(with: .video), vConn.isVideoRotationAngleSupported(angle) {
            vConn.videoRotationAngle = angle
        }
        if let dConn = depthOutput.connection(with: .depthData), dConn.isVideoRotationAngleSupported(angle) {
            dConn.videoRotationAngle = angle
        }
    }

    private func discoverBestSpatialCamera() -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInLiDARDepthCamera, .builtInDualCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: .back
        )
        return discovery.devices.first ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    private func configureAndRun() {
        let angle = rotationAngle
        queue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                guard let device = self.discoverBestSpatialCamera(),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.publish(.unavailable)
                    return
                }

                self.session.beginConfiguration()
                if self.session.canSetSessionPreset(.hd1280x720) {
                    self.session.sessionPreset = .hd1280x720
                }
                self.session.addInput(input)

                self.videoOutput.alwaysDiscardsLateVideoFrames = true
                self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                if self.session.canAddOutput(self.videoOutput) {
                    self.session.addOutput(self.videoOutput)
                }

                let supportsDepth = !device.activeFormat.supportedDepthDataFormats.isEmpty
                if supportsDepth && self.session.canAddOutput(self.depthOutput) {
                    self.session.addOutput(self.depthOutput)
                    self.depthOutput.isFilteringEnabled = true
                    self.depthOutput.alwaysDiscardsLateDepthData = true
                    self.depthOutput.setDelegate(self, callbackQueue: self.depthQueue)

                    if let depthConnection = self.depthOutput.connection(with: .depthData) {
                        depthConnection.isEnabled = true
                    }
                    self.isLiDARAvailable = true
                } else {
                    self.isLiDARAvailable = false
                }

                self.session.commitConfiguration()
                self.isConfigured = true
            }
            self.applyRotation(angle)
            if !self.session.isRunning { self.session.startRunning() }
            self.publish(.running)
        }
    }

    private func publish(_ newStatus: CameraStatus) {
        DispatchQueue.main.async { [weak self] in
            self?.status = newStatus
        }
    }

    func depthDataOutput(_ output: AVCaptureDepthDataOutput,
                         didOutput depthData: AVDepthData,
                         timestamp: CMTime,
                         connection: AVCaptureConnection) {
        let converted: AVDepthData
        if depthData.depthDataType != kCVPixelFormatType_DepthFloat32 {
            converted = depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        } else {
            converted = depthData
        }
        let buffer = converted.depthDataMap
        syncQueue.async { [weak self] in
            self?.depthDataMap = buffer
        }
    }

    private func sampleLiDARDepthMeters(atNormalizedPoint pt: CGPoint) -> Float? {
        var buffer: CVPixelBuffer?
        syncQueue.sync {
            buffer = self.depthDataMap
        }
        guard let depthMap = buffer else { return nil }

        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }

        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        guard width > 0, height > 0 else { return nil }

        let nx = min(max(pt.x, 0.02), 0.98)
        let ny = min(max(1.0 - pt.y, 0.02), 0.98)
        let centerX = Int(nx * CGFloat(width - 1))
        let centerY = Int(ny * CGFloat(height - 1))

        guard let baseAddress = CVPixelBufferGetBaseAddress(depthMap) else { return nil }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(depthMap)

        var values: [Float] = []
        values.reserveCapacity(25)
        for dy in -2...2 {
            let y = min(max(centerY + dy, 0), height - 1)
            let rowPtr = baseAddress.advanced(by: y * bytesPerRow).assumingMemoryBound(to: Float32.self)
            for dx in -2...2 {
                let x = min(max(centerX + dx, 0), width - 1)
                let d = rowPtr[x]
                if d.isFinite && d > 0.08 && d < 5.0 {
                    values.append(d)
                }
            }
        }
        guard !values.isEmpty else { return nil }
        values.sort()
        return values[values.count / 2]
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
        try? handler.perform([request])

        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let sample = request.results?.first.flatMap { buildSample(from: $0, imageSize: size) }

        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.latestHandDistanceMeters = sample?.depthMeters
                self.latestGesture = sample?.gesture ?? .none
                self.onHand?(sample)
            }
        }
    }

    private func buildSample(from hand: VNHumanHandPoseObservation, imageSize: CGSize) -> HandSample? {
        func point(_ joint: VNHumanHandPoseObservation.JointName, minimum: Float = 0.25) -> CGPoint? {
            guard let found = try? hand.recognizedPoint(joint), found.confidence > minimum else { return nil }
            return found.location
        }
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
            hypot((a.x - b.x) * imageSize.width, (a.y - b.y) * imageSize.height)
        }

        guard let thumb = point(.thumbTip, minimum: 0.15),
              let index = point(.indexTip, minimum: 0.15),
              let indexBase = point(.indexMCP) else { return nil }

        let middle = point(.middleTip, minimum: 0.2)
        let ring = point(.ringTip, minimum: 0.2)
        let little = point(.littleTip, minimum: 0.2)
        let wrist = point(.wrist, minimum: 0.25)

        var sizes: [CGFloat] = []
        if let wrist {
            sizes.append(distance(wrist, indexBase))
            if let middleBase = point(.middleMCP) { sizes.append(distance(wrist, middleBase)) }
        }
        if let littleBase = point(.littleMCP) { sizes.append(distance(indexBase, littleBase) * 1.4) }
        if let indexMiddle = point(.indexPIP) { sizes.append(distance(indexBase, indexMiddle) * 2) }
        guard let handSize = sizes.max(), handSize > 1 else { return nil }

        let pinchRatio = distance(thumb, index) / handSize

        let anchorPoint = CGPoint(x: (thumb.x + index.x) * 0.5, y: (thumb.y + index.y) * 0.5)
        let lidarDepth = sampleLiDARDepthMeters(atNormalizedPoint: anchorPoint)
        let isLiDAR = lidarDepth != nil
        let estimatedDepth: Float? = lidarDepth ?? Float(max(0.25, min(2.5, 115.0 / max(20.0, handSize))))

        let gesture = classifyGesture(
            thumb: thumb,
            index: index,
            middle: middle,
            ring: ring,
            little: little,
            wrist: wrist,
            handSize: handSize,
            pinchRatio: pinchRatio
        )

        return HandSample(
            thumbTip: thumb,
            indexTip: index,
            middleTip: middle,
            ringTip: ring,
            littleTip: little,
            wrist: wrist,
            pinchRatio: pinchRatio,
            depthMeters: estimatedDepth,
            isLiDARDepth: isLiDAR,
            gesture: gesture,
            imageSize: imageSize
        )
    }

    private func classifyGesture(
        thumb: CGPoint,
        index: CGPoint,
        middle: CGPoint?,
        ring: CGPoint?,
        little: CGPoint?,
        wrist: CGPoint?,
        handSize: CGFloat,
        pinchRatio: CGFloat
    ) -> HandGestureType {
        let now = CACurrentMediaTime()

        recentIndexX.append((time: now, x: index.x))
        recentIndexX.removeAll { now - $0.time > 0.35 }

        if now - lastSwipeTime > 0.65, let first = recentIndexX.first, let last = recentIndexX.last {
            let dx = last.x - first.x
            let dt = last.time - first.time
            if dt > 0.08 && abs(dx) > 0.24 {
                lastSwipeTime = now
                recentIndexX.removeAll()
                return dx > 0 ? .swipeRight : .swipeLeft
            }
        }

        if pinchRatio < 0.36 {
            return .pinch
        }

        if let wrist {
            let indexDist = hypot(index.x - wrist.x, index.y - wrist.y)
            let middleDist = middle.map { hypot($0.x - wrist.x, $0.y - wrist.y) } ?? indexDist
            let ringDist = ring.map { hypot($0.x - wrist.x, $0.y - wrist.y) } ?? indexDist
            let littleDist = little.map { hypot($0.x - wrist.x, $0.y - wrist.y) } ?? indexDist

            if indexDist < 0.14 && middleDist < 0.14 && ringDist < 0.14 && littleDist < 0.14 {
                return .fist
            }

            if indexDist > 0.20 && middleDist < indexDist * 0.72 && ringDist < indexDist * 0.72 {
                return .point
            }

            if indexDist > 0.19 && middleDist > 0.18 && ringDist > 0.16 {
                return .openPalm
            }
        }

        return .none
    }
}

private final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    var rotationAngle: CGFloat = 90 {
        didSet { setNeedsLayout() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let connection = previewLayer?.connection, connection.isVideoRotationAngleSupported(rotationAngle) {
            connection.videoRotationAngle = rotationAngle
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let rotationAngle: CGFloat

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer?.session = session
        view.previewLayer?.videoGravity = .resizeAspectFill
        view.rotationAngle = rotationAngle
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.rotationAngle = rotationAngle
    }
}

struct CameraPassthroughView: View {
    @Environment(CameraController.self) private var camera

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.18), .black],
                           startPoint: .top, endPoint: .bottom)

            if camera.status == .running {
                CameraPreview(session: camera.session, rotationAngle: camera.rotationAngle)
            } else if camera.status != .starting {
                Text(camera.status == .denied
                     ? "Camera access is off. Enable it in Settings."
                     : "No camera is available on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(40)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

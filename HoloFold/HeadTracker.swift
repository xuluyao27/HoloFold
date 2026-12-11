import AVFoundation
import QuartzCore
import Vision
import simd

/// Estimates the 3D position of the midpoint between the eyes using the front camera + Vision face landmarks.
///
/// Does not rely on TrueDepth: distance is inferred from how many pixels the interpupillary distance spans in the image (about 6.3 cm for adults).
/// Output is in the "unmirrored image coordinate system", in cm: x toward image right, y up, z is the distance to the camera.
final class HeadTracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Sample {
        var position: SIMD3<Float>
        /// Smoothed velocity (cm/s), used at render time to extrapolate and offset processing latency.
        var velocity: SIMD3<Float>
        var time: CFTimeInterval
    }

    /// Used only so the system can compute the video's rotation relative to the interface; not visible itself.
    let previewLayer = AVCaptureVideoPreviewLayer()
    /// State-change callback, called on the main thread.
    var onStateChange: ((TrackingState) -> Void)?

    private static let interpupillaryDistanceCm: Float = 6.3

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "holofold.headtracker", qos: .userInteractive)
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    private var isConfigured = false

    // Everything below is accessed only on the capture queue
    private let request = VNDetectFaceLandmarksRequest()
    private var filter = OneEuroFilter()
    private var lastFaceTime: CFTimeInterval = 0
    private var lastFilterTime: CFTimeInterval = 0
    private var horizontalFieldOfView: Float = 60
    private var reportedState: TrackingState?

    private let lock = NSLock()
    private var latestSample: Sample?
    private var diagnosticsStorage = Diagnostics()

    /// For debugging: how the camera and face detection are running.
    struct Diagnostics {
        var frames = 0
        var faces = 0
        var imageSize = SIMD2<Float>(0, 0)
        var fieldOfView: Float = 0
        var pupilDistancePx: Float = 0
        var raw = SIMD3<Float>(0, 0, 0)
        var mirrored = false
        var rotationAngle: Float = 0
        var faceRoll: Float = 0
        var processingMs: Float = 0
    }

    var diagnostics: Diagnostics {
        lock.lock()
        defer { lock.unlock() }
        return diagnosticsStorage
    }

    /// Most recent successful eye position (thread-safe).
    var latest: Sample? {
        lock.lock()
        defer { lock.unlock() }
        return latestSample
    }

    // MARK: Start / stop

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted { self.configureAndRun() } else { self.report(.unauthorized) }
                }
            }
        default:
            report(.unauthorized)
        }
    }

    func stop() {
        guard isConfigured else { return }
        queue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configureAndRun() {
        if !isConfigured {
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input), session.canAddOutput(output) else {
                report(.unavailable)
                return
            }
            session.beginConfiguration()
            session.sessionPreset = .vga640x480
            session.addInput(input)
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            session.addOutput(output)
            session.commitConfiguration()
            Self.selectFastFormat(for: device)

            if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            let fov = device.activeFormat.videoFieldOfView
            queue.async { self.horizontalFieldOfView = fov }

            previewLayer.session = session
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            rotationCoordinator = coordinator
            applyRotation(coordinator.videoRotationAngleForHorizonLevelPreview)
            rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, change in
                guard let angle = change.newValue else { return }
                self?.applyRotation(angle)
            }
            isConfigured = true
        }
        report(.searching)
        queue.async { [session] in
            if !session.isRunning { session.startRunning() }
        }
    }

    /// Switch to a 60 fps, roughly 720p format: a higher frame rate lowers latency, and a higher resolution measures the interpupillary distance more accurately (steadier distance).
    /// If no suitable format is found, keep the default 640×480 / 30 fps.
    private static func selectFastFormat(for device: AVCaptureDevice) {
        func dimensions(_ format: AVCaptureDevice.Format) -> CMVideoDimensions {
            CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        }
        let candidates = device.formats
            .filter { format in
                let size = dimensions(format)
                return size.width >= 1280 && size.width <= 1920
                    && format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 }
            }
            .sorted { dimensions($0).width * dimensions($0).height < dimensions($1).width * dimensions($1).height }
        guard let format = candidates.first, (try? device.lockForConfiguration()) != nil else { return }
        device.activeFormat = format
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 60)
        device.unlockForConfiguration()
    }

    /// Keep the output video upright relative to the interface, so the image's "right/up" matches the interface's "right/up".
    private func applyRotation(_ angle: CGFloat) {
        for connection in [output.connection(with: .video), previewLayer.connection].compactMap({ $0 })
        where connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    private func report(_ state: TrackingState) {
        DispatchQueue.main.async { self.onStateChange?(state) }
    }

    // MARK: Per-frame processing

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = CACurrentMediaTime()
        let width = Float(CVPixelBufferGetWidth(pixelBuffer))
        let height = Float(CVPixelBufferGetHeight(pixelBuffer))

        // The system may automatically mirror the front camera image horizontally; read the actual state here and convert everything to "unmirrored" coordinates later.
        let mirrored = connection.isVideoMirrored
        lock.lock()
        diagnosticsStorage.frames += 1
        diagnosticsStorage.imageSize = SIMD2(width, height)
        diagnosticsStorage.fieldOfView = horizontalFieldOfView
        diagnosticsStorage.mirrored = mirrored
        diagnosticsStorage.rotationAngle = Float(connection.videoRotationAngle)
        lock.unlock()

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        try? handler.perform([request])

        // Take the largest face in the image.
        let face = request.results?.max { $0.boundingBox.width < $1.boundingBox.width }
        let imageSize = CGSize(width: CGFloat(width), height: CGFloat(height))
        guard let landmarks = face?.landmarks,
              let left = Self.center(of: landmarks.leftPupil ?? landmarks.leftEye, imageSize: imageSize),
              let right = Self.center(of: landmarks.rightPupil ?? landmarks.rightEye, imageSize: imageSize) else {
            if now - lastFaceTime > 0.5 { setState(.searching) }
            return
        }

        let pupilDistance = simd_distance(left, right)
        guard pupilDistance > 4 else { return }

        // The field of view is along the sensor's long edge; pixels are square, so both directions share the same focal length.
        let focal = max(width, height) / 2 / tan(horizontalFieldOfView * .pi / 360)
        let z = focal * Self.interpupillaryDistanceCm / pupilDistance
        let mid = (left + right) / 2
        let x = (mid.x - width / 2) * z / focal
        let raw = SIMD3<Float>(mirrored ? -x : x, (mid.y - height / 2) * z / focal, z)

        // When the face reappears after being lost for a while, don't slide slowly over from the old position.
        if now - lastFaceTime > 0.5 { filter.reset() }
        let filtered = filter.filter(raw, dt: Float(now - lastFilterTime))
        lastFilterTime = now
        lastFaceTime = now

        lock.lock()
        latestSample = Sample(position: filtered, velocity: filter.velocity, time: now)
        diagnosticsStorage.faces += 1
        diagnosticsStorage.pupilDistancePx = pupilDistance
        diagnosticsStorage.raw = raw
        diagnosticsStorage.faceRoll = face?.roll?.floatValue ?? 0
        diagnosticsStorage.processingMs = Float(CACurrentMediaTime() - now) * 1000
        lock.unlock()
        setState(.tracking)
    }

    private func setState(_ state: TrackingState) {
        guard state != reportedState else { return }
        reportedState = state
        report(state)
    }

    /// Center of the landmark region, in image coordinates (origin at bottom-left, pixels).
    private static func center(of region: VNFaceLandmarkRegion2D?, imageSize: CGSize) -> SIMD2<Float>? {
        guard let region, region.pointCount > 0 else { return nil }
        let points = region.pointsInImage(imageSize: imageSize)
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return SIMD2(Float(sum.x), Float(sum.y)) / Float(points.count)
    }
}

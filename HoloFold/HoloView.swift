import MetalKit
import os
import SwiftUI
import UIKit

/// View that hosts the Metal output: observes the hinge angle, queries the fold and camera positions, and handles gestures.
final class HoloView: UIView {
    let renderer: HoloRenderer?
    let tracker = HeadTracker()

    private let model: HoloModel
    private let metalView: MTKView
    private var statusTimer: Timer?

    init(model: HoloModel) {
        self.model = model
        let device = MTLCreateSystemDefaultDevice()
        metalView = MTKView(frame: .zero, device: device)
        renderer = device.flatMap(HoloRenderer.init(device:))
        super.init(frame: .zero)

        backgroundColor = .black
        metalView.colorPixelFormat = .bgra8Unorm_srgb
        metalView.preferredFramesPerSecond = 120
        metalView.delegate = renderer
        addSubview(metalView)

        // The preview layer exists only so the system can compute the video rotation angle; it does not need to be visible.
        tracker.previewLayer.frame = CGRect(x: 0, y: 0, width: 2, height: 2)
        tracker.previewLayer.opacity = 0
        layer.addSublayer(tracker.previewLayer)
        renderer?.tracker = tracker
        tracker.onStateChange = { [weak self] state in
            self?.model.tracking = state
        }

        addInteraction(UIHingeInteraction { [weak self] _, update in
            self?.hingeChanged(update.hinge)
        })

        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handlePan)))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(handlePinch)))
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.require(toFail: doubleTap)
        addGestureRecognizer(tap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func layoutSubviews() {
        super.layoutSubviews()
        metalView.frame = bounds
        updateRegions()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Showcase use: keep the screen always on.
        UIApplication.shared.isIdleTimerDisabled = window != nil
        statusTimer?.invalidate()
        guard window != nil else { return }
        statusTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.publishStatus()
        }
    }

    func setActive(_ active: Bool) {
        metalView.isPaused = !active
        if active { tracker.start() } else { tracker.stop() }
    }

    // MARK: Device state

    private func hingeChanged(_ hinge: UIHinge?) {
        if let hinge {
            renderer?.targetAngle = Float(hinge.angle)
            model.hingeDegrees = Double(hinge.angle) * 180 / .pi
        } else {
            // No hinge (or detached from the hierarchy that provides hinge info): treat as fully unfolded.
            renderer?.targetAngle = .pi
            model.hingeDegrees = nil
        }
        updateRegions()
    }

    /// Ask the system where the fold and the camera cutout are within this view.
    private func updateRegions() {
        guard let renderer, bounds.width > 0, bounds.height > 0 else { return }

        // Fold: it only counts if it spans the view in one direction.
        let fold = reservedRegions(kind: .division, options: [.includeInactive])
            .map(\.frame)
            .first { $0.width >= bounds.width * 0.9 || $0.height >= bounds.height * 0.9 }
        renderer.fold = fold

        // Camera: the smallest occlusion region is the camera cutout, so take its center; if none is found, assume top center.
        let occlusion = reservedRegions(kind: .occlusion, options: [.includeInactive]).map(\.frame)
            .min { $0.width * $0.height < $1.width * $1.height }
        renderer.cameraPoint = occlusion.map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGPoint(x: bounds.midX, y: 8)

        #if DEBUG
        let summary = "bounds=\(bounds.size) fold=\(String(describing: fold)) occlusion=\(String(describing: occlusion)) "
            + "all=\(reservedRegions(kind: .division, options: [.includeInactive]) + reservedRegions(kind: .occlusion, options: [.includeInactive]))"
        if summary != lastRegionSummary {
            lastRegionSummary = summary
            Logger(subsystem: "HoloFold", category: "regions").notice("\(summary, privacy: .public)")
        }
        #endif
    }

    #if DEBUG
    private var lastRegionSummary = ""
    #endif

    private func publishStatus() {
        guard let renderer else { return }
        if model.layoutMode != renderer.layout.mode { model.layoutMode = renderer.layout.mode }
        let distance = Double(renderer.eyeDistanceCm.rounded())
        if model.eyeDistanceCm != distance { model.eyeDistanceCm = distance }

        #if DEBUG
        let d = tracker.diagnostics
        func f(_ v: SIMD3<Float>) -> String { String(format: "(%.1f, %.1f, %.1f)", v.x, v.y, v.z) }
        print("[diag] state=\(model.tracking) hinge=\(model.hingeDegrees.map { String(format: "%.0f", $0) } ?? "nil")"
            + " mode=\(renderer.layout.mode) bounds=\(Int(bounds.width))x\(Int(bounds.height))"
            + " fold=\(renderer.fold.map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" } ?? "nil")"
            + " cam=\(renderer.cameraPoint.map { "\(Int($0.x)),\(Int($0.y))" } ?? "nil")"
            + " frames=\(d.frames) faces=\(d.faces) img=\(Int(d.imageSize.x))x\(Int(d.imageSize.y)) fov=\(d.fieldOfView)"
            + " mirrored=\(d.mirrored) rot=\(Int(d.rotationAngle)) roll=\(String(format: "%.2f", d.faceRoll)) ms=\(String(format: "%.1f", d.processingMs))"
            + " ipdPx=\(Int(d.pupilDistancePx)) rawCam=\(f(d.raw)) tracked=\(renderer.isEyeTracked) eye=\(f(renderer.currentEye))"
        )
        #endif
    }

    // MARK: Gestures (manually change the viewpoint when there is no eye tracking)

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let renderer else { return }
        let delta = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        renderer.manualYaw -= Float(delta.x) * 0.006
        renderer.manualPitch += Float(delta.y) * 0.006
        renderer.manualYaw = min(max(renderer.manualYaw, -1.2), 1.2)
        renderer.manualPitch = min(max(renderer.manualPitch, -1.0), 1.0)
        renderer.lastManualInput = CACurrentMediaTime()
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard let renderer else { return }
        renderer.manualZoom = min(max(renderer.manualZoom / Float(gesture.scale), 0.5), 2.5)
        gesture.scale = 1
        renderer.lastManualInput = CACurrentMediaTime()
    }

    @objc private func handleDoubleTap() {
        renderer?.manualYaw = 0
        renderer?.manualPitch = 0
        renderer?.manualZoom = 1
    }

    @objc private func handleTap() {
        model.showHUD.toggle()
    }
}

/// Bridges HoloView into SwiftUI. Settings are passed in as explicit parameters; changes trigger updateUIView.
struct HoloContainer: UIViewRepresentable {
    let model: HoloModel
    var preset: HoloPreset
    var stance: HoloLayout.Stance?
    var importedURL: URL?
    var showGrid: Bool
    var autoSway: Bool
    var mirrorX: Bool
    var distanceScale: Double
    var isActive: Bool

    final class Coordinator {
        var loaded: (HoloPreset, URL?)?
        var active: Bool?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> HoloView {
        HoloView(model: model)
    }

    func updateUIView(_ view: HoloView, context: Context) {
        guard let renderer = view.renderer else { return }
        renderer.holoScene.showGrid = showGrid
        renderer.stance = stance
        renderer.autoSway = autoSway
        renderer.mirrorX = mirrorX
        renderer.distanceScale = Float(distanceScale)

        let coordinator = context.coordinator
        if coordinator.active != isActive {
            coordinator.active = isActive
            view.setActive(isActive)
        }
        if coordinator.loaded?.0 != preset || coordinator.loaded?.1 != importedURL {
            coordinator.loaded = (preset, importedURL)
            do {
                renderer.holoScene.setContent(try HoloContent.make(preset, importedURL: importedURL))
            } catch {
                renderer.holoScene.setContent(nil)
                let message = error.localizedDescription
                DispatchQueue.main.async { model.importError = message }
            }
        }
    }
}

import MetalKit
import SceneKit
import simd

/// Each frame: compute the current fold layout and eye position, then render the same scene once for each of the two panels.
final class HoloRenderer: NSObject, MTKViewDelegate {
    /// iPhone 3x display at 460 ppi → about 60.4 pt per centimeter.
    static let pointsPerCm: Float = 460 / 3 / 2.54

    let holoScene = HoloScene()

    // Inputs written by HoloView (main thread)
    var fold: CGRect?
    var stance: HoloLayout.Stance?
    var targetAngle: Float = .pi
    /// Position of the front camera in view coordinates.
    var cameraPoint: CGPoint?
    var tracker: HeadTracker?
    var autoSway = true
    var mirrorX = false
    var distanceScale: Float = 1
    var manualYaw: Float = 0
    var manualPitch: Float = 0
    var manualZoom: Float = 1
    var lastManualInput: CFTimeInterval = 0

    private(set) var layout = HoloLayout.make(viewSize: .zero, fold: nil, angle: .pi, pointsPerCm: HoloRenderer.pointsPerCm)
    /// Whether the current frame is using the camera-tracked eye position.
    private(set) var isEyeTracked = false
    private(set) var eyeDistanceCm: Float = 0

    private let commandQueue: MTLCommandQueue
    private let renderer: SCNRenderer
    private let device: MTLDevice
    private let sampleCount = 4
    private var msaaColor: MTLTexture?
    private var msaaDepth: MTLTexture?
    private var angle: Float = .pi
    private var eye: SIMD3<Float>?
    /// Eye position currently used for rendering (world coordinates, cm).
    var currentEye: SIMD3<Float> { eye ?? .zero }
    private var lastFrameTime: CFTimeInterval = 0

    init?(device: MTLDevice) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        commandQueue = queue
        renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = holoScene.scene
        renderer.autoenablesDefaultLighting = false
        // The render pass we supply ourselves clears depth the conventional way (far is 1).
        renderer.usesReverseZ = false
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(max(now - lastFrameTime, 0), 0.1))
        lastFrameTime = now

        // The system decides how often the hinge angle updates; smooth it slightly to avoid visual jumps.
        angle += (targetAngle - angle) * (1 - exp(-dt * 20))
        layout = HoloLayout.make(viewSize: view.bounds.size, fold: fold, angle: angle, pointsPerCm: Self.pointsPerCm, stance: stance)
        holoScene.apply(layout: layout)

        let target = targetEye(now: now)
        let follow: Float = isEyeTracked ? 60 : 8
        let current = eye.map { $0 + (target - $0) * (1 - exp(-dt * follow)) } ?? target
        eye = current
        holoScene.updateCameras(layout: layout, eye: current)
        holoScene.update(time: now, layout: layout)

        guard view.bounds.width > 0,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let (color, depth) = renderTargets(matching: drawable.texture) else { return }

        let scale = CGFloat(drawable.texture.width) / view.bounds.width
        for (index, panel) in layout.panels.enumerated() {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = color
            pass.colorAttachments[0].resolveTexture = drawable.texture
            // The second panel must preserve what the first one has already drawn.
            pass.colorAttachments[0].loadAction = index == 0 ? .clear : .load
            pass.colorAttachments[0].storeAction = .storeAndMultisampleResolve
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            pass.depthAttachment.texture = depth
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .dontCare
            pass.depthAttachment.clearDepth = 1

            renderer.pointOfView = holoScene.cameraNodes[index]
            let viewport = CGRect(x: panel.viewport.minX * scale, y: panel.viewport.minY * scale,
                                  width: panel.viewport.width * scale, height: panel.viewport.height * scale)
            renderer.render(atTime: now, viewport: viewport, commandBuffer: commandBuffer, passDescriptor: pass)
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: Eye position

    private func targetEye(now: CFTimeInterval) -> SIMD3<Float> {
        if let sample = tracker?.latest, now - sample.time < 0.6,
           let cameraPoint, let panel = layout.panel(containing: cameraPoint) {
            // The camera is mounted on this panel, facing outward: "right" in its image is the viewer's "left".
            // There are tens of milliseconds of latency between capturing a frame and showing the result; extrapolate ahead a little using the current velocity to offset it.
            let lead = Float(min(now - sample.time, 0.05)) + 0.03
            let p = (sample.position + sample.velocity * lead) * distanceScale
            let x = mirrorX ? p.x : -p.x
            isEyeTracked = true
            eyeDistanceCm = p.z
            return panel.worldPoint(viewPoint: cameraPoint) + panel.right * x + panel.up * p.y + panel.normal * p.z
        }
        isEyeTracked = false

        // Manual viewpoint: orbit the default eye position around the center of the stage.
        let pivot = layout.stageCenter + (layout.hasFloor ? SIMD3(0, layout.stageRadius, 0) : .zero)
        let offset = layout.defaultEye - pivot
        let distance = simd_length(offset)
        var yaw = manualYaw
        var pitch = asin(offset.y / distance) + manualPitch
        if autoSway, now - lastManualInput > 3 {
            yaw += Float(sin(now * 0.8)) * 0.38
            pitch += Float(sin(now * 0.53)) * 0.1
        }
        yaw = min(max(yaw, -1.2), 1.2)
        pitch = layout.hasFloor ? min(max(pitch, 0.2), 1.3) : min(max(pitch, -1.0), 1.0)
        let direction = SIMD3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
        eyeDistanceCm = distance * manualZoom
        return pivot + direction * distance * manualZoom
    }

    // MARK: Render targets

    /// Multisampled color/depth buffers; their contents must persist between the two render passes, so the system-provided transient buffers can't be used.
    private func renderTargets(matching target: MTLTexture) -> (MTLTexture, MTLTexture)? {
        if let msaaColor, let msaaDepth, msaaColor.width == target.width, msaaColor.height == target.height {
            return (msaaColor, msaaDepth)
        }
        func make(_ format: MTLPixelFormat) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: target.width,
                                                                      height: target.height, mipmapped: false)
            descriptor.textureType = .type2DMultisample
            descriptor.sampleCount = sampleCount
            descriptor.usage = .renderTarget
            descriptor.storageMode = .private
            return device.makeTexture(descriptor: descriptor)
        }
        msaaColor = make(target.pixelFormat)
        msaaDepth = make(.depth32Float)
        guard let msaaColor, let msaaDepth else { return nil }
        return (msaaColor, msaaDepth)
    }
}

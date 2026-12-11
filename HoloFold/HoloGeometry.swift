import CoreGraphics
import simd

// Geometric core of the foldable-screen "holographic" display.
//
// World coordinates are in centimeters. Each half of the screen is a rectangle in the world (HoloPanel).
// Each half is rendered once from the eye position using generalized off-axis perspective projection (Kooima 2008),
// so the two images join seamlessly at the fold and objects appear to stand between the two halves.

/// A physical screen panel: the region it occupies in the view, and its three corners in the world.
struct HoloPanel {
    /// The panel's region in view coordinates (pt, origin at top-left).
    var viewport: CGRect
    /// Bottom-left, bottom-right and top-left corners as seen from the viewer's side (world coordinates, cm).
    var pa: SIMD3<Float>
    var pb: SIMD3<Float>
    var pc: SIMD3<Float>

    var right: SIMD3<Float> { simd_normalize(pb - pa) }
    var up: SIMD3<Float> { simd_normalize(pc - pa) }
    /// Normal pointing toward the viewer's side.
    var normal: SIMD3<Float> { simd_normalize(simd_cross(right, up)) }
    var width: Float { simd_length(pb - pa) }
    var height: Float { simd_length(pc - pa) }
    var center: SIMD3<Float> { pa + (pb - pa) * 0.5 + (pc - pa) * 0.5 }

    /// World transform of the camera node: located at the eye, with axes aligned to the panel (looking at the panel).
    func cameraTransform(eye: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(right, 0), SIMD4(up, 0), SIMD4(normal, 0), SIMD4(eye, 1)
        ))
    }

    /// Distance from the eye to the panel plane (clamped to a small positive value when the eye is behind the panel).
    func eyeDistance(_ eye: SIMD3<Float>) -> Float {
        max(simd_dot(normal, eye - pa), 0.5)
    }

    /// Off-axis projection matrix with the panel rectangle as the "window" (OpenGL convention, depth -1...1).
    func projection(eye: SIMD3<Float>, near: Float, far: Float) -> simd_float4x4 {
        let va = pa - eye, vb = pb - eye, vc = pc - eye
        let d = eyeDistance(eye)
        let l = simd_dot(right, va) * near / d
        let r = simd_dot(right, vb) * near / d
        let b = simd_dot(up, va) * near / d
        let t = simd_dot(up, vc) * near / d
        return simd_float4x4(columns: (
            SIMD4(2 * near / (r - l), 0, 0, 0),
            SIMD4(0, 2 * near / (t - b), 0, 0),
            SIMD4((r + l) / (r - l), (t + b) / (t - b), -(far + near) / (far - near), -1),
            SIMD4(0, 0, -2 * far * near / (far - near), 0)
        ))
    }

    /// The world coordinate on the panel surface that a view point corresponds to.
    func worldPoint(viewPoint p: CGPoint) -> SIMD3<Float> {
        let u = Float((p.x - viewport.minX) / viewport.width)
        let v = Float((viewport.maxY - p.y) / viewport.height)
        return pa + (pb - pa) * u + (pc - pa) * v
    }

    /// Where in the view a world point lands when seen from the eye (used for self-checks).
    func viewPoint(world p: SIMD3<Float>, eye: SIMD3<Float>, near: Float = 0.5, far: Float = 500) -> CGPoint {
        let view = cameraTransform(eye: eye).inverse
        let clip = projection(eye: eye, near: near, far: far) * view * SIMD4(p, 1)
        let ndc = SIMD2(clip.x, clip.y) / clip.w
        return CGPoint(
            x: viewport.minX + CGFloat((ndc.x + 1) / 2) * viewport.width,
            y: viewport.maxY - CGFloat((ndc.y + 1) / 2) * viewport.height
        )
    }
}

/// The virtual room "behind" the screen (an axis-aligned box in world coordinates, cm).
/// The screen looks into this room like a window; when the head moves, the far walls shift the most relative to the screen bezel, which is the main source of depth.
struct HoloRoom: Equatable {
    var min: SIMD3<Float>
    var max: SIMD3<Float>
    var size: SIMD3<Float> { max - min }
    var center: SIMD3<Float> { (min + max) / 2 }
}

/// The overall layout for the current fold posture.
struct HoloLayout {
    /// How the device is positioned, which determines how world coordinates are set up.
    enum Stance: Equatable {
        /// Table: one half of the screen lies on the table as the "floor", and the other stands up as the "back wall".
        /// When floorFirst is true, the floor is the left/top half in the view.
        case table(floorFirst: Bool)
        /// Handheld: the two halves fold in symmetrically like an open book, and objects float in the angle between them.
        case handheld
    }

    enum Mode: Equatable {
        case table, handheld
        /// No fold (ordinary screen): a single panel, with objects floating in front of the screen.
        case flat
    }

    var mode: Mode
    /// Panel order is always [left/top, right/bottom] in the view.
    var panels: [HoloPanel]
    /// Anchor point for placing objects: on the floor in table stance, otherwise the floating center.
    var stageCenter: SIMD3<Float>
    /// Reference radius of the object (cm).
    var stageRadius: Float
    /// Default eye position used when there is no eye tracking.
    var defaultEye: SIMD3<Float>
    /// The virtual room behind the screen. Side lengths are whole centimeters so that grid lines align at the corners.
    var room: HoloRoom

    var hasFloor: Bool { mode == .table }

    /// The range of motion for things that move in the scene (fish, snowflakes, bouncing balls, ...):
    /// from deep in the room all the way to in front of the screen, where the stage sits.
    var playVolume: HoloRoom {
        let front = mode == .table ? room.max.z - 1 : stageCenter.z + stageRadius
        return HoloRoom(min: SIMD3(room.min.x + 1, room.min.y, -14),
                        max: SIMD3(room.max.x - 1, Swift.min(room.max.y - 1, room.min.y + 12), front))
    }

    /// Which panel a view point falls on.
    func panel(containing point: CGPoint) -> HoloPanel? {
        panels.first { $0.viewport.contains(point) } ?? panels.first
    }

    /// - Parameters:
    ///   - viewSize: View size (pt).
    ///   - fold: Rectangle of the fold region in view coordinates; pass nil if there is no fold.
    ///   - angle: Hinge angle (radians, π is fully unfolded).
    ///   - pointsPerCm: Points per centimeter.
    ///   - stance: Stance; nil means automatic (table for a horizontal fold, handheld for a vertical fold).
    static func make(viewSize: CGSize, fold: CGRect?, angle: Float, pointsPerCm: Float, stance: Stance? = nil) -> HoloLayout {
        let W = Float(viewSize.width), H = Float(viewSize.height)
        let theta = min(max(angle, .pi / 6), .pi)

        guard let fold, W > 0, H > 0 else {
            let w = W / pointsPerCm, h = H / pointsPerCm
            let panel = HoloPanel(
                viewport: CGRect(origin: .zero, size: viewSize),
                pa: SIMD3(-w / 2, -h / 2, 0), pb: SIMD3(w / 2, -h / 2, 0), pc: SIMD3(-w / 2, h / 2, 0)
            )
            let r = min(w, h) * 0.3
            let room = HoloRoom(min: SIMD3(-(w * 0.8).rounded(.up), -(h * 0.65).rounded(.up), -20),
                                max: SIMD3((w * 0.8).rounded(.up), (h * 0.65).rounded(.up), 0))
            return HoloLayout(mode: .flat, panels: [panel], stageCenter: SIMD3(0, 0, r * 1.15),
                              stageRadius: r, defaultEye: SIMD3(0, 0, 38), room: room)
        }

        // The fold spans the view's width → horizontal fold, so the panels are top/bottom; otherwise left/right.
        let horizontal = fold.width >= fold.height
        let viewports: [CGRect]
        let origin: SIMD2<Float>          // Midpoint of the fold (view coordinates)
        let towardSecond: SIMD2<Float>    // From the fold toward the second panel (view coordinates, y down)
        let along: Float                  // Length along the fold (cm)
        let depths: [Float]               // Width of each panel perpendicular to the fold (cm)
        if horizontal {
            let yf = CGFloat(fold.midY)
            viewports = [CGRect(x: 0, y: 0, width: viewSize.width, height: yf),
                         CGRect(x: 0, y: yf, width: viewSize.width, height: viewSize.height - yf)]
            origin = SIMD2(W / 2, Float(yf))
            towardSecond = SIMD2(0, 1)
            along = W / pointsPerCm
            depths = [Float(yf) / pointsPerCm, (H - Float(yf)) / pointsPerCm]
        } else {
            let xf = CGFloat(fold.midX)
            viewports = [CGRect(x: 0, y: 0, width: xf, height: viewSize.height),
                         CGRect(x: xf, y: 0, width: viewSize.width - xf, height: viewSize.height)]
            origin = SIMD2(Float(xf), H / 2)
            towardSecond = SIMD2(1, 0)
            along = H / pointsPerCm
            depths = [Float(xf) / pointsPerCm, (W - Float(xf)) / pointsPerCm]
        }

        /// Build the panels from a "view point → world point" mapping: map each viewport's bottom-left, bottom-right and top-left corners.
        /// As long as the mapping is an isometry without mirroring, the panels' right/up/normal directions come out correct automatically.
        func panels(_ world: (CGPoint) -> SIMD3<Float>) -> [HoloPanel] {
            viewports.map { vp in
                HoloPanel(viewport: vp,
                          pa: world(CGPoint(x: vp.minX, y: vp.maxY)),
                          pb: world(CGPoint(x: vp.maxX, y: vp.maxY)),
                          pc: world(CGPoint(x: vp.minX, y: vp.minY)))
            }
        }
        func offset(_ p: CGPoint) -> SIMD2<Float> {
            (SIMD2(Float(p.x), Float(p.y)) - origin) / pointsPerCm
        }

        switch stance ?? (horizontal ? .table(floorFirst: false) : .handheld) {
        case .table(let floorFirst):
            // World: X runs along the fold (to the viewer's right), Y is up, and the floor lies in the Y=0 plane, extending along +Z toward the viewer.
            let towardFloor = floorFirst ? -towardSecond : towardSecond
            let xAxis = SIMD2(towardFloor.y, -towardFloor.x)
            let result = panels { p in
                let d = offset(p)
                let s = simd_dot(d, xAxis), q = simd_dot(d, towardFloor)
                return q >= 0 ? SIMD3(s, 0, q) : SIMD3(s, -q * sin(theta), -q * cos(theta))
            }
            let floorDepth = depths[floorFirst ? 0 : 1]
            let r = min(along / 2, floorDepth / 2) * 0.7
            // The room's floor is the tabletop (Y=0), extending from the physical floor panel to 22 cm behind the back-wall panel.
            let wallHeight = depths[floorFirst ? 1 : 0]
            let halfWidth = (along * 0.8).rounded(.up)
            let room = HoloRoom(min: SIMD3(-halfWidth, 0, -22),
                                max: SIMD3(halfWidth, Swift.max((wallHeight * 1.8).rounded(.up), 14), floorDepth.rounded(.up)))
            return HoloLayout(mode: .table, panels: result, stageCenter: SIMD3(0, 0, floorDepth * 0.5),
                              stageRadius: r, defaultEye: SIMD3(0, 22, floorDepth * 0.5 + 24), room: room)

        case .handheld:
            // World: +Z is the bisector of the angle between the two panels (pointing at the viewer), and Y is the view's "up".
            let a = theta / 2
            let result = panels { p in
                let d = offset(p)
                let q = simd_dot(d, towardSecond)
                return horizontal
                    ? SIMD3(d.x, -q * sin(a), abs(q) * cos(a))
                    : SIMD3(q * sin(a), -d.y, abs(q) * cos(a))
            }
            let r = min(min(depths[0], depths[1]) * 0.38, along * 0.3)
            // Keep the object's bounding sphere just clear of the panels on both sides.
            let z = r / max(sin(a), 0.3) * 1.15
            let wing = Swift.max(depths[0], depths[1])
            let half: SIMD2<Float> = horizontal
                ? SIMD2((along * 0.8).rounded(.up), (wing * 1.6).rounded(.up))
                : SIMD2((wing * 1.6).rounded(.up), (along * 0.65).rounded(.up))
            let room = HoloRoom(min: SIMD3(-half.x, -half.y, -20), max: SIMD3(half.x, half.y, wing.rounded(.up)))
            return HoloLayout(mode: .handheld, panels: result, stageCenter: SIMD3(0, 0, z),
                              stageRadius: r, defaultEye: SIMD3(0, 2, z + 32), room: room)
        }
    }
}

/// One Euro filter: smooths heavily at rest to remove jitter, and loosens automatically during fast motion to reduce lag.
struct OneEuroFilter {
    var minCutoff: Float = 1.5
    var beta: Float = 0.1
    var dCutoff: Float = 1.0
    private var x: SIMD3<Float>?
    private var dx = SIMD3<Float>(repeating: 0)

    /// Smoothed velocity (units/second), used to extrapolate and offset latency.
    var velocity: SIMD3<Float> { dx }

    private func alpha(cutoff: Float, dt: Float) -> Float {
        let tau = 1 / (2 * .pi * cutoff)
        return 1 / (1 + tau / dt)
    }

    mutating func reset() { x = nil; dx = .zero }

    mutating func filter(_ value: SIMD3<Float>, dt: Float) -> SIMD3<Float> {
        guard let prev = x, dt > 0 else { x = value; return value }
        let rawDx = (value - prev) / dt
        dx += (rawDx - dx) * alpha(cutoff: dCutoff, dt: dt)
        let cutoff = minCutoff + beta * simd_length(dx)
        let out = prev + (value - prev) * alpha(cutoff: cutoff, dt: dt)
        x = out
        return out
    }
}

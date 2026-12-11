import SceneKit
import UIKit
import simd

/// SceneKit scene: the virtual room behind the screen, the lighting, and the showcased object placed in the angle between the panels.
final class HoloScene {
    let scene = SCNScene()
    /// One camera per panel, all located at the eye, each with its projection aimed at its own panel.
    let cameraNodes: [SCNNode]

    /// The five faces of the virtual room: floor, ceiling, back wall, left wall, right wall.
    private let wallNodes: [SCNNode]
    /// Small glowing orbs floating deep in the room, giving "behind the screen" reference points at varying distances.
    private let orbNodes: [SCNNode]
    private var orbAnchors: [SIMD3<Float>] = []
    private var appliedRoom: HoloRoom?
    private let stageNode = SCNNode()
    private let pivotNode = SCNNode()
    private let lightNode = SCNNode()
    private var content: HoloContent?
    private let gridImage = HoloScene.makeGridImage()

    var showGrid = true {
        didSet {
            guard showGrid != oldValue else { return }
            wallNodes.forEach { applyWallMaterial($0.geometry as! SCNPlane) }
        }
    }

    init() {
        cameraNodes = (0..<2).map { _ in
            let node = SCNNode()
            node.camera = SCNCamera()
            return node
        }
        wallNodes = (0..<5).map { _ in
            let node = SCNNode(geometry: SCNPlane(width: 1, height: 1))
            node.castsShadow = false
            return node
        }
        let orbColors = [
            UIColor(red: 1.0, green: 0.35, blue: 0.75, alpha: 1),
            UIColor(red: 0.3, green: 0.9, blue: 1.0, alpha: 1),
            UIColor(red: 0.75, green: 0.6, blue: 1.0, alpha: 1),
            UIColor(white: 1, alpha: 1),
        ]
        orbNodes = (0..<18).map { index in
            let sphere = SCNSphere(radius: 1)
            sphere.segmentCount = 16
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = orbColors[index % orbColors.count]
            sphere.firstMaterial = material
            let node = SCNNode(geometry: sphere)
            node.castsShadow = false
            return node
        }

        scene.background.contents = UIColor.black
        scene.lightingEnvironment.contents = HoloScene.makeEnvironmentImage()
        scene.lightingEnvironment.intensity = 0.55

        cameraNodes.forEach(scene.rootNode.addChildNode)
        wallNodes.forEach {
            applyWallMaterial($0.geometry as! SCNPlane)
            scene.rootNode.addChildNode($0)
        }
        orbNodes.forEach(scene.rootNode.addChildNode)

        let spot = SCNLight()
        spot.type = .spot
        spot.intensity = 800
        spot.spotInnerAngle = 35
        spot.spotOuterAngle = 80
        spot.castsShadow = true
        spot.shadowMapSize = CGSize(width: 2048, height: 2048)
        spot.shadowSampleCount = 16
        spot.shadowRadius = 5
        spot.shadowColor = UIColor(white: 0, alpha: 0.7)
        spot.zNear = 1
        spot.zFar = 120
        lightNode.light = spot
        scene.rootNode.addChildNode(lightNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 120
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        scene.rootNode.addChildNode(stageNode)
        stageNode.addChildNode(pivotNode)
    }

    // MARK: Layout

    /// Position the room, lights and stage for the current fold posture.
    func apply(layout: HoloLayout) {
        if layout.room != appliedRoom {
            appliedRoom = layout.room
            buildRoom(layout.room, behind: layout.mode == .table ? -2 : -1)
        }

        let r = layout.stageRadius
        stageNode.simdPosition = layout.stageCenter
        stageNode.simdScale = SIMD3(repeating: r)
        // Content is centered at (0,1,0) with a radius of about 1: with a floor it stands on the floor, otherwise it is shifted down so its center sits at the floating point.
        pivotNode.simdPosition = layout.hasFloor ? .zero : SIMD3(0, -1, 0)

        let lightOffset: SIMD3<Float> = layout.hasFloor ? SIMD3(-2.2, 6.5, 3.0) : SIMD3(-2.5, 3.5, 7.0)
        let target = layout.stageCenter + (layout.hasFloor ? SIMD3(0, r, 0) : .zero)
        lightNode.simdPosition = layout.stageCenter + lightOffset * r
        lightNode.simdLook(at: target)
    }

    /// Update both cameras' poses and off-axis projections from the eye position.
    func updateCameras(layout: HoloLayout, eye: SIMD3<Float>) {
        for (index, panel) in layout.panels.enumerated() where index < cameraNodes.count {
            let node = cameraNodes[index]
            node.simdTransform = panel.cameraTransform(eye: eye)
            // Keep the near clipping plane close to the eye so that parts that "pop out of the screen" are not clipped.
            node.camera?.projectionTransform = SCNMatrix4(panel.projection(eye: eye, near: 0.5, far: 400))
        }
    }

    // MARK: Content

    func setContent(_ newContent: HoloContent?) {
        content?.node.removeFromParentNode()
        content?.worldNode?.removeFromParentNode()
        content = newContent
        if let newContent {
            pivotNode.addChildNode(newContent.node)
            if let worldNode = newContent.worldNode { scene.rootNode.addChildNode(worldNode) }
        }
        orbNodes.forEach { $0.isHidden = !(newContent?.showsOrbs ?? true) }
    }

    func update(time: TimeInterval, layout: HoloLayout) {
        content?.update(time)
        content?.updateWorld?(time, layout)
        let t = Float(time.truncatingRemainder(dividingBy: 3600))
        for (index, node) in orbNodes.enumerated() where index < orbAnchors.count {
            let phase = Float(index) * 1.7
            node.simdPosition = orbAnchors[index] + SIMD3(sin(t * 0.4 + phase) * 0.5, sin(t * 0.6 + phase * 1.3) * 0.4, 0)
        }
    }

    // MARK: Virtual room

    /// Lay out the five inward-facing faces of the box, and scatter the orbs deep in the room where z < behind.
    private func buildRoom(_ room: HoloRoom, behind: Float) {
        let size = room.size, c = room.center
        // (center, right, up, width, height); normal = right × up, all facing into the room.
        let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Float, Float)] = [
            (SIMD3(c.x, room.min.y, c.z), SIMD3(1, 0, 0), SIMD3(0, 0, -1), size.x, size.z),   // Floor
            (SIMD3(c.x, room.max.y, c.z), SIMD3(1, 0, 0), SIMD3(0, 0, 1), size.x, size.z),    // Ceiling
            (SIMD3(c.x, c.y, room.min.z), SIMD3(1, 0, 0), SIMD3(0, 1, 0), size.x, size.y),    // Back wall
            (SIMD3(room.min.x, c.y, c.z), SIMD3(0, 0, -1), SIMD3(0, 1, 0), size.z, size.y),   // Left wall
            (SIMD3(room.max.x, c.y, c.z), SIMD3(0, 0, 1), SIMD3(0, 1, 0), size.z, size.y),    // Right wall
        ]
        for (node, face) in zip(wallNodes, faces) {
            let (center, right, up, width, height) = face
            let plane = node.geometry as! SCNPlane
            plane.width = CGFloat(width)
            plane.height = CGFloat(height)
            node.simdTransform = simd_float4x4(columns: (
                SIMD4(right, 0), SIMD4(up, 0), SIMD4(simd_cross(right, up), 0), SIMD4(center, 1)
            ))
            // Each grid cell is 1 cm; room side lengths are whole centimeters, so the lines meet at the corners.
            let transform = SCNMatrix4MakeScale(width, height, 1)
            plane.firstMaterial?.diffuse.contentsTransform = transform
            plane.firstMaterial?.emission.contentsTransform = transform
        }

        // Scatter the orbs with fixed-seed pseudo-random numbers so every layout gives the same result.
        var seed: UInt32 = 20261209
        func random() -> Float {
            seed = seed &* 1664525 &+ 1013904223
            return Float(seed >> 8) / Float(1 << 24)
        }
        orbAnchors = orbNodes.map { node in
            let radius = 0.15 + random() * 0.3
            node.simdScale = SIMD3(repeating: radius)
            return SIMD3(
                room.min.x + 1.5 + random() * (size.x - 3),
                room.min.y + 1.5 + random() * (size.y - 3),
                room.min.z + 1.5 + random() * (behind - room.min.z - 1.5)
            )
        }
    }

    // MARK: Materials and textures

    private func applyWallMaterial(_ plane: SCNPlane) {
        let material = SCNMaterial()
        material.lightingModel = .lambert
        if showGrid {
            material.diffuse.contents = gridImage
            material.emission.contents = gridImage
            material.emission.intensity = 0.25
            for property in [material.diffuse, material.emission] {
                property.wrapS = .repeat
                property.wrapT = .repeat
                property.mipFilter = .linear
                property.maxAnisotropy = 8
            }
        } else {
            material.diffuse.contents = UIColor(white: 0.16, alpha: 1)
        }
        let previous = plane.firstMaterial?.diffuse.contentsTransform
        plane.firstMaterial = material
        if let previous {
            material.diffuse.contentsTransform = previous
            material.emission.contentsTransform = previous
        }
    }

    /// Tileable grid texture: one cell corresponds to 1 cm, with lines drawn on the texture edges.
    private static func makeGridImage() -> UIImage {
        let size = CGSize(width: 256, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.10, green: 0.11, blue: 0.15, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.30, green: 0.42, blue: 0.62, alpha: 1).setFill()
            let line: CGFloat = 5
            // Lines straddle the edges and join into a complete line when tiled.
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: line / 2))
            context.fill(CGRect(x: 0, y: size.height - line / 2, width: size.width, height: line / 2))
            context.fill(CGRect(x: 0, y: 0, width: line / 2, height: size.height))
            context.fill(CGRect(x: size.width - line / 2, y: 0, width: line / 2, height: size.height))
        }
    }

    /// Simple environment map (a gradient, bright on top and dark below) that gives metallic/glossy materials something to reflect.
    private static func makeEnvironmentImage() -> UIImage {
        let size = CGSize(width: 256, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [
                UIColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1).cgColor,
                UIColor(red: 0.45, green: 0.55, blue: 0.75, alpha: 1).cgColor,
                UIColor(red: 0.08, green: 0.08, blue: 0.12, alpha: 1).cgColor,
            ] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }
}

/// A scene that can be showcased.
struct HoloContent {
    /// The part placed on the stage: centered at (0,1,0) with a radius of about 1; it scales with the stage.
    let node: SCNNode
    /// The part that moves around the whole room: uses world coordinates (cm) directly, and can go behind the screen or reach out in front of it.
    var worldNode: SCNNode?
    /// Whether to keep the room's default floating orbs.
    var showsOrbs = true
    var update: (TimeInterval) -> Void = { _ in }
    /// Per-frame update for the world part; the room size changes with the stance, so the current layout is passed in every frame.
    var updateWorld: ((TimeInterval, HoloLayout) -> Void)?
}

/// Fixed-seed pseudo-random numbers: the same scene looks identical every time it is opened.
struct SeededRandom {
    private var state: UInt32

    init(seed: UInt32) { state = seed }

    /// 0..<1
    mutating func next() -> Float {
        state = state &* 1664525 &+ 1013904223
        return Float(state >> 8) / Float(1 << 24)
    }

    mutating func next(in range: ClosedRange<Float>) -> Float {
        range.lowerBound + next() * (range.upperBound - range.lowerBound)
    }
}

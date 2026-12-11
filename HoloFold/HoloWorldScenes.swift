import SceneKit
import UIKit
import simd

// Scenes that roam the whole room: content is placed in world coordinates (cm) and
// travels from "behind" the screen all the way out in front of it, giving far more depth than objects that just sit on the display stand.

private func lerp(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: SIMD3<Float>) -> SIMD3<Float> {
    a + (b - a) * t
}

private func fract(_ x: Float) -> Float { x - x.rounded(.down) }

private func wrappedTime(_ time: TimeInterval) -> Float {
    Float(time.truncatingRemainder(dividingBy: 3600))
}

extension HoloContent {

    // MARK: Aquarium

    /// Fish swim along elliptical paths that run front to back, bubbles rise, and seaweed sways in the depths.
    static func aquarium() -> HoloContent {
        let world = SCNNode()
        var rng = SeededRandom(seed: 7)

        struct Fish {
            let node: SCNNode
            let tail: SCNNode
            let center: SIMD3<Float>   // path center (fractional coordinates within the activity volume)
            let radius: SIMD3<Float>
            let speed: Float
            let phase: Float
        }
        let colors: [(UIColor, UIColor)] = [
            (UIColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1), .white),
            (UIColor(red: 1.0, green: 0.85, blue: 0.2, alpha: 1), UIColor(red: 0.2, green: 0.3, blue: 0.9, alpha: 1)),
            (UIColor(red: 0.25, green: 0.75, blue: 1.0, alpha: 1), UIColor(red: 1.0, green: 0.9, blue: 0.3, alpha: 1)),
            (UIColor(red: 1.0, green: 0.4, blue: 0.6, alpha: 1), .white),
            (UIColor(red: 0.5, green: 0.9, blue: 0.4, alpha: 1), UIColor(red: 1.0, green: 0.6, blue: 0.2, alpha: 1)),
        ]
        let fishes: [Fish] = (0..<9).map { index in
            let (bodyColor, finColor) = colors[index % colors.count]
            let node = makeFish(body: bodyColor, fin: finColor)
            node.root.simdScale = SIMD3(repeating: rng.next(in: 0.7...1.3))
            world.addChildNode(node.root)
            let radius = SIMD3(rng.next(in: 0.2...0.42), rng.next(in: 0.04...0.12), rng.next(in: 0.25...0.45))
            return Fish(node: node.root, tail: node.tail,
                        center: SIMD3(0.5, rng.next(in: 0.1...0.7), 0.5), radius: radius,
                        speed: rng.next(in: 0.35...0.7) * (index % 2 == 0 ? 1 : -1), phase: rng.next(in: 0...6.28))
        }

        // Bubbles
        let bubbleMaterial = SCNMaterial()
        bubbleMaterial.lightingModel = .constant
        bubbleMaterial.diffuse.contents = UIColor(red: 0.8, green: 0.95, blue: 1.0, alpha: 1)
        bubbleMaterial.transparency = 0.45
        let bubbles: [(node: SCNNode, x: Float, z: Float, speed: Float, phase: Float)] = (0..<26).map { _ in
            let sphere = SCNSphere(radius: CGFloat(rng.next(in: 0.08...0.2)))
            sphere.segmentCount = 12
            sphere.firstMaterial = bubbleMaterial
            let node = SCNNode(geometry: sphere)
            node.castsShadow = false
            world.addChildNode(node)
            return (node, rng.next(), rng.next(), rng.next(in: 0.12...0.3), rng.next())
        }

        // Seaweed: chained segment by segment, each swaying a bit more than the one before.
        let weedMaterial = pbr(UIColor(red: 0.15, green: 0.7, blue: 0.4, alpha: 1), metalness: 0, roughness: 0.6)
        let weeds: [(root: SCNNode, segments: [SCNNode], x: Float, z: Float, phase: Float)] = (0..<13).map { _ in
            let root = SCNNode()
            world.addChildNode(root)
            var segments: [SCNNode] = []
            var parent = root
            for _ in 0..<Int(rng.next(in: 4...7)) {
                let joint = SCNNode()
                let capsule = SCNCapsule(capRadius: 0.15, height: 1.2)
                capsule.firstMaterial = weedMaterial
                let leaf = SCNNode(geometry: capsule)
                leaf.position = SCNVector3(0, 0.5, 0)
                leaf.scale = SCNVector3(1, 1, 0.4)
                joint.addChildNode(leaf)
                joint.position = SCNVector3(0, segments.isEmpty ? 0 : 0.95, 0)
                parent.addChildNode(joint)
                segments.append(joint)
                parent = joint
            }
            return (root, segments, rng.next(), rng.next(), rng.next(in: 0...6.28))
        }

        // Seabed decorations: pebbles and starfish, covering the entire floor (including the half that is the physical floor screen).
        let pebbleMaterials = [UIColor(white: 0.55, alpha: 1), UIColor(red: 0.62, green: 0.52, blue: 0.42, alpha: 1),
                               UIColor(red: 0.4, green: 0.45, blue: 0.55, alpha: 1)].map { pbr($0, metalness: 0, roughness: 0.8) }
        let starMaterial = pbr(UIColor(red: 1.0, green: 0.45, blue: 0.35, alpha: 1), metalness: 0, roughness: 0.6)
        let floorItems: [(node: SCNNode, x: Float, z: Float)] = (0..<26).map { index in
            let node = SCNNode()
            if index % 5 == 0 {
                // Starfish: five flattened cones arranged in a ring
                for arm in 0..<5 {
                    let cone = SCNCone(topRadius: 0, bottomRadius: 0.22, height: 0.75)
                    cone.firstMaterial = starMaterial
                    let armNode = SCNNode(geometry: cone)
                    let angle = Float(arm) * 2 * .pi / 5
                    armNode.position = SCNVector3(sin(angle) * 0.36, 0.06, cos(angle) * 0.36)
                    armNode.eulerAngles = SCNVector3(Float.pi / 2, angle, 0)
                    armNode.scale = SCNVector3(1, 1, 0.35)
                    node.addChildNode(armNode)
                }
            } else {
                let sphere = SCNSphere(radius: CGFloat(rng.next(in: 0.2...0.5)))
                sphere.firstMaterial = pebbleMaterials[index % pebbleMaterials.count]
                let pebble = SCNNode(geometry: sphere)
                pebble.scale = SCNVector3(1, 0.45, rng.next(in: 0.7...1.1))
                node.addChildNode(pebble)
            }
            node.eulerAngles.y = rng.next(in: 0...6.28)
            world.addChildNode(node)
            return (node, rng.next(), rng.next())
        }

        var content = HoloContent(node: SCNNode(), worldNode: world, showsOrbs: false)
        content.updateWorld = { time, layout in
            let t = wrappedTime(time)
            let volume = layout.playVolume
            for item in floorItems {
                item.node.simdPosition = SIMD3(
                    volume.min.x + item.x * volume.size.x,
                    volume.min.y,
                    layout.room.min.z + 1.5 + item.z * (volume.max.z - layout.room.min.z - 2)
                )
            }
            // Keep the fish a little away from both the floor and the water surface.
            let low = volume.min + SIMD3(1, 1.5, 0), high = volume.max - SIMD3(1, 1, 0.5)

            func position(_ fish: Fish, at time: Float) -> SIMD3<Float> {
                let a = time * fish.speed + fish.phase
                let f = fish.center + fish.radius * SIMD3(sin(a), sin(a * 1.7 + fish.phase), cos(a))
                return lerp(low, high, f)
            }
            for fish in fishes {
                let here = position(fish, at: t)
                fish.node.simdPosition = here
                // The fish's head faces -Z, and look(at:) conveniently points -Z along the direction of travel.
                fish.node.simdLook(at: position(fish, at: t + 0.1))
                fish.tail.eulerAngles.y = sin(t * 9 + fish.phase) * 0.55
            }

            for bubble in bubbles {
                let rise = fract(t * bubble.speed + bubble.phase)
                bubble.node.simdPosition = SIMD3(
                    volume.min.x + bubble.x * volume.size.x + sin(t * 2 + bubble.phase * 20) * 0.25,
                    volume.min.y + rise * (layout.room.max.y - volume.min.y),
                    volume.min.z + bubble.z * volume.size.z
                )
            }

            // Seaweed grows from the back of the room all the way to in front of the screen.
            for weed in weeds {
                weed.root.simdPosition = SIMD3(
                    layout.room.min.x + 1 + weed.x * (layout.room.size.x - 2),
                    layout.room.min.y,
                    layout.room.min.z + 2 + weed.z * (volume.max.z - 1 - layout.room.min.z - 2)
                )
                for (index, segment) in weed.segments.enumerated() {
                    segment.eulerAngles.z = sin(t * 1.3 + weed.phase + Float(index) * 0.6) * 0.16
                }
            }
        }
        return content
    }

    /// A cartoon fish: head toward -Z, tail swinging around the Y axis.
    private static func makeFish(body: UIColor, fin: UIColor) -> (root: SCNNode, tail: SCNNode) {
        let root = SCNNode()
        let bodyMaterial = pbr(body, metalness: 0.1, roughness: 0.35)
        let finMaterial = pbr(fin, metalness: 0.1, roughness: 0.4)

        let bodySphere = SCNSphere(radius: 1)
        bodySphere.segmentCount = 32
        bodySphere.firstMaterial = bodyMaterial
        let bodyNode = SCNNode(geometry: bodySphere)
        bodyNode.scale = SCNVector3(0.38, 0.55, 1.0)
        root.addChildNode(bodyNode)

        func makeFin(_ height: CGFloat, _ radius: CGFloat) -> SCNNode {
            let cone = SCNCone(topRadius: 0, bottomRadius: radius, height: height)
            cone.firstMaterial = finMaterial
            return SCNNode(geometry: cone)
        }

        // Tail fin: a cone with its tip toward the body, flattened into a blade.
        let tail = SCNNode()
        tail.position = SCNVector3(0, 0, 0.85)
        let tailFin = makeFin(0.8, 0.6)
        tailFin.eulerAngles.x = -.pi / 2
        tailFin.position = SCNVector3(0, 0, 0.35)
        tailFin.scale = SCNVector3(0.12, 1, 1)
        tail.addChildNode(tailFin)
        root.addChildNode(tail)

        // Dorsal fin
        let dorsal = makeFin(0.5, 0.35)
        dorsal.position = SCNVector3(0, 0.65, 0.1)
        dorsal.scale = SCNVector3(0.12, 1, 1.2)
        root.addChildNode(dorsal)

        for side in [-1, 1] as [Float] {
            let white = SCNSphere(radius: 0.13)
            white.firstMaterial = glow(.white)
            let eye = SCNNode(geometry: white)
            eye.position = SCNVector3(side * 0.3, 0.14, -0.6)
            let pupil = SCNSphere(radius: 0.07)
            pupil.firstMaterial = glow(.black)
            let pupilNode = SCNNode(geometry: pupil)
            pupilNode.position = SCNVector3(side * 0.08, 0, -0.06)
            eye.addChildNode(pupilNode)
            root.addChildNode(eye)

            // Pectoral fins
            let pectoral = makeFin(0.4, 0.2)
            pectoral.position = SCNVector3(side * 0.4, -0.2, -0.1)
            pectoral.eulerAngles = SCNVector3(0, 0, side * 1.9)
            pectoral.scale = SCNVector3(1, 1, 0.2)
            root.addChildNode(pectoral)
        }
        return (root, tail)
    }

    // MARK: Snow scene

    /// A snowman and pine trees sit on the display stand while snowflakes drift down throughout the room.
    static func snow() -> HoloContent {
        let stage = SCNNode()
        let snowWhite = pbr(UIColor(white: 0.97, alpha: 1), metalness: 0, roughness: 0.8)
        let coal = pbr(UIColor(white: 0.08, alpha: 1), metalness: 0, roughness: 0.6)
        let carrot = pbr(UIColor(red: 1.0, green: 0.5, blue: 0.1, alpha: 1), metalness: 0, roughness: 0.6)
        let scarfRed = pbr(UIColor(red: 0.85, green: 0.15, blue: 0.2, alpha: 1), metalness: 0, roughness: 0.7)
        let wood = pbr(UIColor(red: 0.4, green: 0.26, blue: 0.15, alpha: 1), metalness: 0, roughness: 0.8)
        let pine = pbr(UIColor(red: 0.1, green: 0.45, blue: 0.25, alpha: 1), metalness: 0, roughness: 0.7)

        @discardableResult
        func add(_ geometry: SCNGeometry, _ material: SCNMaterial, to parent: SCNNode, at position: SCNVector3,
                 scale: SCNVector3 = SCNVector3(1, 1, 1), euler: SCNVector3 = SCNVector3Zero) -> SCNNode {
            geometry.firstMaterial = material
            let node = SCNNode(geometry: geometry)
            node.position = position
            node.scale = scale
            node.eulerAngles = euler
            parent.addChildNode(node)
            return node
        }

        // Snowy ground
        add(SCNSphere(radius: 1.25), snowWhite, to: stage, at: SCNVector3(0, 0, 0), scale: SCNVector3(1, 0.08, 1))

        // Snowman
        let snowman = SCNNode()
        snowman.position = SCNVector3(0.1, 0, 0.25)
        stage.addChildNode(snowman)
        add(SCNSphere(radius: 0.42), snowWhite, to: snowman, at: SCNVector3(0, 0.4, 0))
        add(SCNSphere(radius: 0.3), snowWhite, to: snowman, at: SCNVector3(0, 0.98, 0))
        let head = SCNNode()
        head.position = SCNVector3(0, 1.42, 0)
        snowman.addChildNode(head)
        add(SCNSphere(radius: 0.22), snowWhite, to: head, at: SCNVector3Zero)
        add(SCNCone(topRadius: 0, bottomRadius: 0.045, height: 0.24), carrot, to: head,
            at: SCNVector3(0, 0, 0.3), euler: SCNVector3(Float.pi / 2, 0, 0))
        for x in [-0.08, 0.08] as [Float] {
            add(SCNSphere(radius: 0.028), coal, to: head, at: SCNVector3(x, 0.07, 0.2))
        }
        add(SCNCylinder(radius: 0.26, height: 0.03), coal, to: head, at: SCNVector3(0, 0.18, 0))
        add(SCNCylinder(radius: 0.16, height: 0.26), coal, to: head, at: SCNVector3(0, 0.32, 0))
        add(SCNTorus(ringRadius: 0.21, pipeRadius: 0.055), scarfRed, to: snowman, at: SCNVector3(0, 1.24, 0))
        for y in [0.82, 0.98, 1.12] as [Float] {
            add(SCNSphere(radius: 0.03), coal, to: snowman, at: SCNVector3(0, y, 0.29))
        }
        var arms: [SCNNode] = []
        for side in [-1, 1] as [Float] {
            let shoulder = SCNNode()
            shoulder.position = SCNVector3(side * 0.26, 1.02, 0)
            snowman.addChildNode(shoulder)
            add(SCNCylinder(radius: 0.018, height: 0.5), wood, to: shoulder, at: SCNVector3(side * 0.22, 0.1, 0),
                euler: SCNVector3(0, 0, -side * 1.15))
            arms.append(shoulder)
        }

        // Pine trees
        for (x, z, size) in [(-0.85, -0.45, 1.0), (0.92, -0.3, 0.8), (-0.55, 0.75, 0.55)] as [(Float, Float, Float)] {
            let tree = SCNNode()
            tree.position = SCNVector3(x, 0, z)
            tree.scale = SCNVector3(size, size, size)
            stage.addChildNode(tree)
            add(SCNCylinder(radius: 0.06, height: 0.3), wood, to: tree, at: SCNVector3(0, 0.15, 0))
            for (level, radius) in [(0.45, 0.38), (0.75, 0.3), (1.02, 0.21)] as [(Float, CGFloat)] {
                add(SCNCone(topRadius: 0, bottomRadius: radius, height: 0.5), pine, to: tree, at: SCNVector3(0, level, 0))
            }
            add(SCNCone(topRadius: 0, bottomRadius: 0.1, height: 0.18), snowWhite, to: tree, at: SCNVector3(0, 1.2, 0))
        }

        // Snowflakes
        let world = SCNNode()
        var rng = SeededRandom(seed: 1225)
        let flakeMaterial = glow(.white)
        let flakes: [(node: SCNNode, x: Float, z: Float, speed: Float, phase: Float)] = (0..<150).map { _ in
            let sphere = SCNSphere(radius: CGFloat(rng.next(in: 0.05...0.12)))
            sphere.segmentCount = 8
            sphere.firstMaterial = flakeMaterial
            let node = SCNNode(geometry: sphere)
            node.castsShadow = false
            world.addChildNode(node)
            return (node, rng.next(), rng.next(), rng.next(in: 0.1...0.22), rng.next())
        }

        var content = HoloContent(node: stage, worldNode: world, showsOrbs: false)
        content.update = { time in
            let t = wrappedTime(time)
            head.eulerAngles = SCNVector3(0, sin(t * 0.8) * 0.4, sin(t * 1.1) * 0.06)
            arms[1].eulerAngles.z = 0.5 + sin(t * 4) * 0.25
        }
        content.updateWorld = { time, layout in
            let t = wrappedTime(time)
            let volume = layout.playVolume
            let top = layout.room.max.y, height = top - layout.room.min.y
            for flake in flakes {
                let fall = fract(t * flake.speed + flake.phase)
                flake.node.simdPosition = SIMD3(
                    layout.room.min.x + flake.x * layout.room.size.x + sin(t * 0.9 + flake.phase * 30) * 0.5,
                    top - fall * height,
                    layout.room.min.z + 1 + flake.z * (volume.max.z - layout.room.min.z - 1)
                )
            }
        }
        return content
    }

    // MARK: Fireworks

    /// Fireworks rise from the floor and burst at different depths in the room.
    static func fireworks() -> HoloContent {
        let world = SCNNode()
        let sparkCount = 44
        // Directions evenly distributed over a sphere (Fibonacci sphere).
        let directions: [SIMD3<Float>] = (0..<sparkCount).map { index in
            let y = 1 - 2 * (Float(index) + 0.5) / Float(sparkCount)
            let radius = sqrt(1 - y * y)
            let angle = Float(index) * 2.39996
            return SIMD3(cos(angle) * radius, y, sin(angle) * radius)
        }
        let palette: [UIColor] = [
            UIColor(red: 1.0, green: 0.3, blue: 0.4, alpha: 1), UIColor(red: 1.0, green: 0.8, blue: 0.3, alpha: 1),
            UIColor(red: 0.4, green: 0.9, blue: 1.0, alpha: 1), UIColor(red: 0.7, green: 0.5, blue: 1.0, alpha: 1),
            UIColor(red: 0.5, green: 1.0, blue: 0.5, alpha: 1), UIColor(red: 1.0, green: 0.5, blue: 0.9, alpha: 1),
        ]

        final class Shell {
            let rocket: SCNNode
            let sparks: [SCNNode]
            let material = SCNMaterial()
            let period: Float
            let offset: Float
            var cycle = -1
            var burst = SIMD3<Float>(0.5, 0.7, 0.5)
            var radius: Float = 2.5

            init(index: Int, sparkCount: Int, parent: SCNNode) {
                period = 2.6 + Float(index) * 0.23
                offset = Float(index) * 0.61
                material.lightingModel = .constant
                let sphere = SCNSphere(radius: 0.13)
                sphere.segmentCount = 8
                sphere.firstMaterial = material
                func spark() -> SCNNode {
                    let node = SCNNode(geometry: sphere)
                    node.castsShadow = false
                    parent.addChildNode(node)
                    return node
                }
                rocket = spark()
                sparks = (0..<sparkCount).map { _ in spark() }
            }
        }
        let shells = (0..<6).map { Shell(index: $0, sparkCount: sparkCount, parent: world) }
        let riseTime: Float = 0.7

        var content = HoloContent(node: SCNNode(), worldNode: world, showsOrbs: false)
        content.updateWorld = { time, layout in
            let t = wrappedTime(time)
            let volume = layout.playVolume
            for (index, shell) in shells.enumerated() {
                let progress = t / shell.period + shell.offset
                let cycle = Int(progress)
                let local = fract(progress) * shell.period

                // Each shot gets a new position and color.
                if cycle != shell.cycle {
                    shell.cycle = cycle
                    var rng = SeededRandom(seed: UInt32(truncatingIfNeeded: index &* 7919 &+ cycle &* 104_729))
                    // Keep the burst point lower: too high and it flies off the top edge of the screen as seen from the viewing position.
                    shell.burst = SIMD3(rng.next(in: 0.12...0.88), rng.next(in: 0.18...0.6), rng.next(in: 0.05...0.95))
                    shell.radius = rng.next(in: 2.0...3.4)
                    shell.material.diffuse.contents = palette[Int(rng.next() * Float(palette.count)) % palette.count]
                }
                let center = lerp(volume.min, volume.max, shell.burst)

                if local < riseTime {
                    // Launch: fly from the floor directly below up to the burst point.
                    let rise = local / riseTime
                    shell.rocket.isHidden = false
                    shell.rocket.simdPosition = SIMD3(center.x, volume.min.y + (center.y - volume.min.y) * (1 - (1 - rise) * (1 - rise)), center.z)
                    shell.sparks.forEach { $0.isHidden = true }
                } else {
                    // Burst: spread out fast then slow, while falling, shrinking, and dimming.
                    shell.rocket.isHidden = true
                    let age = local - riseTime
                    let life = shell.period - riseTime
                    let spread = shell.radius * (1 - exp(-3.5 * age))
                    let fade = max(1 - age / (life * 0.92), 0)
                    let drop = SIMD3<Float>(0, -1.6 * age * age, 0)
                    for (spark, direction) in zip(shell.sparks, directions) {
                        spark.isHidden = fade <= 0
                        spark.simdPosition = center + direction * spread + drop
                        spark.simdScale = SIMD3(repeating: 0.4 + 0.8 * fade)
                        spark.opacity = CGFloat(fade)
                    }
                }
            }
        }
        return content
    }

    // MARK: Bouncing balls

    /// A bunch of bouncy balls bounce around the room and come out in front of the screen.
    static func bouncingBalls() -> HoloContent {
        let world = SCNNode()
        var rng = SeededRandom(seed: 42)
        let colors: [UIColor] = [
            UIColor(red: 1.0, green: 0.3, blue: 0.35, alpha: 1), UIColor(red: 1.0, green: 0.75, blue: 0.2, alpha: 1),
            UIColor(red: 0.3, green: 0.8, blue: 1.0, alpha: 1), UIColor(red: 0.55, green: 0.9, blue: 0.4, alpha: 1),
            UIColor(red: 0.75, green: 0.5, blue: 1.0, alpha: 1), UIColor(red: 1.0, green: 0.5, blue: 0.8, alpha: 1),
        ]

        final class Ball {
            let node: SCNNode
            let radius: Float
            var position: SIMD3<Float>   // before the first frame: fractional coordinates within the activity volume
            var velocity: SIMD3<Float>

            init(node: SCNNode, radius: Float, position: SIMD3<Float>, velocity: SIMD3<Float>) {
                self.node = node
                self.radius = radius
                self.position = position
                self.velocity = velocity
            }
        }
        let balls: [Ball] = (0..<9).map { index in
            let radius = rng.next(in: 0.55...1.05)
            let sphere = SCNSphere(radius: CGFloat(radius))
            sphere.segmentCount = 36
            sphere.firstMaterial = pbr(colors[index % colors.count], metalness: 0.15, roughness: 0.22)
            let node = SCNNode(geometry: sphere)
            world.addChildNode(node)
            return Ball(node: node, radius: radius,
                        position: SIMD3(rng.next(), rng.next(in: 0.3...0.9), rng.next()),
                        velocity: SIMD3(rng.next(in: -9...9), 0, rng.next(in: -9...9)))
        }
        var lastTime: TimeInterval?
        var placed = false
        let gravity: Float = -55   // much weaker than real gravity: at a scale this small, slower is easier to follow

        var content = HoloContent(node: SCNNode(), worldNode: world)
        content.updateWorld = { time, layout in
            let volume = layout.playVolume
            if !placed {
                placed = true
                balls.forEach { $0.position = lerp(volume.min, volume.max, $0.position) }
            }
            let elapsed = Float(min(max(time - (lastTime ?? time), 0), 1.0 / 20))
            lastTime = time

            let steps = 3
            let dt = elapsed / Float(steps)
            for _ in 0..<steps where dt > 0 {
                for ball in balls {
                    ball.velocity.y += gravity * dt
                    ball.position += ball.velocity * dt

                    // Floor: lose a little energy, and add a kick when the bounce gets too low so they never stop bouncing.
                    let floor = volume.min.y + ball.radius
                    if ball.position.y < floor {
                        ball.position.y = floor
                        ball.velocity.y = max(abs(ball.velocity.y) * 0.92, 26)
                    }
                    // The surrounding "walls": left/right are the room's walls, front/back are the bounds of the activity volume.
                    for axis in [0, 2] {
                        let low = volume.min[axis] + ball.radius, high = volume.max[axis] - ball.radius
                        if ball.position[axis] < low {
                            ball.position[axis] = low
                            ball.velocity[axis] = abs(ball.velocity[axis])
                        } else if ball.position[axis] > high {
                            ball.position[axis] = high
                            ball.velocity[axis] = -abs(ball.velocity[axis])
                        }
                    }
                }
                // Ball-to-ball collision: swap the velocity components along the line between centers (treated as equal masses).
                for i in 0..<balls.count {
                    for j in (i + 1)..<balls.count {
                        let a = balls[i], b = balls[j]
                        let delta = b.position - a.position
                        let distance = simd_length(delta), minimum = a.radius + b.radius
                        guard distance < minimum, distance > 0.0001 else { continue }
                        let normal = delta / distance
                        let push = (minimum - distance) / 2
                        a.position -= normal * push
                        b.position += normal * push
                        let closing = simd_dot(b.velocity - a.velocity, normal)
                        if closing < 0 {
                            a.velocity += normal * closing
                            b.velocity -= normal * closing
                        }
                    }
                }
            }
            balls.forEach { $0.node.simdPosition = $0.position }
        }
        return content
    }
}

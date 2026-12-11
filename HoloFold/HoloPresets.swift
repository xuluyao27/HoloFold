import SceneKit
import UIKit

// Built-in showcase objects. Convention: each is centered at (0,1,0) with radius about 1; grounded objects stand on y = 0.

extension HoloContent {
    static func make(_ preset: HoloPreset, importedURL: URL?) throws -> HoloContent? {
        switch preset {
        case .dancer: return dancer()
        case .aquarium: return aquarium()
        case .snow: return snow()
        case .fireworks: return fireworks()
        case .balls: return bouncingBalls()
        case .solar: return solarSystem()
        case .dna: return dna()
        case .planet: return planet()
        case .gyro: return gyro()
        case .robot: return robot()
        case .imported:
            guard let importedURL else { return nil }
            return try imported(from: importedURL)
        }
    }

    static func pbr(_ color: UIColor, metalness: CGFloat, roughness: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.metalness.contents = metalness
        material.roughness.contents = roughness
        return material
    }

    static func glow(_ color: UIColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = color
        material.emission.contents = color
        return material
    }

    // MARK: Planet

    static func planet() -> HoloContent {
        let root = SCNNode()
        let tilt = SCNNode()
        tilt.position = SCNVector3(0, 1.1, 0)
        tilt.eulerAngles = SCNVector3(0.42, 0, 0.3)
        root.addChildNode(tilt)

        let sphere = SCNSphere(radius: 0.6)
        sphere.segmentCount = 72
        let surface = pbr(.white, metalness: 0, roughness: 0.65)
        surface.diffuse.contents = planetBands()
        sphere.firstMaterial = surface
        let globe = SCNNode(geometry: sphere)
        tilt.addChildNode(globe)

        // Ring: a flattened torus.
        let ring = SCNTube(innerRadius: 0.78, outerRadius: 1.0, height: 0.012)
        ring.radialSegmentCount = 96
        ring.firstMaterial = pbr(UIColor(red: 0.85, green: 0.76, blue: 0.6, alpha: 1), metalness: 0.2, roughness: 0.5)
        tilt.addChildNode(SCNNode(geometry: ring))

        let moonOrbit = SCNNode()
        tilt.addChildNode(moonOrbit)
        let moonSphere = SCNSphere(radius: 0.09)
        moonSphere.firstMaterial = pbr(UIColor(white: 0.8, alpha: 1), metalness: 0, roughness: 0.9)
        let moon = SCNNode(geometry: moonSphere)
        moon.position = SCNVector3(1.18, 0, 0)
        moonOrbit.addChildNode(moon)

        return HoloContent(node: root) { time in
            globe.eulerAngles.y = Float(time * 0.5)
            moonOrbit.eulerAngles.y = Float(time * 1.1)
            tilt.position.y = 1.1 + Float(sin(time * 1.3)) * 0.04
        }
    }

    /// Banded texture for the gas giant.
    private static func planetBands() -> UIImage {
        let size = CGSize(width: 16, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let stops: [(CGFloat, UIColor)] = [
                (0.00, UIColor(red: 0.55, green: 0.38, blue: 0.26, alpha: 1)),
                (0.14, UIColor(red: 0.86, green: 0.68, blue: 0.47, alpha: 1)),
                (0.27, UIColor(red: 0.95, green: 0.84, blue: 0.66, alpha: 1)),
                (0.38, UIColor(red: 0.74, green: 0.50, blue: 0.33, alpha: 1)),
                (0.50, UIColor(red: 0.96, green: 0.87, blue: 0.72, alpha: 1)),
                (0.61, UIColor(red: 0.82, green: 0.58, blue: 0.38, alpha: 1)),
                (0.74, UIColor(red: 0.93, green: 0.80, blue: 0.62, alpha: 1)),
                (0.88, UIColor(red: 0.70, green: 0.48, blue: 0.33, alpha: 1)),
                (1.00, UIColor(red: 0.50, green: 0.35, blue: 0.25, alpha: 1)),
            ]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: stops.map { $0.1.cgColor } as CFArray,
                                      locations: stops.map { $0.0 })!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    // MARK: Solar system

    /// The sun glows in the middle while planets orbit in a tilted plane, swinging in front of the viewer and then around behind.
    static func solarSystem() -> HoloContent {
        let root = SCNNode()
        let system = SCNNode()
        system.position = SCNVector3(0, 1.05, 0)
        system.eulerAngles = SCNVector3(0.38, 0, 0.12)
        root.addChildNode(system)

        let sunSphere = SCNSphere(radius: 0.26)
        sunSphere.segmentCount = 48
        // Mostly emissive, plus a little lit shading, so it reads as a sphere rather than a flat-painted disc.
        let sunMaterial = pbr(UIColor(red: 1.0, green: 0.6, blue: 0.15, alpha: 1), metalness: 0, roughness: 0.9)
        sunMaterial.emission.contents = UIColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 1)
        sunMaterial.emission.intensity = 0.75
        sunSphere.firstMaterial = sunMaterial
        let sun = SCNNode(geometry: sunSphere)
        sun.castsShadow = false
        let sunLight = SCNLight()
        sunLight.type = .omni
        sunLight.color = UIColor(red: 1.0, green: 0.85, blue: 0.6, alpha: 1)
        sunLight.intensity = 500
        sun.light = sunLight
        system.addChildNode(sun)

        let specs: [(orbit: CGFloat, radius: CGFloat, color: UIColor, speed: Float, ring: Bool)] = [
            (0.42, 0.065, UIColor(white: 0.65, alpha: 1), 2.6, false),
            (0.60, 0.1, UIColor(red: 0.93, green: 0.72, blue: 0.42, alpha: 1), 1.8, false),
            (0.82, 0.11, UIColor(red: 0.25, green: 0.55, blue: 1.0, alpha: 1), 1.35, false),
            (1.04, 0.09, UIColor(red: 0.9, green: 0.4, blue: 0.28, alpha: 1), 1.0, false),
            (1.32, 0.17, UIColor(red: 0.86, green: 0.72, blue: 0.5, alpha: 1), 0.6, true),
        ]
        let trackMaterial = glow(UIColor(white: 0.35, alpha: 1))
        var orbits: [(pivot: SCNNode, planet: SCNNode, speed: Float, phase: Float)] = []
        for (index, spec) in specs.enumerated() {
            let track = SCNTube(innerRadius: spec.orbit - 0.004, outerRadius: spec.orbit + 0.004, height: 0.003)
            track.radialSegmentCount = 96
            track.firstMaterial = trackMaterial
            let trackNode = SCNNode(geometry: track)
            trackNode.castsShadow = false
            system.addChildNode(trackNode)

            let pivot = SCNNode()
            system.addChildNode(pivot)
            let sphere = SCNSphere(radius: spec.radius)
            sphere.firstMaterial = pbr(spec.color, metalness: 0, roughness: 0.6)
            let planet = SCNNode(geometry: sphere)
            planet.position = SCNVector3(Float(spec.orbit), 0, 0)
            pivot.addChildNode(planet)
            if spec.ring {
                let ring = SCNTube(innerRadius: spec.radius * 1.35, outerRadius: spec.radius * 1.9, height: 0.004)
                ring.radialSegmentCount = 64
                ring.firstMaterial = pbr(UIColor(red: 0.8, green: 0.72, blue: 0.6, alpha: 1), metalness: 0.1, roughness: 0.5)
                let ringNode = SCNNode(geometry: ring)
                ringNode.eulerAngles = SCNVector3(0.4, 0, 0.2)
                planet.addChildNode(ringNode)
            }
            if index == 2 {
                // The blue planet has a moon
                let moonSphere = SCNSphere(radius: 0.032)
                moonSphere.firstMaterial = pbr(UIColor(white: 0.85, alpha: 1), metalness: 0, roughness: 0.8)
                let moon = SCNNode(geometry: moonSphere)
                moon.position = SCNVector3(0.19, 0, 0)
                let moonPivot = SCNNode()
                moonPivot.addChildNode(moon)
                planet.addChildNode(moonPivot)
                orbits.append((moonPivot, moon, 5.0, 0))
            }
            orbits.append((pivot, planet, spec.speed, Float(index) * 1.9))
        }

        return HoloContent(node: root, update: { time in
            let t = Float(time.truncatingRemainder(dividingBy: 3600))
            for orbit in orbits {
                orbit.pivot.eulerAngles.y = t * orbit.speed * 0.6 + orbit.phase
                orbit.planet.eulerAngles.y = t * 1.5
            }
            let pulse = 1 + 0.04 * sin(t * 2.5)
            sun.scale = SCNVector3(pulse, pulse, pulse)
        })
    }

    // MARK: DNA

    /// A slowly rotating double helix.
    static func dna() -> HoloContent {
        let root = SCNNode()
        let helix = SCNNode()
        root.addChildNode(helix)

        let strandA = pbr(UIColor(red: 0.25, green: 0.85, blue: 1.0, alpha: 1), metalness: 0.3, roughness: 0.3)
        let strandB = pbr(UIColor(red: 1.0, green: 0.4, blue: 0.7, alpha: 1), metalness: 0.3, roughness: 0.3)
        let rungColors = [
            UIColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 1), UIColor(red: 0.55, green: 0.95, blue: 0.5, alpha: 1),
            UIColor(red: 0.75, green: 0.6, blue: 1.0, alpha: 1), UIColor(white: 0.92, alpha: 1),
        ].map { pbr($0, metalness: 0.1, roughness: 0.4) }

        let pairs = 22
        let radius: Float = 0.42
        for index in 0..<pairs {
            let level = SCNNode()
            level.position = SCNVector3(0, 0.12 + Float(index) * 0.085, 0)
            level.eulerAngles.y = Float(index) * 0.42
            helix.addChildNode(level)

            for (side, material) in [(-1, strandA), (1, strandB)] as [(Float, SCNMaterial)] {
                let bead = SCNSphere(radius: 0.075)
                bead.firstMaterial = material
                let beadNode = SCNNode(geometry: bead)
                beadNode.position = SCNVector3(side * radius, 0, 0)
                level.addChildNode(beadNode)

                // Each rung is split into two halves of different colors, like a base pair.
                let half = SCNCylinder(radius: 0.024, height: CGFloat(radius))
                half.firstMaterial = rungColors[(index + (side > 0 ? 2 : 0)) % rungColors.count]
                let halfNode = SCNNode(geometry: half)
                halfNode.position = SCNVector3(side * radius / 2, 0, 0)
                halfNode.eulerAngles.z = .pi / 2
                level.addChildNode(halfNode)
            }
        }

        return HoloContent(node: root, update: { time in
            let t = Float(time.truncatingRemainder(dividingBy: 3600))
            helix.eulerAngles.y = t * 0.7
            helix.position.y = 0.04 * sin(t * 1.2)
        })
    }

    // MARK: Gyroscope

    static func gyro() -> HoloContent {
        let root = SCNNode()
        let center = SCNNode()
        center.position = SCNVector3(0, 1.1, 0)
        root.addChildNode(center)

        let specs: [(radius: CGFloat, color: UIColor)] = [
            (0.95, UIColor(red: 1.0, green: 0.78, blue: 0.34, alpha: 1)),
            (0.74, UIColor(red: 0.90, green: 0.92, blue: 0.96, alpha: 1)),
            (0.53, UIColor(red: 0.95, green: 0.55, blue: 0.38, alpha: 1)),
        ]
        // Three nested rings, each spinning around a different axis.
        var rings: [SCNNode] = []
        var parent = center
        for spec in specs {
            let torus = SCNTorus(ringRadius: spec.radius, pipeRadius: 0.05)
            torus.ringSegmentCount = 96
            torus.pipeSegmentCount = 24
            torus.firstMaterial = pbr(spec.color, metalness: 1, roughness: 0.22)
            let node = SCNNode(geometry: torus)
            parent.addChildNode(node)
            rings.append(node)
            parent = node
        }

        let coreSphere = SCNSphere(radius: 0.2)
        coreSphere.firstMaterial = glow(UIColor(red: 0.45, green: 0.85, blue: 1.0, alpha: 1))
        let core = SCNNode(geometry: coreSphere)
        center.addChildNode(core)

        return HoloContent(node: root) { time in
            let t = Float(time)
            rings[0].eulerAngles = SCNVector3(t * 0.7, 0, 0.3)
            rings[1].eulerAngles = SCNVector3(0, 0, t * 1.1)
            rings[2].eulerAngles = SCNVector3(t * 1.6, 0, 0)
            let pulse = 1 + 0.12 * sin(t * 3)
            core.scale = SCNVector3(pulse, pulse, pulse)
        }
    }

    // MARK: Robot

    static func robot() -> HoloContent {
        let root = SCNNode()
        let body = SCNNode()
        root.addChildNode(body)

        let shell = pbr(UIColor(red: 0.93, green: 0.94, blue: 0.96, alpha: 1), metalness: 0.1, roughness: 0.35)
        let accent = pbr(UIColor(red: 0.20, green: 0.55, blue: 1.0, alpha: 1), metalness: 0.3, roughness: 0.4)
        let dark = pbr(UIColor(white: 0.12, alpha: 1), metalness: 0.5, roughness: 0.4)
        let eyeGlow = glow(UIColor(red: 0.4, green: 0.95, blue: 1.0, alpha: 1))

        func add(_ geometry: SCNGeometry, _ material: SCNMaterial, at position: SCNVector3, to parent: SCNNode) -> SCNNode {
            geometry.firstMaterial = material
            let node = SCNNode(geometry: geometry)
            node.position = position
            parent.addChildNode(node)
            return node
        }

        // Torso, belt, feet
        _ = add(SCNCapsule(capRadius: 0.4, height: 1.0), shell, at: SCNVector3(0, 0.72, 0), to: body)
        _ = add(SCNTube(innerRadius: 0.39, outerRadius: 0.415, height: 0.12), accent, at: SCNVector3(0, 0.62, 0), to: body)
        for x in [-0.22, 0.22] as [Float] {
            _ = add(SCNBox(width: 0.3, height: 0.16, length: 0.46, chamferRadius: 0.07), dark, at: SCNVector3(x, 0.08, 0.05), to: body)
        }

        // Head
        let head = SCNNode()
        head.position = SCNVector3(0, 1.5, 0)
        body.addChildNode(head)
        _ = add(SCNBox(width: 0.9, height: 0.6, length: 0.66, chamferRadius: 0.2), shell, at: SCNVector3(0, 0, 0), to: head)
        _ = add(SCNBox(width: 0.7, height: 0.32, length: 0.05, chamferRadius: 0.02), dark, at: SCNVector3(0, 0.02, 0.32), to: head)
        var eyes: [SCNNode] = []
        for x in [-0.17, 0.17] as [Float] {
            eyes.append(add(SCNSphere(radius: 0.075), eyeGlow, at: SCNVector3(x, 0.03, 0.34), to: head))
        }
        _ = add(SCNCylinder(radius: 0.02, height: 0.22), dark, at: SCNVector3(0, 0.41, 0), to: head)
        _ = add(SCNSphere(radius: 0.06), accent, at: SCNVector3(0, 0.55, 0), to: head)

        // Arms: the shoulder joint is at the top and the arm hangs down.
        var arms: [SCNNode] = []
        for side in [-1, 1] as [Float] {
            let shoulder = SCNNode()
            shoulder.position = SCNVector3(side * 0.5, 0.98, 0)
            body.addChildNode(shoulder)
            _ = add(SCNCapsule(capRadius: 0.085, height: 0.6), accent, at: SCNVector3(0, -0.25, 0), to: shoulder)
            arms.append(shoulder)
        }

        return HoloContent(node: root) { time in
            let t = Float(time)
            body.position.y = abs(sin(t * 2.2)) * 0.05
            body.eulerAngles.y = sin(t * 0.6) * 0.5
            head.eulerAngles.y = sin(t * 1.3) * 0.35
            arms[0].eulerAngles = SCNVector3(sin(t * 2.2) * 0.5, 0, -0.18)
            // Right hand waves
            arms[1].eulerAngles = SCNVector3(0, 0, 2.3 + sin(t * 5) * 0.35)
            // Occasional blink
            let blink: Float = fmod(t, 3.2) < 0.12 ? 0.1 : 1
            eyes.forEach { $0.scale = SCNVector3(1, blink, 1) }
        }
    }

    // MARK: USDZ import

    static func imported(from url: URL) throws -> HoloContent {
        let source = try SCNScene(url: url, options: [.checkConsistency: false])
        let container = SCNNode()
        source.rootNode.childNodes.forEach { container.addChildNode($0) }

        // Normalize: scale to radius about 1, center horizontally, rest the bottom on y = 0.
        let (minBound, maxBound) = container.boundingBox
        let extent = SCNVector3(maxBound.x - minBound.x, maxBound.y - minBound.y, maxBound.z - minBound.z)
        let largest = max(extent.x, extent.y, extent.z)
        guard largest > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let scale = 2 / largest
        container.scale = SCNVector3(scale, scale, scale)
        container.position = SCNVector3(
            -(minBound.x + maxBound.x) / 2 * scale,
            -minBound.y * scale,
            -(minBound.z + maxBound.z) / 2 * scale
        )

        let spinner = SCNNode()
        spinner.addChildNode(container)
        return HoloContent(node: spinner) { time in
            spinner.eulerAngles.y = Float(time * 0.4)
        }
    }
}

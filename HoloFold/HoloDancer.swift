import SceneKit
import UIKit

// A K-pop style chibi cartoon girl: a jointed body assembled from primitive shapes,
// with the dance computed directly by "beat → joint angle" functions, without any external model or animation files.

extension HoloContent {
    static func dancer() -> HoloContent {
        let rig = DancerRig()
        return HoloContent(node: rig.root) { time in rig.update(time: time) }
    }
}

/// The full-body pose at one instant. Angles are in radians.
private struct DancePose {
    var hipsX: Float = 0        // hips shift left/right
    var hipsDrop: Float = 0     // hips drop (knee bend)
    var yaw: Float = 0          // whole-body turn
    var hipsRoll: Float = 0     // hip pop
    var lean: Float = 0         // upper body leans forward/back
    var twist: Float = 0        // upper body twist
    var sway: Float = 0         // upper body leans left/right
    var headYaw: Float = 0
    var headRoll: Float = 0
    var armRaiseL: Float = 0.3  // arm raised outward: 0 hangs down, π is overhead
    var armRaiseR: Float = 0.3
    var armSwingL: Float = 0    // arm swings forward
    var armSwingR: Float = 0
    var elbowL: Float = 0.3     // elbow bend
    var elbowR: Float = 0.3
    var legOutL: Float = 0.06   // leg opens outward
    var legOutR: Float = 0.06
    var kneeLiftL: Float = 0    // knee lift
    var kneeLiftR: Float = 0

    private static let keys: [WritableKeyPath<DancePose, Float>] = [
        \.hipsX, \.hipsDrop, \.yaw, \.hipsRoll, \.lean, \.twist, \.sway, \.headYaw, \.headRoll,
        \.armRaiseL, \.armRaiseR, \.armSwingL, \.armSwingR, \.elbowL, \.elbowR,
        \.legOutL, \.legOutR, \.kneeLiftL, \.kneeLiftR,
    ]

    static func mix(_ a: DancePose, _ b: DancePose, _ t: Float) -> DancePose {
        var result = a
        for key in keys { result[keyPath: key] = a[keyPath: key] + (b[keyPath: key] - a[keyPath: key]) * t }
        return result
    }
}

private func smoothstep(_ x: Float) -> Float {
    let t = min(max(x, 0), 1)
    return t * t * (3 - 2 * t)
}

private final class DancerRig {
    let root = SCNNode()

    private static let beatsPerMinute: Double = 118
    private static let hipHeight: Float = 0.78
    private static let legLength: Float = 0.66

    private let hips = SCNNode()
    private let spine = SCNNode()
    private let head = SCNNode()
    private var shoulders: [SCNNode] = []   // [left, right]
    private var elbows: [SCNNode] = []
    private var hipJoints: [SCNNode] = []
    private var knees: [SCNNode] = []
    private var tails: [SCNNode] = []
    private var eyes: [SCNNode] = []
    private var stageLights: [SCNNode] = []
    private var rings: [SCNNode] = []

    /// Four moves of 8 beats each, played in a loop.
    private let moves: [(Float) -> DancePose] = [stepTouch, pointUp, waveOverhead, spinAndPose]

    init() {
        build()
    }

    // MARK: Building the body

    private func build() {
        let skin = HoloContent.pbr(UIColor(red: 1.0, green: 0.85, blue: 0.76, alpha: 1), metalness: 0, roughness: 0.7)
        let hair = HoloContent.pbr(UIColor(red: 0.47, green: 0.33, blue: 0.86, alpha: 1), metalness: 0, roughness: 0.45)
        let top = HoloContent.pbr(UIColor(red: 1.0, green: 0.40, blue: 0.68, alpha: 1), metalness: 0, roughness: 0.5)
        let skirt = HoloContent.pbr(UIColor(red: 0.97, green: 0.97, blue: 1.0, alpha: 1), metalness: 0, roughness: 0.6)
        let boots = HoloContent.pbr(UIColor(red: 0.93, green: 0.93, blue: 1.0, alpha: 1), metalness: 0.1, roughness: 0.3)
        let accent = HoloContent.pbr(UIColor(red: 0.30, green: 0.90, blue: 0.95, alpha: 1), metalness: 0.2, roughness: 0.35)
        let eyeColor = HoloContent.pbr(UIColor(red: 0.16, green: 0.10, blue: 0.30, alpha: 1), metalness: 0, roughness: 0.2)
        let white = HoloContent.glow(.white)
        let blush = HoloContent.pbr(UIColor(red: 1.0, green: 0.55, blue: 0.62, alpha: 1), metalness: 0, roughness: 0.9)

        @discardableResult
        func add(_ geometry: SCNGeometry, _ material: SCNMaterial, to parent: SCNNode,
                 at position: SCNVector3 = SCNVector3Zero, scale: SCNVector3 = SCNVector3(1, 1, 1)) -> SCNNode {
            geometry.firstMaterial = material
            let node = SCNNode(geometry: geometry)
            node.position = position
            node.scale = scale
            parent.addChildNode(node)
            return node
        }
        func joint(in parent: SCNNode, at position: SCNVector3) -> SCNNode {
            let node = SCNNode()
            node.position = position
            parent.addChildNode(node)
            return node
        }

        root.addChildNode(hips)
        hips.position = SCNVector3(0, Self.hipHeight, 0)

        // Skirt and belt
        add(SCNCone(topRadius: 0.15, bottomRadius: 0.36, height: 0.28), skirt, to: hips, at: SCNVector3(0, -0.06, 0))
        add(SCNTube(innerRadius: 0.14, outerRadius: 0.165, height: 0.05), accent, to: hips, at: SCNVector3(0, 0.07, 0))

        // Upper body
        spine.position = SCNVector3(0, 0.06, 0)
        hips.addChildNode(spine)
        add(SCNCapsule(capRadius: 0.155, height: 0.5), top, to: spine, at: SCNVector3(0, 0.22, 0))
        add(SCNCylinder(radius: 0.06, height: 0.1), skin, to: spine, at: SCNVector3(0, 0.48, 0))

        // Head
        head.position = SCNVector3(0, 0.5, 0)
        spine.addChildNode(head)
        add(SCNSphere(radius: 0.34), skin, to: head, at: SCNVector3(0, 0.3, 0), scale: SCNVector3(1, 0.95, 0.97))
        // Hair: a big sphere at the back of the head + bangs + twin tails
        add(SCNSphere(radius: 0.365), hair, to: head, at: SCNVector3(0, 0.34, -0.07))
        add(SCNSphere(radius: 0.2), hair, to: head, at: SCNVector3(-0.1, 0.55, 0.2), scale: SCNVector3(1.25, 0.5, 0.75))
        add(SCNSphere(radius: 0.2), hair, to: head, at: SCNVector3(0.13, 0.54, 0.2), scale: SCNVector3(1.0, 0.5, 0.75))
        for side in [-1, 1] as [Float] {
            let tail = joint(in: head, at: SCNVector3(side * 0.31, 0.52, -0.06))
            add(SCNSphere(radius: 0.075), accent, to: tail)
            add(SCNCapsule(capRadius: 0.1, height: 0.62), hair, to: tail, at: SCNVector3(0, -0.3, 0), scale: SCNVector3(1, 1, 0.85))
            tails.append(tail)

            // Eyes, highlights, blush
            let eye = add(SCNSphere(radius: 0.055), eyeColor, to: head, at: SCNVector3(side * 0.13, 0.28, 0.3), scale: SCNVector3(1, 1.45, 0.5))
            add(SCNSphere(radius: 0.018), white, to: eye, at: SCNVector3(0.015, 0.02, 0.05))
            eyes.append(eye)
            add(SCNSphere(radius: 0.05), blush, to: head, at: SCNVector3(side * 0.21, 0.17, 0.26), scale: SCNVector3(1.2, 0.6, 0.3))

            // Arm: shoulder → upper arm → elbow → forearm → hand
            let shoulder = joint(in: spine, at: SCNVector3(side * 0.2, 0.42, 0))
            add(SCNCapsule(capRadius: 0.06, height: 0.3), top, to: shoulder, at: SCNVector3(0, -0.12, 0))
            let elbow = joint(in: shoulder, at: SCNVector3(0, -0.26, 0))
            add(SCNCapsule(capRadius: 0.05, height: 0.28), skin, to: elbow, at: SCNVector3(0, -0.11, 0))
            add(SCNTube(innerRadius: 0.045, outerRadius: 0.06, height: 0.04), accent, to: elbow, at: SCNVector3(0, -0.2, 0))
            add(SCNSphere(radius: 0.065), skin, to: elbow, at: SCNVector3(0, -0.27, 0))
            shoulders.append(shoulder)
            elbows.append(elbow)

            // Leg: hip → thigh → knee → boot
            let hipJoint = joint(in: hips, at: SCNVector3(side * 0.1, -0.1, 0))
            add(SCNCapsule(capRadius: 0.07, height: 0.34), skin, to: hipJoint, at: SCNVector3(0, -0.14, 0))
            let knee = joint(in: hipJoint, at: SCNVector3(0, -0.29, 0))
            add(SCNCapsule(capRadius: 0.078, height: 0.36), boots, to: knee, at: SCNVector3(0, -0.15, 0))
            add(SCNBox(width: 0.14, height: 0.09, length: 0.25, chamferRadius: 0.04), boots, to: knee, at: SCNVector3(0, -0.33, 0.05))
            hipJoints.append(hipJoint)
            knees.append(knee)
        }
        add(SCNSphere(radius: 0.03), blush, to: head, at: SCNVector3(0, 0.15, 0.32), scale: SCNVector3(1.3, 0.6, 0.4))

        // Stage: a neon ring on the floor + two colored lights that flash with the beat
        let ringSpecs: [(CGFloat, UIColor)] = [
            (1.0, UIColor(red: 1.0, green: 0.25, blue: 0.7, alpha: 1)),
            (1.22, UIColor(red: 0.2, green: 0.85, blue: 1.0, alpha: 1)),
        ]
        for (radius, color) in ringSpecs {
            let tube = SCNTube(innerRadius: radius - 0.035, outerRadius: radius, height: 0.012)
            tube.radialSegmentCount = 96
            let ring = add(tube, HoloContent.glow(color), to: root, at: SCNVector3(0, 0.008, 0))
            ring.castsShadow = false
            rings.append(ring)

            let light = SCNLight()
            light.type = .omni
            light.color = color
            light.intensity = 40
            let lightNode = SCNNode()
            lightNode.light = light
            root.addChildNode(lightNode)
            stageLights.append(lightNode)
        }
    }

    // MARK: Per-frame update

    func update(time: TimeInterval) {
        let beat = time * Self.beatsPerMinute / 60
        let phrase = Int(beat / 8)
        let local = Float(beat - Double(phrase) * 8)

        // Each section starts by blending smoothly from the previous one over 3/4 of a beat.
        var pose = moves[phrase % moves.count](local)
        if local < 0.75 {
            let previous = moves[(phrase + moves.count - 1) % moves.count](8)
            pose = .mix(previous, pose, smoothstep(local / 0.75))
        }
        apply(pose, beat: Float(beat.truncatingRemainder(dividingBy: 64)), time: Float(time.truncatingRemainder(dividingBy: 3600)))
    }

    private func apply(_ pose: DancePose, beat: Float, time: Float) {
        // A little "sit" down on every beat is where the groove comes from.
        let groove = 0.5 + 0.5 * cos(2 * .pi * beat)
        let drop = pose.hipsDrop + 0.045 * groove

        root.eulerAngles.y = pose.yaw
        hips.position = SCNVector3(pose.hipsX, Self.hipHeight - drop, 0)
        hips.eulerAngles.z = pose.hipsRoll
        spine.eulerAngles = SCNVector3(pose.lean, pose.twist, pose.sway - pose.hipsRoll * 0.6)
        head.eulerAngles = SCNVector3(-pose.lean * 0.5, pose.headYaw, pose.headRoll)

        // Legs: the knees bend as much as the hips drop; when the hips shift, the legs lean the opposite way so the feet stay planted.
        let bend = acos(min(max(1 - drop / Self.legLength, 0), 1))
        let plant = -asin(min(max(pose.hipsX / Self.legLength, -0.9), 0.9)) - pose.hipsRoll
        let legOut = [-pose.legOutL, pose.legOutR]
        let kneeLift = [pose.kneeLiftL, pose.kneeLiftR]
        for i in 0..<2 {
            hipJoints[i].eulerAngles = SCNVector3(-(bend + kneeLift[i]), 0, plant + legOut[i])
            knees[i].eulerAngles.x = 2 * bend + kneeLift[i] * 1.7
        }

        shoulders[0].eulerAngles = SCNVector3(-pose.armSwingL, 0, -pose.armRaiseL)
        shoulders[1].eulerAngles = SCNVector3(-pose.armSwingR, 0, pose.armRaiseR)
        elbows[0].eulerAngles.x = -pose.elbowL
        elbows[1].eulerAngles.x = -pose.elbowR

        // The twin tails swing along half a beat behind.
        let lag = sin(.pi * (beat - 0.3))
        tails[0].eulerAngles = SCNVector3(0.15 * lag, 0, -0.3 + 0.3 * lag - pose.headRoll)
        tails[1].eulerAngles = SCNVector3(-0.15 * lag, 0, 0.3 + 0.3 * lag - pose.headRoll)

        let blink: Float = fmod(time, 2.8) < 0.1 ? 0.15 : 1
        eyes.forEach { $0.scale = SCNVector3(1, 1.45 * blink, 0.5) }

        // The stage lights circle the stage, their brightness pulsing with the beat.
        for (i, node) in stageLights.enumerated() {
            let angle = time * 0.9 + Float(i) * .pi
            node.position = SCNVector3(cos(angle) * 1.5, 1.5, sin(angle) * 1.5 + 0.6)
            node.light?.intensity = CGFloat(25 + 45 * groove)
        }
        for (i, ring) in rings.enumerated() {
            let pulse = 1 + 0.05 * (i == 0 ? groove : 1 - groove)
            ring.scale = SCNVector3(pulse, 1, pulse)
        }
    }

    // MARK: The four moves (the parameter is the beat within the section, 0...8)

    /// Side-to-side step + arms swinging back and forth.
    private static func stepTouch(_ b: Float) -> DancePose {
        var pose = DancePose()
        let side = sin(.pi * b / 2)
        let swing = sin(.pi * b)
        pose.hipsX = 0.14 * side
        pose.hipsRoll = 0.12 * side
        pose.sway = -0.08 * side
        pose.headRoll = 0.12 * side
        pose.armRaiseL = 0.4
        pose.armRaiseR = 0.4
        pose.armSwingL = 0.7 * swing
        pose.armSwingR = -0.7 * swing
        pose.elbowL = 1.1
        pose.elbowR = 1.1
        pose.legOutL = 0.06 + 0.2 * max(-side, 0)
        pose.legOutR = 0.06 + 0.2 * max(side, 0)
        return pose
    }

    /// Left and right hands take turns pointing at the sky, the other hand on the hip.
    private static func pointUp(_ b: Float) -> DancePose {
        var pose = DancePose()
        let alt = sin(.pi * b)
        let right = smoothstep(alt * 1.5 + 0.5), left = 1 - right
        pose.armRaiseR = 0.6 + 2.2 * right
        pose.armRaiseL = 0.6 + 2.2 * left
        pose.elbowR = 1.6 * (1 - right)
        pose.elbowL = 1.6 * (1 - left)
        pose.hipsRoll = 0.16 * (left - right)
        pose.hipsX = 0.06 * (right - left)
        pose.twist = 0.25 * (left - right)
        pose.headYaw = 0.3 * (right - left)
        pose.hipsDrop = 0.02
        return pose
    }

    /// Both hands overhead, waving left and right.
    private static func waveOverhead(_ b: Float) -> DancePose {
        var pose = DancePose()
        let wave = sin(.pi * b)
        pose.armRaiseR = 2.5 + 0.4 * wave
        pose.armRaiseL = 2.5 - 0.4 * wave
        pose.elbowL = 0.25
        pose.elbowR = 0.25
        pose.sway = -0.14 * wave
        pose.hipsRoll = 0.12 * wave
        pose.hipsX = 0.05 * wave
        pose.headRoll = -0.15 * wave
        pose.kneeLiftL = 0.25 * max(wave, 0)
        pose.kneeLiftR = 0.25 * max(-wave, 0)
        return pose
    }

    /// First 4 beats: spin once with arms spread; last 4 beats: strike a V-sign pose.
    private static func spinAndPose(_ b: Float) -> DancePose {
        var spin = DancePose()
        spin.armRaiseL = 1.45
        spin.armRaiseR = 1.45
        spin.elbowL = 0.1
        spin.elbowR = 0.1

        var final = DancePose()
        final.armRaiseR = 1.1
        final.armSwingR = 0.5
        final.elbowR = 2.3
        final.armRaiseL = 0.75
        final.elbowL = 1.7
        final.hipsRoll = 0.18
        final.hipsX = -0.05
        final.sway = 0.1
        final.headRoll = -0.2
        final.kneeLiftL = 0.5 + 0.1 * sin(.pi * b)

        var pose = DancePose.mix(spin, final, smoothstep((b - 3.6) / 0.8))
        // After a full turn the angle resets to zero; the facing is unchanged.
        pose.yaw = b < 4 ? 2 * .pi * smoothstep(b / 4) : 0
        return pose
    }
}

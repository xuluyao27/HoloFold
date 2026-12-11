import CoreGraphics
import simd
import XCTest
@testable import HoloFold

/// Checks the invariants that make the two half-screens read as one 3D space.
final class GeometryTests: XCTestCase {
    // iPhone Duo inner display in portrait: 669 x 951 pt at 60.37 pt/cm.
    private let viewSize = CGSize(width: 669, height: 951)
    private let pointsPerCm: Float = 60.37
    private let horizontalFold = CGRect(x: 0, y: 470, width: 669, height: 11)
    private let verticalFold = CGRect(x: 329, y: 0, width: 11, height: 951)
    private let angles: [Float] = [90, 110, 150, 180]

    private var cases: [(name: String, fold: CGRect, stance: HoloLayout.Stance?)] {
        [
            ("horizontal/auto", horizontalFold, nil),
            ("horizontal/table-flipped", horizontalFold, .table(floorFirst: true)),
            ("horizontal/handheld", horizontalFold, .handheld),
            ("vertical/auto", verticalFold, nil),
            ("vertical/table", verticalFold, .table(floorFirst: false)),
            ("vertical/table-flipped", verticalFold, .table(floorFirst: true)),
        ]
    }

    private func layout(_ fold: CGRect?, _ degrees: Float, _ stance: HoloLayout.Stance?) -> HoloLayout {
        HoloLayout.make(viewSize: viewSize, fold: fold, angle: degrees * .pi / 180,
                        pointsPerCm: pointsPerCm, stance: stance)
    }

    /// Eye positions in front of every panel of the layout.
    private func eyes(for layout: HoloLayout) -> [SIMD3<Float>] {
        let offsets: [SIMD3<Float>] = [SIMD3(0, 0, 0), SIMD3(-6, 3, -4), SIMD3(7, -2, 5)]
        return offsets.map { layout.defaultEye + $0 }.filter { eye in
            layout.panels.allSatisfy { simd_dot($0.normal, eye - $0.pa) > 1 }
        }
    }

    private func assertClose(_ a: CGPoint, _ b: CGPoint, _ message: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThan(hypot(a.x - b.x, a.y - b.y), 0.05, "\(message): \(a) vs \(b)", file: file, line: line)
    }

    func testAutomaticStanceFollowsFoldDirection() {
        XCTAssertEqual(layout(horizontalFold, 110, nil).mode, .table)
        XCTAssertEqual(layout(verticalFold, 110, nil).mode, .handheld)
        XCTAssertEqual(layout(nil, 180, nil).mode, .flat)
        XCTAssertEqual(layout(nil, 180, nil).panels.count, 1)
    }

    /// A point that lies on a screen must be drawn at its own pixel no matter
    /// where the eye is. This is what makes the screen behave like a window.
    func testSurfacePointsProjectOntoThemselves() {
        for (name, fold, stance) in cases {
            for degrees in angles {
                let layout = layout(fold, degrees, stance)
                let eyes = eyes(for: layout)
                XCTAssertFalse(eyes.isEmpty, "\(name) \(degrees): no eye in front of both panels")
                for eye in eyes {
                    for panel in layout.panels {
                        for (fx, fy) in [(0.1, 0.2), (0.5, 0.5), (0.9, 0.85)] {
                            let point = CGPoint(x: panel.viewport.minX + panel.viewport.width * fx,
                                                y: panel.viewport.minY + panel.viewport.height * fy)
                            let projected = panel.viewPoint(world: panel.worldPoint(viewPoint: point), eye: eye)
                            assertClose(projected, point, "\(name) \(degrees) deg surface")
                        }
                    }
                }
            }
        }
    }

    /// Both panels must agree about points on the fold, in world space and on
    /// screen. Otherwise objects would tear where the two renders meet.
    func testPanelsAgreeAlongTheFold() {
        for (name, fold, stance) in cases {
            for degrees in angles {
                let layout = layout(fold, degrees, stance)
                let first = layout.panels[0], second = layout.panels[1]
                let onFold = fold.width > fold.height
                    ? [CGPoint(x: 100, y: fold.midY), CGPoint(x: 500, y: fold.midY)]
                    : [CGPoint(x: fold.midX, y: 200), CGPoint(x: fold.midX, y: 800)]
                for point in onFold {
                    let world = first.worldPoint(viewPoint: point)
                    XCTAssertLessThan(simd_length(world - second.worldPoint(viewPoint: point)), 1e-3,
                                      "\(name) \(degrees) deg: panels disagree in world space")
                    for eye in eyes(for: layout) {
                        assertClose(first.viewPoint(world: world, eye: eye),
                                    second.viewPoint(world: world, eye: eye), "\(name) \(degrees) deg fold")
                    }
                }
            }
        }
    }

    func testPanelsKeepTheirPhysicalSizeAndMeetAtTheHingeAngle() {
        for (name, fold, stance) in cases {
            for degrees in angles {
                let layout = layout(fold, degrees, stance)
                for panel in layout.panels {
                    XCTAssertEqual(panel.width, Float(panel.viewport.width) / pointsPerCm, accuracy: 1e-3, name)
                    XCTAssertEqual(panel.height, Float(panel.viewport.height) / pointsPerCm, accuracy: 1e-3, name)
                    XCTAssertEqual(simd_dot(panel.right, panel.up), 0, accuracy: 1e-4, name)
                }
                // The angle between the two screens' normals is 180 deg minus the hinge angle.
                let cosine = simd_dot(layout.panels[0].normal, layout.panels[1].normal)
                XCTAssertEqual(cosine, cos((180 - degrees) * .pi / 180), accuracy: 1e-3, "\(name) \(degrees) deg")
            }
        }
    }

    func testTableStanceHasAFloorOnTheTable() {
        for flipped in [false, true] {
            let layout = layout(horizontalFold, 100, .table(floorFirst: flipped))
            XCTAssertTrue(layout.hasFloor)
            let floor = layout.panels[flipped ? 0 : 1]
            for corner in [floor.pa, floor.pb, floor.pc] {
                XCTAssertEqual(corner.y, 0, accuracy: 1e-4)
            }
            XCTAssertEqual(floor.normal.y, 1, accuracy: 1e-4)
            XCTAssertEqual(layout.stageCenter.y, 0, accuracy: 1e-4)
        }
    }

    func testPlayVolumeStaysInsideTheRoom() {
        for (name, fold, stance) in cases {
            let layout = layout(fold, 110, stance)
            let volume = layout.playVolume, room = layout.room
            for axis in 0..<3 {
                XCTAssertLessThan(volume.min[axis], volume.max[axis], "\(name) axis \(axis)")
                XCTAssertGreaterThanOrEqual(volume.min[axis], room.min[axis], "\(name) axis \(axis)")
            }
        }
    }
}

final class OneEuroFilterTests: XCTestCase {
    func testFirstSamplePassesThrough() {
        var filter = OneEuroFilter()
        XCTAssertEqual(filter.filter(SIMD3(1, 2, 3), dt: 1 / 60), SIMD3(1, 2, 3))
    }

    func testConvergesOnAConstantSignalAndVelocitySettles() {
        var filter = OneEuroFilter()
        _ = filter.filter(SIMD3(0, 0, 30), dt: 1 / 60)
        var output = SIMD3<Float>(repeating: 0)
        for _ in 0..<600 { output = filter.filter(SIMD3(5, 10, 40), dt: 1 / 60) }
        XCTAssertLessThan(simd_length(output - SIMD3(5, 10, 40)), 0.01)
        XCTAssertLessThan(simd_length(filter.velocity), 0.05)
    }

    func testSmoothsJitter() {
        var filter = OneEuroFilter()
        var generator = SystemRandomNumberGenerator()
        var maxDeviation: Float = 0
        for index in 0..<600 {
            let noise = SIMD3<Float>.random(in: -0.2...0.2, using: &generator)
            let output = filter.filter(SIMD3(0, 20, 35) + noise, dt: 1 / 60)
            if index > 120 { maxDeviation = max(maxDeviation, simd_length(output - SIMD3(0, 20, 35))) }
        }
        // Raw jitter reaches about 0.35 cm; the filtered signal must be clearly steadier.
        XCTAssertLessThan(maxDeviation, 0.2)
    }

    func testResetForgetsHistory() {
        var filter = OneEuroFilter()
        _ = filter.filter(SIMD3(0, 0, 0), dt: 1 / 60)
        _ = filter.filter(SIMD3(9, 9, 9), dt: 1 / 60)
        filter.reset()
        XCTAssertEqual(filter.velocity, .zero)
        XCTAssertEqual(filter.filter(SIMD3(4, 5, 6), dt: 1 / 60), SIMD3(4, 5, 6))
    }
}

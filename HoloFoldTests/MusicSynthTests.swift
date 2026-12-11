import XCTest
@testable import HoloFold

/// Renders every track offline and checks the signal is well-behaved.
final class MusicSynthTests: XCTestCase {
    private let sampleRate = 48_000.0
    private let block = 512

    private struct Stats {
        var peak: Float = 0
        var sumOfSquares = 0.0
        var nonFinite = 0
        var frames = 0
        var rms: Double { sqrt(sumOfSquares / Double(max(frames, 1))) }
    }

    private func render(_ synth: MusicSynth, seconds: Double, from hostTime: Double = 1000,
                        each: ((Int, [Float]) -> Void)? = nil) -> Stats {
        var left = [Float](repeating: 0, count: block), right = left
        var stats = Stats()
        var host = hostTime
        var blockIndex = 0
        while Double(stats.frames) < seconds * sampleRate {
            left.withUnsafeMutableBufferPointer { l in
                right.withUnsafeMutableBufferPointer { r in
                    synth.render(left: l.baseAddress!, right: r.baseAddress!, frames: block, hostTime: host)
                }
            }
            for index in 0..<block {
                for value in [left[index], right[index]] {
                    guard value.isFinite else { stats.nonFinite += 1; continue }
                    stats.peak = max(stats.peak, abs(value))
                }
                stats.sumOfSquares += Double(left[index] * left[index])
            }
            each?(blockIndex, left)
            stats.frames += block
            host += Double(block) / sampleRate
            blockIndex += 1
        }
        return stats
    }

    func testEveryTrackIsAudibleFiniteAndDoesNotClip() {
        for track in MusicTrack.allCases {
            let stats = render(MusicSynth(sampleRate: sampleRate, track: track), seconds: 8)
            XCTAssertEqual(stats.nonFinite, 0, "\(track): NaN or infinite samples")
            XCTAssertLessThan(stats.peak, 0.98, "\(track): clipping")
            XCTAssertGreaterThan(stats.rms, 0.02, "\(track): silent")
            XCTAssertLessThan(stats.rms, 0.4, "\(track): too loud")
        }
    }

    func testEveryPresetHasATrack() {
        // Exhaustiveness is checked by the compiler; this guards the scores themselves.
        for track in MusicTrack.allCases {
            let song = Song.song(for: track)
            XCTAssertGreaterThan(song.bpm, 40, "\(track)")
            XCTAssertFalse(song.chords.isEmpty, "\(track)")
        }
        XCTAssertEqual(Song.song(for: HoloPreset.dancer.musicTrack).bpm, 118,
                       "the dancer's choreography is written for 118 BPM")
    }

    func testRenderingIsDrivenByHostTime() {
        // Two synths started at the same host time must produce the same audio,
        // which is what keeps the music locked to the animation clock.
        let a = MusicSynth(sampleRate: sampleRate, track: .pop)
        let b = MusicSynth(sampleRate: sampleRate, track: .pop)
        var first: [Float] = [], second: [Float] = []
        _ = render(a, seconds: 1, from: 42) { _, samples in first += samples }
        _ = render(b, seconds: 1, from: 42) { _, samples in second += samples }
        XCTAssertEqual(first, second)
        XCTAssertEqual(a.renderedFrames, b.renderedFrames)
    }

    func testSwitchingTracksStaysFiniteAndBounded() {
        let synth = MusicSynth(sampleRate: sampleRate, track: .ocean)
        let stats = render(synth, seconds: 6) { blockIndex, _ in
            if blockIndex == 150 { synth.setTrack(.space) }
            if blockIndex == 350 { synth.setTrack(.electro) }
        }
        XCTAssertEqual(stats.nonFinite, 0)
        XCTAssertLessThan(stats.peak, 0.98)
    }
}

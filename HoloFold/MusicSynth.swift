import Foundation

// Background music synthesizer: no audio files are bundled; every sound is computed in real time by the formulas below.
//
// The approach is a "stateless step sequencer": given an absolute time t, it can compute what each instrument should be sounding at that instant.
// The benefit is that music and visuals share one clock (the dancer's steps are computed from the same t), so they are inherently in sync.

/// The track for each kind of scene.
enum MusicTrack: Int, CaseIterable {
    case pop, ocean, musicBox, festival, bounce, space, electro
}

/// The "score" of a track. Every 16-slot array represents the 16 sixteenth notes of one bar.
struct Song {
    enum Voice { case pluck, bell, square }

    var bpm: Double
    /// Chord progression; each chord is a set of MIDI pitches, the first being the root.
    var chords: [[Int]]
    var beatsPerChord: Double = 4

    var kick = [Float](repeating: 0, count: 16)
    var snare = [Float](repeating: 0, count: 16)
    var hat = [Float](repeating: 0, count: 16)
    /// Bass: semitones relative to the chord root; nil is a rest.
    var bass = [Int?](repeating: nil, count: 16)
    /// Arpeggio: which note of the chord to play (indices past the chord size go up an octave); nil is a rest.
    var arp = [Int?](repeating: nil, count: 16)
    var arpVoice = Voice.pluck
    var arpOctave = 1
    /// Melody: MIDI pitches laid out in eighth notes, looped; an empty array means no melody.
    var melody: [Int?] = []
    var melodyVoice = Voice.square
    /// The melody plays only on every other phrase (4 bars), so it sounds less repetitive.
    var melodyAlternates = true

    var drumLevel: Float = 0.5
    var bassLevel: Float = 0.3
    var arpLevel: Float = 0.2
    var padLevel: Float = 0.15
    var melodyLevel: Float = 0.2
    /// Echo amount (0 for none).
    var echo: Float = 0.3

    static func song(for track: MusicTrack) -> Song {
        let n: Int? = nil
        switch track {
        case .pop:
            // Bright synth-pop: four-on-the-floor kick, offbeat hats, octave-jumping bass. 118 BPM, same as the dancer.
            var song = Song(bpm: 118, chords: [[66, 69, 73], [62, 66, 69], [57, 61, 64], [64, 68, 71]])
            song.kick = [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]
            song.snare = [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0.3]
            song.hat = [0.2, 0.15, 0.8, 0.15, 0.2, 0.15, 0.8, 0.15, 0.2, 0.15, 0.8, 0.15, 0.2, 0.15, 0.8, 0.3]
            song.bass = [0, n, 0, 12, n, 0, 12, n, 0, n, 0, 12, n, 0, 12, 7]
            song.arp = [0, 2, 1, 2, 3, 2, 1, 2, 0, 2, 1, 2, 3, 2, 4, 2]
            song.melody = [85, n, 85, 83, 81, n, 78, n, 81, n, 81, 83, 85, n, 81, n,
                           88, n, 85, n, 81, 83, 85, n, 83, n, 83, 80, 83, n, 76, n]
            song.arpLevel = 0.14
            return song

        case .ocean:
            // Soothing underwater ambience: no drums, a sustained pad with slow bells.
            var song = Song(bpm: 72, chords: [[60, 64, 67, 71], [57, 60, 64, 67], [53, 57, 60, 64], [55, 59, 62, 64]])
            song.beatsPerChord = 8
            song.bass = [0, n, n, n, n, n, n, n, n, n, n, n, n, n, n, n]
            song.arp = [0, n, 2, n, 1, n, 3, n, 2, n, 1, n, 3, n, 2, n]
            song.arpVoice = .bell
            song.padLevel = 0.26
            song.arpLevel = 0.16
            song.bassLevel = 0.22
            song.echo = 0.5
            return song

        case .musicBox:
            // Music box: a bell melody in the high register, with hats as sleigh bells.
            var song = Song(bpm: 100, chords: [[60, 64, 67], [59, 62, 67], [57, 60, 64], [53, 57, 60]])
            song.hat = [0.3, 0, 0.15, 0, 0.3, 0, 0.15, 0, 0.3, 0, 0.15, 0, 0.3, 0, 0.15, 0.1]
            song.bass = [0, n, n, n, n, n, n, n, 0, n, n, n, n, n, n, n]
            song.arp = [0, n, 1, n, 2, n, 1, n, 3, n, 2, n, 1, n, 2, n]
            song.arpVoice = .bell
            song.arpOctave = 1
            song.melody = [84, n, 88, n, 91, n, 88, n, 86, n, 91, n, 86, n, 83, n,
                           84, n, 88, n, 93, n, 88, n, 89, n, 88, n, 86, n, 84, n]
            song.melodyVoice = .bell
            song.melodyAlternates = false
            song.drumLevel = 0.25
            song.bassLevel = 0.2
            song.padLevel = 0.1
            song.melodyLevel = 0.24
            song.echo = 0.4
            return song

        case .festival:
            // Festive: fast, major key, a fanfare melody with a touch of snare roll.
            var song = Song(bpm: 132, chords: [[62, 66, 69], [57, 61, 64], [59, 62, 66], [55, 59, 62]])
            song.kick = [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0]
            song.snare = [0, 0, 0, 0, 1, 0, 0, 0.3, 0, 0, 0, 0, 1, 0, 0.4, 0.6]
            song.hat = [0.5, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0.5, 0, 0.5, 0]
            song.bass = [0, n, 0, n, 0, n, 0, n, 0, n, 0, n, 7, n, 7, n]
            song.arp = [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 4, 3, 2, 1, 2, 3]
            song.melody = [86, n, 86, 86, 90, n, 93, n, 88, n, 88, 88, 93, n, 88, n,
                           90, n, 86, n, 83, n, 86, n, 91, n, 90, n, 88, n, 86, n]
            song.arpLevel = 0.1
            return song

        case .bounce:
            // Playful: staccato plucks and a bass that jumps around.
            var song = Song(bpm: 108, chords: [[53, 57, 60], [50, 53, 57], [58, 62, 65], [60, 64, 67]])
            song.kick = [1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0]
            song.snare = [0, 0, 0, 0, 0.8, 0, 0, 0, 0, 0, 0, 0, 0.8, 0, 0, 0]
            song.hat = [0.5, 0, 0, 0.3, 0.5, 0, 0, 0.3, 0.5, 0, 0, 0.3, 0.5, 0, 0, 0.3]
            song.bass = [0, n, n, 0, n, n, 7, n, 0, n, n, 0, n, 7, n, 12]
            song.arp = [0, n, 2, n, 1, n, 3, n, 2, n, 4, n, 3, n, 1, n]
            song.arpLevel = 0.24
            song.padLevel = 0.08
            return song

        case .space:
            // Space: very slow sustained notes and scattered echoing sparkles.
            var song = Song(bpm: 60, chords: [[62, 65, 69, 76], [58, 62, 65, 69], [53, 57, 60, 64], [57, 60, 64, 67]])
            song.beatsPerChord = 8
            song.bass = [0, n, n, n, n, n, n, n, n, n, n, n, n, n, n, n]
            song.arp = [0, n, n, n, n, n, 3, n, n, n, 2, n, n, n, n, n]
            song.arpVoice = .bell
            song.arpOctave = 2
            song.padLevel = 0.3
            song.arpLevel = 0.12
            song.bassLevel = 0.2
            song.echo = 0.6
            return song

        case .electro:
            // Electronic: minor key, breakbeat, a sixteenth-note square-wave arpeggio.
            var song = Song(bpm: 104, chords: [[57, 60, 64], [53, 57, 60], [60, 64, 67], [55, 59, 62]])
            song.kick = [1, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0]
            song.snare = [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0]
            song.hat = [0.5, 0.2, 0.5, 0.2, 0.5, 0.2, 0.5, 0.2, 0.5, 0.2, 0.5, 0.2, 0.5, 0.2, 0.5, 0.4]
            song.bass = [0, n, 0, n, n, 0, n, n, 0, n, 0, n, n, n, 12, n]
            song.arp = [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1, 0, 2, 1, 3]
            song.arpVoice = .square
            song.arpLevel = 0.1
            song.padLevel = 0.12
            return song
        }
    }
}

/// Renders the score into samples. Call render only on the audio thread; setTrack may be called from any thread.
final class MusicSynth {
    private let sampleRate: Double
    private let songs: [Song] = MusicTrack.allCases.map(Song.song(for:))
    private let frequencies: [Double] = (0..<128).map { 440 * pow(2, (Double($0) - 69) / 12) }

    // Track-change request: written on the main thread, read on the audio thread.
    private let lock = NSLock()
    private var requestedTrack: Int

    // Everything below is accessed only on the audio thread
    private var current: Int
    private var gain: Float = 0          // fade out, then back in, on a track change
    private var time: Double = 0
    private var hasTime = false
    private var noiseState: UInt32 = 0x1234_5678
    private var lastNoise: Float = 0
    private var echoLeft: [Float]
    private var echoRight: [Float]
    private var echoIndex = 0
    /// For debugging: how many samples have been rendered so far.
    private(set) var renderedFrames = 0

    init(sampleRate: Double, track: MusicTrack) {
        self.sampleRate = sampleRate
        requestedTrack = track.rawValue
        current = track.rawValue
        echoLeft = [Float](repeating: 0, count: Int(sampleRate * 1.2))
        echoRight = echoLeft
    }

    func setTrack(_ track: MusicTrack) {
        lock.lock()
        requestedTrack = track.rawValue
        lock.unlock()
    }

    /// - Parameter hostTime: Playback time of this buffer's first sample (seconds, same clock as CACurrentMediaTime).
    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int, hostTime: Double) {
        // Normally time advances by sample count, keeping the waveform continuous; resync only after an interruption (drift too large).
        if !hasTime || abs(time - hostTime) > 0.08 {
            time = hostTime
            hasTime = true
        }
        var target = current
        if lock.try() {
            target = requestedTrack
            lock.unlock()
        }

        renderedFrames &+= frames
        let dt = 1 / sampleRate
        let fadeStep = Float(dt / 0.25)
        for frame in 0..<frames {
            if target != current {
                gain -= fadeStep
                if gain <= 0 {
                    gain = 0
                    current = target
                    for i in echoLeft.indices { echoLeft[i] = 0; echoRight[i] = 0 }
                }
            } else if gain < 1 {
                gain = min(gain + fadeStep, 1)
            }

            let song = songs[current]
            let (dry, wet) = sample(song, at: time)

            // Echo alternating left and right, with a dotted-eighth-note delay.
            let delay = min(Int(0.75 * 60 / song.bpm * sampleRate), echoLeft.count - 1)
            let readIndex = (echoIndex + echoLeft.count - delay) % echoLeft.count
            let delayedLeft = echoLeft[readIndex], delayedRight = echoRight[readIndex]
            echoLeft[echoIndex] = wet * song.echo + delayedRight * 0.4
            echoRight[echoIndex] = delayedLeft * 0.4
            echoIndex = (echoIndex + 1) % echoLeft.count

            // Soft clipping with tanh, so many stacked notes still won't distort.
            left[frame] = tanh((dry + wet + delayedLeft) * 0.7) * gain
            right[frame] = tanh((dry + wet + delayedRight) * 0.7) * gain
            time += dt
        }
    }

    // MARK: One sample

    /// Returns (the part that bypasses the echo, the part fed into the echo).
    private func sample(_ song: Song, at t: Double) -> (Float, Float) {
        let beat = t * song.bpm / 60
        let stepDuration = 60 / song.bpm / 4
        let stepPosition = beat * 4
        let step = Int(stepPosition.rounded(.down))

        func chord(atStep s: Int) -> [Int] {
            let index = Int((Double(s) / 4 / song.beatsPerChord).rounded(.down))
            return song.chords[((index % song.chords.count) + song.chords.count) % song.chords.count]
        }
        func wrap(_ s: Int, _ count: Int) -> Int { ((s % count) + count) % count }

        // White noise, plus "high-frequency noise" from the difference of two adjacent samples (used for the hats).
        noiseState = noiseState &* 1_664_525 &+ 1_013_904_223
        let noise = Float(noiseState >> 8) / Float(1 << 23) - 1
        let brightNoise = (noise - lastNoise) * 0.5
        lastNoise = noise

        var dry: Float = 0
        var wet: Float = 0

        // Drums: every hit rings out a little, so look back a few steps and add in everything still sounding.
        var drums: Float = 0
        for back in 0..<4 {
            let s = step - back
            let tau = (stepPosition - Double(s)) * stepDuration
            let index = wrap(s, 16)
            let kick = song.kick[index]
            if kick > 0 {
                // Kick: a sine wave with a rapidly falling pitch.
                let cycles = 46 * tau + 3.4 * (1 - exp(-28 * tau))
                drums += kick * Self.osc(cycles) * Float(exp(-8 * tau)) * 0.95
            }
            let snare = song.snare[index]
            if snare > 0 {
                drums += snare * (noise * Float(exp(-20 * tau)) * 0.5 + Self.osc(185 * tau) * Float(exp(-28 * tau)) * 0.3)
            }
            let hat = song.hat[index]
            if hat > 0, back < 2 {
                drums += hat * brightNoise * Float(exp(-55 * tau)) * 0.6
            }
        }
        dry += drums * song.drumLevel

        // Bass: monophonic. In the first 10 ms of a new note the previous one is quickly faded out, so note changes don't "click".
        var newestTau: Double?
        for back in 0..<16 {
            let s = step - back
            guard let offset = song.bass[wrap(s, 16)] else { continue }
            var note = chord(atStep: s)[0] + offset
            while note > 55 { note -= 12 }
            while note < 31 { note += 12 }
            let tau = (stepPosition - Double(s)) * stepDuration
            let cycles = frequencies[note] * tau
            let tone = Self.osc(cycles) + 0.4 * Self.osc(cycles * 2) + 0.18 * Self.osc(cycles * 3)
            if let newest = newestTau {
                dry += tone * Float(exp(-2.6 * tau) * max(1 - newest / 0.01, 0)) * song.bassLevel
                break
            }
            dry += tone * Float(min(tau * 100, 1) * exp(-2.6 * tau)) * song.bassLevel
            newestTau = tau
            if tau >= 0.01 { break }
        }

        // Arpeggio
        let arpTail = song.arpVoice == .bell ? 10 : 5
        for back in 0..<arpTail {
            let s = step - back
            guard let degree = song.arp[wrap(s, 16)] else { continue }
            let tones = chord(atStep: s)
            let note = tones[degree % tones.count] + 12 * (degree / tones.count + song.arpOctave)
            let tau = (stepPosition - Double(s)) * stepDuration
            wet += voice(song.arpVoice, frequency: frequencies[min(note, 127)], tau: tau) * song.arpLevel
        }

        // Melody (one step per eighth note)
        if !song.melody.isEmpty {
            let eighthPosition = beat * 2
            let eighth = Int(eighthPosition.rounded(.down))
            let tail = song.melodyVoice == .bell ? 6 : 3
            for back in 0..<tail {
                let m = eighth - back
                let phrase = Int((Double(m) / 32).rounded(.down))
                if song.melodyAlternates, phrase % 2 == 0 { continue }
                guard let note = song.melody[wrap(m, song.melody.count)] else { continue }
                let tau = (eighthPosition - Double(m)) * stepDuration * 2
                wet += voice(song.melodyVoice, frequency: frequencies[min(note, 127)], tau: tau) * song.melodyLevel
            }
        }

        // Sustained pad: the whole chord sounds together, with a gentle dip where chords change.
        if song.padLevel > 0 {
            let chordSteps = song.beatsPerChord * 4
            let chordStart = (stepPosition / chordSteps).rounded(.down) * chordSteps
            let elapsed = (stepPosition - chordStart) * stepDuration
            let remaining = (chordStart + chordSteps - stepPosition) * stepDuration
            let envelope = Float(min(elapsed / 0.3, 1) * min(remaining / 0.3, 1))
            let tones = chord(atStep: step)
            var pad: Float = 0
            for (index, note) in tones.enumerated() {
                let cycles = frequencies[note] * t
                // Give each note a very slow rise and fall in level, so it feels less rigid.
                let wobble = 0.8 + 0.2 * Self.osc(t * (0.11 + 0.03 * Double(index)))
                pad += (Self.osc(cycles) + 0.3 * Self.osc(cycles * 2.003)) * wobble
            }
            dry += pad / Float(tones.count) * envelope * song.padLevel
            wet += pad / Float(tones.count) * envelope * song.padLevel * 0.3
        }
        return (dry, wet)
    }

    /// Three timbres; tau is how long the note has been sounding (seconds).
    private func voice(_ voice: Song.Voice, frequency: Double, tau: Double) -> Float {
        let cycles = frequency * tau
        let attack = Float(min(tau * 400, 1))
        switch voice {
        case .pluck:
            let tone = Self.osc(cycles) + 0.5 * Self.osc(cycles * 2) + 0.28 * Self.osc(cycles * 3)
            return tone * attack * Float(exp(-7 * tau)) * 0.6
        case .bell:
            // The overtones are not integer multiples, which is what makes it sound metallic.
            let tone = Self.osc(cycles)
                + 0.4 * Self.osc(cycles * 2.0) * Float(exp(-4 * tau))
                + 0.22 * Self.osc(cycles * 3.01) * Float(exp(-8 * tau))
                + 0.12 * Self.osc(cycles * 4.2) * Float(exp(-12 * tau))
            return tone * attack * Float(exp(-3 * tau)) * 0.6
        case .square:
            // A "rounded square wave" using only the first few odd harmonics, to avoid harsh artifacts in the high register.
            let tone = Self.osc(cycles) + Self.osc(cycles * 3) / 3 + Self.osc(cycles * 5) / 5
            return tone * attack * Float(exp(-4.5 * tau)) * 0.55
        }
    }

    /// Sine oscillator: the argument is "how many cycles have turned". Taking the fractional part before converting to Float keeps precision over long runs.
    @inline(__always)
    private static func osc(_ cycles: Double) -> Float {
        sin(Float(cycles - cycles.rounded(.down)) * (2 * .pi))
    }
}

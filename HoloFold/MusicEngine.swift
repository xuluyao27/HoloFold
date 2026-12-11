import AVFoundation

/// Connects MusicSynth to the speaker and handles on/off, track changes, and recovery after interruptions such as phone calls.
final class MusicEngine {
    private let engine = AVAudioEngine()
    private var synth: MusicSynth?
    private var observers: [NSObjectProtocol] = []
    /// Whether the user wants music playing (switch on and app in the foreground).
    private var wantsPlayback = false

    var track: MusicTrack = .pop {
        didSet { synth?.setTrack(track) }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func setPlaying(_ playing: Bool) {
        wantsPlayback = playing
        if playing { start() } else { stop() }
    }

    private func start() {
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // .playback: still audible with the silent switch on, since background music is a feature the user turned on deliberately.
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if synth == nil { buildGraph() }
            try engine.start()
            #if DEBUG
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self else { return }
                print("[music] running=\(self.engine.isRunning) track=\(self.track) rendered=\(self.synth?.renderedFrames ?? 0) frames in 2 s")
            }
            #endif
        } catch {
            print("[music] failed to start playback: \(error.localizedDescription)")
        }
    }

    private func stop() {
        guard engine.isRunning else { return }
        engine.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func buildGraph() {
        let hardwareRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let sampleRate = hardwareRate > 0 ? hardwareRate : 48000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        let synth = MusicSynth(sampleRate: sampleRate, track: track)
        self.synth = synth

        // Converts the system's "when this audio will play" into seconds, on the same clock as the CACurrentMediaTime used by the visuals.
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let secondsPerTick = Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000

        let source = AVAudioSourceNode(format: format) { _, timestamp, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let left = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let right = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) ?? left : left
            synth.render(left: left, right: right, frames: Int(frameCount),
                         hostTime: Double(timestamp.pointee.mHostTime) * secondsPerTick)
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)

        // Restart after an interruption (phone call, alarm, etc.) ends, or after an audio route change (headphones plugged or unplugged).
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            if self.wantsPlayback { self.start() }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.wantsPlayback else { return }
            self.start()
        })
    }
}

extension HoloPreset {
    /// Which track goes with each scene.
    var musicTrack: MusicTrack {
        switch self {
        case .dancer: .pop
        case .aquarium: .ocean
        case .snow: .musicBox
        case .fireworks: .festival
        case .balls: .bounce
        case .solar, .planet, .imported: .space
        case .dna, .gyro, .robot: .electro
        }
    }
}

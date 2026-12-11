import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var model = HoloModel()
    @State private var isImporting = false
    @State private var showCalibration = false
    /// Interface language chosen within the app; an empty string means follow the system.
    @AppStorage("appLanguage") private var languageCode = ""
    @AppStorage("musicEnabled") private var musicEnabled = true
    @State private var music = MusicEngine()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .topLeading) {
            HoloContainer(
                model: model,
                preset: model.preset,
                stance: model.stance,
                importedURL: model.importedModelURL,
                showGrid: model.showGrid,
                autoSway: model.autoSway,
                mirrorX: model.mirrorX,
                distanceScale: model.distanceScale,
                isActive: scenePhase == .active
            )
            .ignoresSafeArea()

            if model.showHUD {
                hud
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.showHUD)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        // UI text looks up its translations in this language; switching takes effect immediately.
        .environment(\.locale, languageCode.isEmpty ? .current : Locale(identifier: languageCode))
        .onAppear {
            if FileManager.default.fileExists(atPath: HoloModel.importedModelLocation.path) {
                model.importedModelURL = HoloModel.importedModelLocation
            }
            updateMusic()
        }
        .onChange(of: model.preset) { updateMusic() }
        .onChange(of: musicEnabled) { updateMusic() }
        .onChange(of: scenePhase) { updateMusic() }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.usdz]) { result in
            importModel(result)
        }
        .alert("导入失败", isPresented: Binding(get: { model.importError != nil }, set: { if !$0 { model.importError = nil } })) {
            Button("好") { model.importError = nil }
        } message: {
            Text(verbatim: model.importError ?? "")
        }
    }

    // MARK: Control panel

    private var hud: some View {
        VStack(alignment: .leading, spacing: 10) {
            statusRow
            sceneChips

            HStack(spacing: 8) {
                Picker("摆放", selection: $model.stancePreference) {
                    ForEach(StancePreference.allCases) { stance in
                        Text(stance.title).tag(stance)
                    }
                }
                .pickerStyle(.segmented)
                if model.stancePreference == .table {
                    Toggle("地板换边", isOn: $model.flipFloor)
                        .toggleStyle(.button)
                }
            }

            HStack(spacing: 8) {
                Toggle("网格", isOn: $model.showGrid)
                Toggle("自动摆动", isOn: $model.autoSway)
                    .disabled(model.tracking == .tracking)
                Toggle(isOn: $musicEnabled) {
                    Image(systemName: musicEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .accessibilityLabel(Text("音乐"))
                }
                Spacer(minLength: 0)
                Button("导入 USDZ…") { isImporting = true }
                languageMenu
            }
            .toggleStyle(.button)
            .buttonStyle(.bordered)

            DisclosureGroup("追踪校准", isExpanded: $showCalibration) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("左右方向反了就打开", isOn: $model.mirrorX)
                    HStack {
                        Text("距离系数")
                        Text(verbatim: model.distanceScale.formatted(.number.precision(.fractionLength(2))))
                            .monospacedDigit()
                        Slider(value: $model.distanceScale, in: 0.6...1.6)
                    }
                }
                .padding(.top, 6)
            }

            Text("点一下画面可隐藏此面板；没有眼部追踪时，拖动改变视角，双击复位。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .font(.footnote)
        .padding(12)
        .frame(maxWidth: 420)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            Label {
                if let degrees = model.hingeDegrees {
                    Text(verbatim: "\(Int(degrees.rounded()))°")
                } else {
                    Text("无铰链")
                }
            } icon: {
                Image(systemName: "angle")
            }
            Label(modeTitle, systemImage: "rectangle.split.1x2")
            Label(model.tracking.label, systemImage: model.tracking == .tracking ? "eye.fill" : "eye.slash")
                .foregroundStyle(model.tracking == .tracking ? .green : .secondary)
            if let distance = model.eyeDistanceCm, model.tracking == .tracking {
                Text(verbatim: "\(Int(distance)) cm")
            }
        }
        .labelStyle(.titleAndIcon)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    /// Scene picker: a row of icon buttons that scrolls horizontally.
    private var sceneChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(HoloPreset.allCases) { preset in
                        Button {
                            select(preset)
                        } label: {
                            Label(preset.title, systemImage: preset.symbol)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(preset == model.preset ? Color.accentColor.opacity(0.45) : Color.white.opacity(0.1),
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(preset == model.preset ? .isSelected : [])
                        .id(preset)
                    }
                }
            }
            // Make sure the currently selected scene is within the visible area.
            .onAppear { proxy.scrollTo(model.preset, anchor: .center) }
            .onChange(of: model.preset) { _, preset in
                withAnimation { proxy.scrollTo(preset, anchor: .center) }
            }
        }
        .accessibilityLabel(Text("展示内容"))
    }

    private var languageMenu: some View {
        Menu {
            Picker("语言", selection: $languageCode) {
                Text("跟随系统").tag("")
                ForEach(AppLanguage.allCases) { language in
                    Text(verbatim: language.nativeName).tag(language.rawValue)
                }
            }
        } label: {
            Image(systemName: "globe")
                .accessibilityLabel(Text("语言"))
        }
    }

    private var modeTitle: LocalizedStringKey {
        switch model.layoutMode {
        case .table: "平放"
        case .handheld: "手持"
        case .flat: "单屏"
        }
    }

    /// The music changes track with the scene; it stops when the toggle is off or the app is not in the foreground.
    private func updateMusic() {
        music.track = model.preset.musicTrack
        music.setPlaying(musicEnabled && scenePhase == .active)
    }

    /// If "Import" is selected but there is no model yet, present the file picker instead.
    private func select(_ preset: HoloPreset) {
        if preset == .imported, model.importedModelURL == nil {
            isImporting = true
        } else {
            model.preset = preset
        }
    }

    // MARK: Import

    private func importModel(_ result: Result<URL, Error>) {
        do {
            let source = try result.get()
            let accessing = source.startAccessingSecurityScopedResource()
            defer { if accessing { source.stopAccessingSecurityScopedResource() } }

            // Copy it into the sandbox so it is still available on the next launch.
            let destination = HoloModel.importedModelLocation
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: source, to: destination)
            // Clear before assigning, so that a different file at the same path is still reloaded.
            model.importedModelURL = nil
            DispatchQueue.main.async {
                model.importedModelURL = destination
                model.preset = .imported
            }
        } catch {
            model.importError = error.localizedDescription
        }
    }
}

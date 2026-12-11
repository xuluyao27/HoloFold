import Foundation
import Observation
import SwiftUI

// All UI text uses Simplified Chinese as the key; translations are in Localizable.xcstrings.

/// The selectable showcase content.
enum HoloPreset: String, CaseIterable, Identifiable {
    case dancer, aquarium, snow, fireworks, balls, solar, dna, planet, gyro, robot, imported

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .dancer: "舞者"
        case .aquarium: "水族箱"
        case .snow: "雪景"
        case .fireworks: "烟花"
        case .balls: "弹跳球"
        case .solar: "太阳系"
        case .dna: "DNA"
        case .planet: "星球"
        case .gyro: "陀螺仪"
        case .robot: "机器人"
        case .imported: "导入"
        }
    }

    /// SF Symbols icon name.
    var symbol: String {
        switch self {
        case .dancer: "figure.dance"
        case .aquarium: "fish"
        case .snow: "snowflake"
        case .fireworks: "fireworks"
        case .balls: "basketball"
        case .solar: "sun.max"
        case .dna: "atom"
        case .planet: "moon.stars"
        case .gyro: "gyroscope"
        case .robot: "cpu"
        case .imported: "square.and.arrow.down"
        }
    }
}

/// Interface languages selectable within the app.
enum AppLanguage: String, CaseIterable, Identifiable {
    case zhHans = "zh-Hans", zhHant = "zh-Hant", en, ja, ko, fr, de, es

    var id: String { rawValue }

    /// Displayed in each language's own spelling; does not change with the interface language.
    var nativeName: String {
        switch self {
        case .zhHans: "简体中文"
        case .zhHant: "繁體中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }
}

/// The stance chosen by the user.
enum StancePreference: String, CaseIterable, Identifiable {
    case auto, table, handheld

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .auto: "自动"
        case .table: "平放"
        case .handheld: "手持"
        }
    }
}

/// Eye-tracking status, shown in the UI.
enum TrackingState: Equatable {
    case unavailable      // No front camera available (e.g. the simulator)
    case unauthorized     // The user denied camera permission
    case searching        // The camera is running, but no face was found
    case tracking         // Tracking

    var label: LocalizedStringKey {
        switch self {
        case .unavailable: "手动视角"
        case .unauthorized: "相机未授权"
        case .searching: "寻找人脸…"
        case .tracking: "眼部追踪中"
        }
    }
}

/// State shared by the UI and the renderer. Read and written only on the main thread.
@Observable
final class HoloModel {
    // Device state (written by HoloView)
    var hingeDegrees: Double?
    var layoutMode: HoloLayout.Mode = .flat
    var tracking: TrackingState = .unavailable
    var eyeDistanceCm: Double?

    // User settings
    var preset: HoloPreset = .dancer
    var stancePreference: StancePreference = .auto
    /// In table stance, move the floor to the other half of the screen.
    var flipFloor = false
    var showGrid = true
    /// Slowly sway the viewpoint when there is no eye tracking, to make the 3D effect easier to see.
    var autoSway = true
    /// Turn on when the camera image's left/right direction is the opposite of what is expected.
    var mirrorX = false
    /// Calibration factor for the eye-distance estimate.
    var distanceScale: Double = 1.0
    var showHUD = true

    /// Location of the imported USDZ model in the sandbox.
    var importedModelURL: URL?
    var importError: String?

    init() {
        #if DEBUG
        // Launch arguments for debugging, e.g.: -preset snow -hideHUD YES -stance handheld
        let defaults = UserDefaults.standard
        if let preset = defaults.string(forKey: "preset").flatMap(HoloPreset.init(rawValue:)) { self.preset = preset }
        if let stance = defaults.string(forKey: "stance").flatMap(StancePreference.init(rawValue:)) { stancePreference = stance }
        if defaults.bool(forKey: "hideHUD") { showHUD = false }
        #endif
    }

    /// The stance passed to the layout computation; nil means decide automatically from the fold orientation.
    var stance: HoloLayout.Stance? {
        switch stancePreference {
        case .auto: nil
        case .table: .table(floorFirst: flipFloor)
        case .handheld: .handheld
        }
    }

    static var importedModelLocation: URL {
        URL.documentsDirectory.appendingPathComponent("imported.usdz")
    }
}

import XCTest
@testable import HoloFold

final class ModelTests: XCTestCase {
    func testEveryInAppLanguageShipsInTheBundle() {
        let shipped = Set(Bundle.main.localizations)
        for language in AppLanguage.allCases {
            XCTAssertTrue(shipped.contains(language.rawValue), "\(language.rawValue) is missing from the app bundle")
            XCTAssertFalse(language.nativeName.isEmpty)
        }
    }

    func testSceneNamesAreTranslated() throws {
        // "舞者" (dancer) is a source-language key; English must not fall back to it.
        let path = try XCTUnwrap(Bundle.main.path(forResource: "en", ofType: "lproj"))
        let english = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(english.localizedString(forKey: "舞者", value: nil, table: nil), "Dancer")
    }

    func testPresetsHaveUniqueSymbols() {
        let symbols = HoloPreset.allCases.map(\.symbol)
        XCTAssertEqual(Set(symbols).count, symbols.count)
    }

    func testStancePreferenceMapsToLayoutStance() {
        let model = HoloModel()
        model.stancePreference = .auto
        XCTAssertNil(model.stance)
        model.stancePreference = .table
        model.flipFloor = true
        XCTAssertEqual(model.stance, .table(floorFirst: true))
        model.stancePreference = .handheld
        XCTAssertEqual(model.stance, .handheld)
    }
}

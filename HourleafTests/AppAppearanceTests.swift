import Foundation
import SwiftUI
import XCTest
@testable import Hourleaf

final class AppAppearanceTests: XCTestCase {
    func testStoredValuesResolveToExpectedAppearance() {
        XCTAssertEqual(AppAppearance(storedValue: "system"), .system)
        XCTAssertEqual(AppAppearance(storedValue: "light"), .light)
        XCTAssertEqual(AppAppearance(storedValue: "dark"), .dark)
        XCTAssertEqual(AppAppearance(storedValue: "unexpected"), .system)
    }

    func testAppearanceMapsToPreferredColorScheme() {
        XCTAssertNil(AppAppearance.system.colorScheme)
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        XCTAssertEqual(AppAppearance.dark.colorScheme, .dark)
    }

    func testAppearanceCopyExistsInEverySupportedLanguage() throws {
        let expected: [String: [String: String]] = [
            "es": [
                "settings.appearance.title": "Aspecto",
                "settings.appearance.mode": "Tema",
                "settings.appearance.system": "Según el sistema",
                "settings.appearance.light": "Claro",
                "settings.appearance.dark": "Oscuro"
            ],
            "de": [
                "settings.appearance.title": "Erscheinungsbild",
                "settings.appearance.mode": "Design",
                "settings.appearance.system": "Wie im System",
                "settings.appearance.light": "Hell",
                "settings.appearance.dark": "Dunkel"
            ],
            "fr": [
                "settings.appearance.title": "Apparence",
                "settings.appearance.mode": "Thème",
                "settings.appearance.system": "Selon le système",
                "settings.appearance.light": "Clair",
                "settings.appearance.dark": "Sombre"
            ],
            "pt-BR": [
                "settings.appearance.title": "Aparência",
                "settings.appearance.mode": "Tema",
                "settings.appearance.system": "Seguir o sistema",
                "settings.appearance.light": "Claro",
                "settings.appearance.dark": "Escuro"
            ],
            "ko": [
                "settings.appearance.title": "화면 모드",
                "settings.appearance.mode": "테마",
                "settings.appearance.system": "시스템 설정에 맞춤",
                "settings.appearance.light": "라이트",
                "settings.appearance.dark": "다크"
            ],
            "ja": [
                "settings.appearance.title": "外観",
                "settings.appearance.mode": "テーマ",
                "settings.appearance.system": "システムに合わせる",
                "settings.appearance.light": "ライト",
                "settings.appearance.dark": "ダーク"
            ],
            "en": [
                "settings.appearance.title": "Appearance",
                "settings.appearance.mode": "Theme",
                "settings.appearance.system": "Match system",
                "settings.appearance.light": "Light",
                "settings.appearance.dark": "Dark"
            ],
            "ru": [
                "settings.appearance.title": "Оформление",
                "settings.appearance.mode": "Тема",
                "settings.appearance.system": "Как в системе",
                "settings.appearance.light": "Светлая",
                "settings.appearance.dark": "Тёмная"
            ],
            "uk": [
                "settings.appearance.title": "Вигляд",
                "settings.appearance.mode": "Тема",
                "settings.appearance.system": "Як у системі",
                "settings.appearance.light": "Світла",
                "settings.appearance.dark": "Темна"
            ]
        ]

        for (language, expectedValues) in expected {
            let url = repositoryRoot
                .appendingPathComponent("Hourleaf/\(language).lproj/Localizable.strings")
            let data = try Data(contentsOf: url)
            let values = try XCTUnwrap(
                PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
            )
            for (key, expectedValue) in expectedValues {
                XCTAssertEqual(values[key], expectedValue, "Unexpected \(language) value for \(key)")
            }
        }
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

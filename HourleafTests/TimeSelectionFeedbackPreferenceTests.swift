import Foundation
import XCTest
@testable import Hourleaf

final class TimeSelectionFeedbackPreferenceTests: XCTestCase {
    func testPreferenceDefaultsToEnabledAndPreservesExplicitValue() throws {
        let suiteName = "TimeSelectionFeedbackPreferenceTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertTrue(TimeSelectionFeedbackPreference.storedValue(in: defaults))

        defaults.set(false, forKey: TimeSelectionFeedbackPreference.storageKey)
        XCTAssertFalse(TimeSelectionFeedbackPreference.storedValue(in: defaults))

        defaults.set(true, forKey: TimeSelectionFeedbackPreference.storageKey)
        XCTAssertTrue(TimeSelectionFeedbackPreference.storedValue(in: defaults))
    }

    func testFeedbackRequiresChangedManualSelectionWhileEnabled() {
        XCTAssertTrue(
            TimeSelectionFeedbackPreference.shouldRequestFeedback(
                for: .userInteraction,
                isEnabled: true,
                previousValue: 1,
                selectedValue: 2
            )
        )
        XCTAssertFalse(
            TimeSelectionFeedbackPreference.shouldRequestFeedback(
                for: .userInteraction,
                isEnabled: false,
                previousValue: 1,
                selectedValue: 2
            )
        )
        XCTAssertFalse(
            TimeSelectionFeedbackPreference.shouldRequestFeedback(
                for: .userInteraction,
                isEnabled: true,
                previousValue: 1,
                selectedValue: 1
            )
        )
        XCTAssertFalse(
            TimeSelectionFeedbackPreference.shouldRequestFeedback(
                for: .externalUpdate,
                isEnabled: true,
                previousValue: 1,
                selectedValue: 2
            )
        )
    }

    func testSettingsCopyExistsInEverySupportedLanguage() throws {
        let expected: [String: [String: String]] = [
            "es": [
                "settings.time_selection_feedback": "Vibración suave",
                "settings.time_selection_feedback_help":
                    "Un toque suave al elegir horas, minutos o cursos bíblicos."
            ],
            "de": [
                "settings.time_selection_feedback": "Leichte Vibration",
                "settings.time_selection_feedback_help":
                    "Ein leichtes Tippen beim Auswählen von Stunden, Minuten oder Bibelstudien."
            ],
            "fr": [
                "settings.time_selection_feedback": "Vibration légère",
                "settings.time_selection_feedback_help":
                    "Une légère vibration quand vous choisissez les heures, les minutes ou le nombre de cours bibliques."
            ],
            "pt-BR": [
                "settings.time_selection_feedback": "Vibração leve",
                "settings.time_selection_feedback_help":
                    "Uma leve vibração ao escolher horas, minutos ou estudos bíblicos."
            ],
            "ko": [
                "settings.time_selection_feedback": "약한 진동",
                "settings.time_selection_feedback_help":
                    "시간, 분 또는 성서 연구 수를 선택할 때 가볍게 진동합니다."
            ],
            "ja": [
                "settings.time_selection_feedback": "軽い振動",
                "settings.time_selection_feedback_help":
                    "時間、分、聖書レッスンの件数を選ぶと軽く振動します。"
            ],
            "en": [
                "settings.time_selection_feedback": "Light vibration",
                "settings.time_selection_feedback_help":
                    "A light tap when you choose hours, minutes, or Bible studies."
            ],
            "ru": [
                "settings.time_selection_feedback": "Лёгкая вибрация",
                "settings.time_selection_feedback_help":
                    "Лёгкий отклик при выборе часов, минут или числа изучений Библии."
            ],
            "uk": [
                "settings.time_selection_feedback": "Легка вібрація",
                "settings.time_selection_feedback_help":
                    "Легкий відгук під час вибору годин, хвилин або кількості вивчень Біблії."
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

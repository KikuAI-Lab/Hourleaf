import Foundation
import XCTest
@testable import Hourleaf

final class ServiceYearAndFormatterTests: XCTestCase {
    func testCalendarOrderingPreservesCanonicalKeyOrderAcrossBoundaries() {
        let days = [
            LocalDay(year: 2026, month: 1, day: 1),
            LocalDay(year: 2025, month: 12, day: 31),
            LocalDay(year: 2026, month: 11, day: 1),
            LocalDay(year: 2026, month: 2, day: 9),
            LocalDay(year: 2026, month: 2, day: 10),
            LocalDay(year: 1, month: 1, day: 1),
            LocalDay(year: 9999, month: 12, day: 31)
        ]
        XCTAssertEqual(days.sorted(), days.sorted { $0.key < $1.key })
        let months = days.map(\.monthKey)
        XCTAssertEqual(months.sorted(), months.sorted { $0.key < $1.key })
    }

    func testServiceYearCountsDatedServiceAndExcludesCredit() {
        let entries = [
            TimeEntry(kind: .service, day: LocalDay(year: 2025, month: 9, day: 1), minutes: 100),
            TimeEntry(kind: .service, day: LocalDay(year: 2026, month: 8, day: 31), minutes: 200),
            TimeEntry(kind: .credit, day: LocalDay(year: 2026, month: 5, day: 1), minutes: 9_000),
            TimeEntry(kind: .service, day: LocalDay(year: 2026, month: 9, day: 1), minutes: 400)
        ]

        let result = ServiceYearCalculator.progressMinutes(
            entries: entries,
            containing: LocalDay(year: 2026, month: 8, day: 1),
            baselineMinutes: 60
        )

        XCTAssertEqual(result, 360)
    }

    func testServiceYearProgressCanExceedGoal() {
        let baseline = 650 * 60 + 15
        let result = ServiceYearCalculator.progressMinutes(
            entries: [],
            containing: LocalDay(year: 2026, month: 8, day: 1),
            baselineMinutes: baseline
        )

        XCTAssertEqual(result, baseline)
        XCTAssertGreaterThan(result, GoalPolicy.regularPioneer.targetMinutes)
    }

    func testReportLanguageCodesAndLegacyCreditLabelsStayStable() {
        let settings = AppSettings(
            reportLanguage: .english,
            creditLabelEnglish: "English label",
            creditLabelRussian: "Русский текст",
            creditLabelUkrainian: "Український текст"
        )
        let existing: [(String, ReportLanguage, String)] = [
            ("en", .english, "English label"),
            ("ru", .russian, "Русский текст"),
            ("uk", .ukrainian, "Український текст")
        ]
        for (raw, language, label) in existing {
            XCTAssertEqual(ReportLanguage(rawValue: raw), language)
            XCTAssertEqual(settings.creditLabel(for: language), label)
            XCTAssertFalse(language.usesStandardCreditLabel)
        }
        XCTAssertNil(ReportLanguage(rawValue: "unknown"))
        XCTAssertEqual(ReportLanguage(rawValue: "pt-BR"), .brazilianPortuguese)
        XCTAssertEqual(ReportLanguage(rawValue: "ko"), .korean)
        XCTAssertNil(ReportLanguage(rawValue: "pt"))
        XCTAssertNil(ReportLanguage(rawValue: "pt-PT"))
        XCTAssertEqual(
            ReportLanguage.allCases.map(\.rawValue),
            [
                "en", "ru", "uk", "ja", "es", "de", "fr", "pt-BR", "ko",
                "it", "nl", "pl", "cs", "sv", "tr", "zh-Hans", "zh-Hant"
            ]
        )
        XCTAssertNil(ReportLanguage(rawValue: "zh"))
        XCTAssertNotEqual(ReportLanguage.simplifiedChinese.localizedName, ReportLanguage.traditionalChinese.localizedName)
    }

    func testExplicitReportLanguagesUseNativeMonthsAndIndependentCreditWording() {
        let report = MonthlyReport(
            month: MonthKey(year: 2026, month: 8),
            rawServiceMinutes: 3_120,
            rawCreditMinutes: 420,
            serviceCarryIn: 0,
            creditCarryIn: 0,
            serviceHours: 52,
            creditHours: 7,
            serviceCarryOut: 0,
            creditCarryOut: 0,
            bibleStudyCount: 1
        )
        let samples: [(ReportLanguage, String)] = [
            (.japanese, "2026年8月\n奉仕時間: 52\nクレジット時間: 7\n聖書レッスン: 1"),
            (.spanish, "Agosto de 2026\nHoras: 52\nHoras de crédito: 7\nCursos bíblicos: 1"),
            (.german, "August 2026\nStunden: 52\nZeitgutschrift: 7\nBibelstudien: 1"),
            (.french, "Août 2026\nHeures: 52\nHeures de crédit: 7\nCours bibliques: 1"),
            (.brazilianPortuguese, "Agosto de 2026\nHoras: 52\nHoras de crédito: 7\nEstudos bíblicos: 1"),
            (.korean, "2026년 8월\n봉사 시간: 52\n인정 시간: 7\n성서 연구: 1"),
            (.italian, "Agosto 2026\nOre di servizio: 52\nOre accreditate: 7\nStudi biblici: 1"),
            (.dutch, "Augustus 2026\nVelddiensturen: 52\nToegekende uren: 7\nBijbelstudies: 1"),
            (.polish, "Sierpień 2026\nGodziny służby: 52\nZaliczone godziny: 7\nStudia biblijne: 1"),
            (.czech, "Srpen 2026\nHodiny služby: 52\nHodiny k zápočtu: 7\nBiblická studia: 1"),
            (.swedish, "Augusti 2026\nTjänstetimmar: 52\nTillgodoräknad tid: 7\nBibelstudier: 1"),
            (.turkish, "Ağustos 2026\nTarla hizmeti saatleri: 52\nAyrıca sayılan süre: 7\nKutsal Kitap tetkikleri: 1"),
            (.simplifiedChinese, "2026年8月\n传道时数：52\n另计时数：7\n圣经课程：1"),
            (.traditionalChinese, "2026年8月\n傳道時數：52\n另計時數：7\n聖經課程：1")
        ]
        for (language, output) in samples {
            let settings = AppSettings(reportLanguage: language, creditLabelEnglish: "My credit wording")
            XCTAssertEqual(ReportLanguage(rawValue: language.rawValue), language)
            XCTAssertFalse(language.localizedName.isEmpty)
            XCTAssertNotEqual(language.localizedName, language.rawValue)
            XCTAssertTrue(language.usesStandardCreditLabel)
            XCTAssertEqual(ReportFormatter.format(report, settings: settings), output)
            XCTAssertEqual(settings.creditLabelEnglish, "My credit wording")
        }
    }

    func testReportFormatterSupportsAllLanguagesAndOmitsZeroCredit() {
        let report = MonthlyReport(
            month: MonthKey(year: 2026, month: 7),
            rawServiceMinutes: 3_120,
            rawCreditMinutes: 0,
            serviceCarryIn: 0,
            creditCarryIn: 0,
            serviceHours: 52,
            creditHours: 0,
            serviceCarryOut: 0,
            creditCarryOut: 0
        )
        var settings = AppSettings()

        settings.reportLanguage = .russian
        XCTAssertEqual(ReportFormatter.format(report, settings: settings), "Июль 2026\nЧасы: 52")

        settings.reportLanguage = .ukrainian
        XCTAssertEqual(ReportFormatter.format(report, settings: settings), "Липень 2026\nГодини: 52")

        settings.reportLanguage = .english
        XCTAssertEqual(ReportFormatter.format(report, settings: settings), "July 2026\nHours: 52")
    }

    func testReportFormatterUsesCustomCreditLabel() {
        let report = MonthlyReport(
            month: MonthKey(year: 2026, month: 7),
            rawServiceMinutes: 3_120,
            rawCreditMinutes: 420,
            serviceCarryIn: 0,
            creditCarryIn: 0,
            serviceHours: 52,
            creditHours: 7,
            serviceCarryOut: 0,
            creditCarryOut: 0
        )
        var settings = AppSettings()
        settings.reportLanguage = .ukrainian
        settings.creditLabelUkrainian = "Бетель"

        XCTAssertEqual(
            ReportFormatter.format(report, settings: settings),
            "Липень 2026\nГодини: 52\nБетель: 7"
        )
    }

    func testReportFormatterIncludesDistinctBibleStudiesInAllLanguages() {
        let report = MonthlyReport(
            month: MonthKey(year: 2026, month: 8),
            rawServiceMinutes: 3_120,
            rawCreditMinutes: 420,
            serviceCarryIn: 0,
            creditCarryIn: 0,
            serviceHours: 52,
            creditHours: 7,
            serviceCarryOut: 0,
            creditCarryOut: 0,
            bibleStudyCount: 1
        )
        var settings = AppSettings()

        settings.reportLanguage = .russian
        XCTAssertEqual(
            ReportFormatter.format(report, settings: settings),
            "Август 2026\nЧасы: 52\nКредит часов: 7\nИзучения Библии: 1"
        )

        settings.reportLanguage = .ukrainian
        XCTAssertEqual(
            ReportFormatter.format(report, settings: settings),
            "Серпень 2026\nГодини: 52\nКредит годин: 7\nВивчення Біблії: 1"
        )

        settings.reportLanguage = .english
        XCTAssertEqual(
            ReportFormatter.format(report, settings: settings),
            "August 2026\nHours: 52\nCredit hours: 7\nBible studies: 1"
        )
    }

    func testVersionedContractFixturesMatchServiceYearAndFormatterBehavior() throws {
        let fixture = try loadContractFixture()

        XCTAssertEqual(fixture.contract, "hourleaf-report-service-year")
        XCTAssertEqual(fixture.schemaVersion, 1)
        XCTAssertEqual(
            fixture.serviceYearCases.map(\.id),
            [
                "service-year-excludes-credit",
                "service-year-exceeds-goal-without-capping"
            ]
        )

        for fixtureCase in fixture.serviceYearCases {
            let result = ServiceYearCalculator.progressMinutes(
                entries: try fixtureCase.entries.map { entry in
                    TimeEntry(
                        kind: try XCTUnwrap(EntryKind(rawValue: entry.kind)),
                        day: try XCTUnwrap(LocalDay(key: entry.day)),
                        minutes: entry.minutes
                    )
                },
                containing: try XCTUnwrap(LocalDay(key: fixtureCase.serviceYearContainingDate)),
                baselineMinutes: fixtureCase.baselineMinutes
            )

            XCTAssertEqual(result, fixtureCase.expectedProgressMinutes, fixtureCase.id)
            XCTAssertEqual(GoalPolicy.regularPioneer.targetMinutes, fixtureCase.goalTargetMinutes)
            XCTAssertEqual(
                result > fixtureCase.goalTargetMinutes,
                fixtureCase.expectedGoalExceeded,
                fixtureCase.id
            )
        }

        XCTAssertEqual(
            fixture.formatterCases.map(\.id),
            [
                "formatter-en-zero-credit",
                "formatter-ru-zero-credit",
                "formatter-uk-zero-credit",
                "formatter-en-credit-and-bible-study"
            ]
        )

        for fixtureCase in fixture.formatterCases {
            var settings = AppSettings()
            settings.reportLanguage = try XCTUnwrap(ReportLanguage(rawValue: fixtureCase.language))
            let report = MonthlyReport(
                month: try XCTUnwrap(MonthKey(key: fixtureCase.month)),
                rawServiceMinutes: 0,
                rawCreditMinutes: 0,
                serviceCarryIn: 0,
                creditCarryIn: 0,
                serviceHours: fixtureCase.serviceHours,
                creditHours: fixtureCase.creditHours,
                serviceCarryOut: 0,
                creditCarryOut: 0,
                bibleStudyCount: fixtureCase.bibleStudyCount
            )

            XCTAssertEqual(ReportFormatter.format(report, settings: settings), fixtureCase.expected, fixtureCase.id)
        }
    }

    private func loadContractFixture() throws -> ServiceYearFormatterContractFixture {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(
            contentsOf: repositoryRoot.appendingPathComponent(
                "Contracts/report-service-year-fixtures-v1.json"
            )
        )
        return try JSONDecoder().decode(ServiceYearFormatterContractFixture.self, from: data)
    }

    private struct ServiceYearFormatterContractFixture: Decodable {
        let contract: String
        let schemaVersion: Int
        let monthlyReportCases: [IgnoredContractCase]
        let serviceYearCases: [ServiceYearCase]
        let formatterCases: [FormatterCase]
    }

    private struct IgnoredContractCase: Decodable {}

    private struct ServiceYearCase: Decodable {
        let id: String
        let serviceYearContainingDate: String
        let baselineMinutes: Int
        let entries: [Entry]
        let expectedProgressMinutes: Int
        let goalTargetMinutes: Int
        let expectedGoalExceeded: Bool

        struct Entry: Decodable {
            let kind: String
            let day: String
            let minutes: Int
        }
    }

    private struct FormatterCase: Decodable {
        let id: String
        let month: String
        let language: String
        let serviceHours: Int
        let creditHours: Int
        let bibleStudyCount: Int
        let expected: String
    }
}

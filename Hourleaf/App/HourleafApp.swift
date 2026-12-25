import AppIntents
import Foundation
import SwiftUI

@main
@MainActor
struct HourleafApp: App {
    @StateObject private var launcher: HourleafAppLauncher
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.system.rawValue

    init() {
        self.init(
            arguments: ProcessInfo.processInfo.arguments,
            appIntentDependencyManager: .shared
        )
    }

    /// Build the launcher eagerly inside `App.init()`. App Intents may start
    /// the process in the background without ever evaluating `body`, while a
    /// StateObject's wrapped-value expression is otherwise allowed to remain
    /// lazy. Apple requires App Intent dependencies to be registered as early
    /// as possible during launch.
    init(
        arguments: [String],
        appIntentDependencyManager: AppDependencyManager = .shared
    ) {
        let launcher = HourleafAppLauncher(
            arguments: arguments,
            appIntentDependencyManager: appIntentDependencyManager
        )
        _launcher = StateObject(wrappedValue: launcher)
    }

    var body: some Scene {
        WindowGroup {
            HourleafLaunchView(launcher: launcher)
                .preferredColorScheme(AppAppearance(storedValue: appearanceRawValue).colorScheme)
        }
    }
}

@MainActor
private struct HourleafLaunchView: View {
    @ObservedObject var launcher: HourleafAppLauncher

    var body: some View {
        Group {
            switch launcher.state {
            case .bootstrapping:
                ProgressView("startup.loading")
                    .controlSize(.large)
                    .accessibilityIdentifier("restoreBootstrapIndicator")
            case .blocked:
                ContentUnavailableView {
                    Label("startup.recovery.title", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("startup.recovery.message")
                }
                .accessibilityIdentifier("restoreBootstrapBlocked")
            case let .ready(session):
                RootView(dataManagementActions: session.dataManagementActions)
                    .environmentObject(session.model)
                    .environmentObject(session.router)
            }
        }
        .task { await launcher.startIfNeeded() }
        .onOpenURL { url in
            launcher.handleOpenURL(url)
        }
    }
}

@MainActor
final class HourleafAppLauncher: ObservableObject {
    enum State {
        case bootstrapping
        case ready(HourleafAppSession)
        case blocked
    }

    private struct PendingRecovery {
        let journalStore: RestoreJournalStoreV1
        let router: AppRouter
        let reminderScheduler: any ReminderScheduling
    }

    @Published private(set) var state: State = .bootstrapping

    private let arguments: [String]
    private let isUITesting: Bool
    private let usesTestStore: Bool
    private let clock: @Sendable () -> Date
    private let appIntentDependencyManager: AppDependencyManager
    private var pendingRecovery: PendingRecovery?
    private var pendingQuickEntryRoute = false
    private var didStart = false

    init(
        arguments: [String],
        appIntentDependencyManager: AppDependencyManager = .shared
    ) {
        let uiTesting = arguments.contains("-uiTesting")
        if uiTesting, arguments.contains("-resetTimeSelectionFeedbackUITest") {
            UserDefaults.standard.removeObject(
                forKey: TimeSelectionFeedbackPreference.storageKey
            )
        }
        let fixedTestNow = Self.fixedTestNow(in: arguments, isUITesting: uiTesting)
        let fixedClock = fixedTestNow.map(FixedUITestClock.init)
        let clock: @Sendable () -> Date = if let fixedClock {
            { fixedClock.now() }
        } else {
            { .now }
        }

        self.arguments = arguments
        isUITesting = uiTesting
        usesTestStore = uiTesting || arguments.contains("-freshInstallUITest")
        self.clock = clock
        self.appIntentDependencyManager = appIntentDependencyManager

        if usesTestStore {
            let router = AppRouter()
            let scheduler = UITestReminderScheduler(arguments: arguments)
            let persistence = PersistenceController(inMemory: true, cloudSyncEnabled: false)
            let repository = CoreDataLedgerRepository(persistence: persistence, clock: clock)
            let journalStore = RestoreJournalStoreV1(
                rootDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(
                    "Hourleaf-UITest-Restore-\(UUID().uuidString)",
                    isDirectory: true
                )
            )
            state = .ready(makeSession(
                runtime: RestoreReadyRuntime(persistence: persistence, repository: repository),
                journalStore: journalStore,
                router: router,
                reminderScheduler: scheduler
            ))
            return
        }

        let router = AppRouter()
        let scheduler = ReminderScheduler.shared
        // Notification routing touches no ledger data and must be installed in
        // time to retain a cold-launch destination while recovery is checked.
        scheduler.configure(router: router)

        do {
            let root = try RestoreJournalStoreV1.defaultRecoveryRoot()
            let journalStore = RestoreJournalStoreV1(rootDirectory: root)
            switch try journalStore.inspectBeforeStoreLoad() {
            case .idle:
                try journalStore.cleanupCompletedTransactions()
                guard case .idle = try journalStore.inspectBeforeStoreLoad() else {
                    state = .blocked
                    return
                }
                let runtime = Self.makeLocalRuntime()
                state = .ready(makeSession(
                    runtime: runtime,
                    journalStore: journalStore,
                    router: router,
                    reminderScheduler: scheduler
                ))
            case .recover:
                pendingRecovery = PendingRecovery(
                    journalStore: journalStore,
                    router: router,
                    reminderScheduler: scheduler
                )
            case .critical:
                state = .blocked
            }
        } catch {
            state = .blocked
        }
    }

    private static func fixedTestNow(in arguments: [String], isUITesting: Bool) -> Date? {
        guard
            isUITesting,
            let flagIndex = arguments.firstIndex(of: "-hourleafTestNow"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }

        return ISO8601DateFormatter().date(from: arguments[flagIndex + 1])
    }

    func startIfNeeded() async {
        guard !didStart else { return }
        didStart = true

        if case let .ready(session) = state {
            await initialize(session)
            return
        }

        guard let pendingRecovery else { return }
        let result = await HourleafRestoreCoordinator.bootstrap(
            journalStore: pendingRecovery.journalStore,
            reminderScheduler: pendingRecovery.reminderScheduler,
            makeNormalRuntime: Self.makeLocalRuntime,
            makeLocalRecoveryRuntime: Self.makeLocalRuntime
        )
        self.pendingRecovery = nil

        switch result {
        case let .ready(runtime):
            let session = makeSession(
                runtime: runtime,
                journalStore: pendingRecovery.journalStore,
                router: pendingRecovery.router,
                reminderScheduler: pendingRecovery.reminderScheduler
            )
            await initialize(session)
            applyPendingQuickEntryRoute(to: session.router)
            state = .ready(session)
        case .blocked:
            state = .blocked
        }
    }

    /// SwiftUI can deliver an external URL while a restore bootstrap is still
    /// running. Keep that exact route in the existing AppRouter when present;
    /// retain a one-bit handoff for the short gap after the pending-recovery
    /// record is consumed and before the ready session is published.
    func handleOpenURL(_ url: URL, bundle: Bundle = .main) {
        guard HourleafQuickEntryURL.matches(url: url, bundle: bundle) else { return }

        switch state {
        case let .ready(session):
            _ = session.router.routeIfQuickEntryURL(url, bundle: bundle)
        case .bootstrapping:
            if let pendingRecovery {
                _ = pendingRecovery.router.routeIfQuickEntryURL(url, bundle: bundle)
            } else {
                pendingQuickEntryRoute = true
            }
        case .blocked:
            break
        }
    }

    private func applyPendingQuickEntryRoute(to router: AppRouter) {
        guard pendingQuickEntryRoute else { return }
        pendingQuickEntryRoute = false
        router.route(to: .quickEntry)
    }

    nonisolated private static func makeLocalRuntime() -> RestoreReadyRuntime {
        let persistence = PersistenceController(cloudSyncEnabled: false)
        return RestoreReadyRuntime(
            persistence: persistence,
            repository: CoreDataLedgerRepository(persistence: persistence)
        )
    }

    private func makeSession(
        runtime: RestoreReadyRuntime,
        journalStore: RestoreJournalStoreV1,
        router: AppRouter,
        reminderScheduler: any ReminderScheduling
    ) -> HourleafAppSession {
        let quickSurfaceSystemReloader = QuickSurfaceSystemReloader.live
        let quickSurfaceHost = QuickSurfaceHostController(
            repository: runtime.repository,
            capability: makeQuickSurfaceCapability(),
            now: clock,
            executionActivity: usesTestStore ? .immediate : .application
        )
        let model = AppModel(
            repository: runtime.repository,
            reminderScheduler: reminderScheduler,
            quickSurfaceHost: quickSurfaceHost,
            quickSurfaceSystemReloader: quickSurfaceSystemReloader,
            now: clock
        )
        let restoreCoordinator = HourleafRestoreCoordinator(
            persistence: runtime.persistence,
            repository: runtime.repository,
            journalStore: journalStore,
            reminderScheduler: reminderScheduler
        )
        let actions = DataManagementActions.live(
            repository: runtime.repository,
            restoreCoordinator: restoreCoordinator,
            appModel: model
        )

        HourleafAppIntentDependencies.register(
            repository: runtime.repository,
            router: router,
            quickSurfaceRefresher: QuickSurfaceIntentProjectionRefresher(
                repository: runtime.repository,
                quickSurfaceHost: quickSurfaceHost,
                systemReloader: quickSurfaceSystemReloader
            ),
            manager: appIntentDependencyManager
        )
        if !usesTestStore {
            let watchReceiver = WatchTimeEntryReceiver(
                repository: runtime.repository,
                router: router,
                quickSurfaceRefresher: QuickSurfaceIntentProjectionRefresher(
                    repository: runtime.repository,
                    quickSurfaceHost: quickSurfaceHost,
                    systemReloader: quickSurfaceSystemReloader
                )
            )
            HourleafPhoneWatchConnectivity.shared.configure { data in
                await watchReceiver.receive(data)
            }
        }
        HourleafShortcuts.updateAppShortcutParameters()

        return HourleafAppSession(
            persistence: runtime.persistence,
            repository: runtime.repository,
            model: model,
            router: router,
            dataManagementActions: actions
        )
    }

    /// UI tests keep their disposable sidecar root. Outside UI testing the
    /// host resolves the real App Group container from the bundle's declared
    /// identifier and fails closed if that configured container is unavailable.
    private func makeQuickSurfaceCapability() -> QuickSurfaceHostCapability {
#if DEBUG
        if isUITesting {
            guard arguments.contains("-quickSurfacesUITest") else {
                return .notExpected
            }
            guard
                let flag = arguments.firstIndex(of: "-quickSurfacesTestID"),
                arguments.indices.contains(flag + 1),
                let identifier = UUID(uuidString: arguments[flag + 1])
            else {
                return .expectedButUnavailable
            }

            let root = FileManager.default.temporaryDirectory.appendingPathComponent(
                "Hourleaf-UITest-QuickSurfaces-\(identifier.uuidString.lowercased())",
                isDirectory: true
            )
            do {
                if arguments.contains("-resetQuickSurfacesUITest"),
                   FileManager.default.fileExists(atPath: root.path) {
                    try FileManager.default.removeItem(at: root)
                }
                try FileManager.default.createDirectory(
                    at: root,
                    withIntermediateDirectories: true,
                    attributes: [
                        .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
                    ]
                )
                // CoreSimulator stores app data on the host file system, where
                // `NSFileProtectionKey` has no readable value. Keep the production
                // store strict while giving this disposable DEBUG-only UI-test
                // root a deterministic protection readback. Backup exclusion and
                // every other store invariant still use the real implementation.
#if targetEnvironment(simulator)
                let attributeIO = QuickSurfaceStateStoreAttributeIO(
                    setProtection: { _ in },
                    readProtection: { _ in QuickSurfaceStateStoreV1.fileProtection }
                )
                return .available(
                    QuickSurfaceStateStoreV1(
                        rootDirectory: root,
                        attributeIO: attributeIO
                    )
                )
#else
                return .available(QuickSurfaceStateStoreV1(rootDirectory: root))
#endif
            } catch {
                return .expectedButUnavailable
            }
        }
#endif

        switch HourleafQuickSurfaceContainer.resolve() {
        case let .available(root):
            return .available(QuickSurfaceStateStoreV1(rootDirectory: root))
        case let .unavailable(reason):
            if reason == .missingIdentifier {
                return .notExpected
            }
            return .expectedButUnavailable
        }
    }

    private func initialize(_ session: HourleafAppSession) async {
        let model = session.model
        if arguments.contains("-coldQuickEntryRouteUITest") {
            model.selectedTab = .history
            session.router.route(to: .quickEntry)
        }

        await model.loadInitialSnapshot(markReady: !isUITesting)
        guard model.startupState != .failed else { return }

        if isUITesting {
            var settings = model.settings
            settings.onboardingComplete = true
            if arguments.contains("-ledgerStartsNextMonthUITest") {
                settings.ledgerStartMonth = model.currentMonth.advanced(by: 1, calendar: .hourleaf)
                await model.saveSettings(settings)
            } else if arguments.contains("-ledgerStartsCurrentMonthUITest") {
                settings.ledgerStartMonth = model.currentMonth
                await model.saveSettings(settings)
            } else if arguments.contains("-seedPaceUITest") {
                settings.ledgerStartMonth = MonthKey(year: 2026, month: 4)
                settings.baselineServiceYearMinutes = 300 * 60
                settings.baselineServiceYearStart = MonthKey(year: 2025, month: 9)
                await model.saveSettings(settings)

                let seedDate = LocalDay(year: 2026, month: 4, day: 1)
                    .date(calendar: .hourleaf)
                _ = await model.addEntry(
                    kind: .service,
                    date: seedDate,
                    hours: 60,
                    minutes: 0,
                    note: nil
                )
                _ = await model.addEntry(
                    kind: .credit,
                    date: seedDate,
                    hours: 50,
                    minutes: 0,
                    note: nil
                )
                _ = await model.addEntry(
                    kind: .credit,
                    date: seedDate,
                    hours: 50,
                    minutes: 0,
                    note: nil
                )
            } else if arguments.contains("-seedPaceAboveGoalUITest") {
                settings.ledgerStartMonth = MonthKey(year: 2025, month: 9)
                settings.baselineServiceYearMinutes = 36_075
                settings.baselineServiceYearStart = MonthKey(year: 2025, month: 9)
                await model.saveSettings(settings)
            } else if arguments.contains("-seedServiceYearUITest") {
                settings.ledgerStartMonth = MonthKey(year: 2025, month: GoalPolicy.regularPioneer.startMonth)
                await model.saveSettings(settings)

                let seedDate = LocalDay(year: 2026, month: 8, day: 15)
                    .date(calendar: .hourleaf)
                _ = await model.addEntry(
                    kind: .service,
                    date: seedDate,
                    hours: 1,
                    minutes: 0,
                    note: nil
                )
                _ = await model.addEntry(
                    kind: .credit,
                    date: seedDate,
                    hours: 7,
                    minutes: 0,
                    note: nil
                )
            } else if arguments.contains("-seedReportCarryUITest") {
                let previous = model.currentMonth.advanced(by: -1, calendar: .hourleaf)
                settings.ledgerStartMonth = previous
                settings.openingServiceCarryMinutes = 20
                settings.openingCreditCarryMinutes = 15
                await model.saveSettings(settings)

                let seedDate = LocalDay(year: previous.year, month: previous.month, day: 15)
                    .date(calendar: .hourleaf)
                _ = await model.addEntry(
                    kind: .service,
                    date: seedDate,
                    hours: 2,
                    minutes: 10,
                    note: nil
                )
                _ = await model.addEntry(
                    kind: .credit,
                    date: seedDate,
                    hours: 0,
                    minutes: 20,
                    note: nil
                )
            } else if arguments.contains("-seedChangedReportUITest") {
                let previous = model.currentMonth.advanced(by: -1, calendar: .hourleaf)
                settings.ledgerStartMonth = previous
                await model.saveSettings(settings)

                let seedDate = LocalDay(year: previous.year, month: previous.month, day: 15)
                    .date(calendar: .hourleaf)
                _ = await model.addEntry(
                    kind: .service,
                    date: seedDate,
                    hours: 1,
                    minutes: 0,
                    note: nil
                )
                let originalDraft = model.reportDraft(for: previous)
                if await model.reviewReport(originalDraft),
                   let originalSnapshot = await model.prepareReport(originalDraft) {
                    _ = await model.markReportSent(originalSnapshot)
                }
                if let record = model.entryRecords.first {
                    _ = await model.updateEntry(
                        record,
                        kind: .service,
                        date: seedDate,
                        hours: 2,
                        minutes: 0,
                        note: nil
                    )
                }
            } else if arguments.contains("-seedUITestData") || arguments.contains("-pastDateUITest") {
                let previous = model.currentMonth.advanced(by: -1, calendar: .hourleaf)
                settings.ledgerStartMonth = previous
                await model.saveSettings(settings)
                if arguments.contains("-seedUITestData") {
                    let seedDate = LocalDay(year: previous.year, month: previous.month, day: 15)
                        .date(calendar: .hourleaf)
                    _ = await model.addEntry(
                        kind: .service,
                        date: seedDate,
                        hours: 52,
                        minutes: 0,
                        note: nil
                    )
                    _ = await model.addEntry(
                        kind: .credit,
                        date: seedDate,
                        hours: 7,
                        minutes: 0,
                        note: nil
                    )
                }
            } else {
                await model.saveSettings(settings)
            }
            // These fixtures add a closed month after the initial empty-store load.
            // Match the selection that a subsequent launch of that ledger would make.
            if arguments.contains("-seedReportCarryUITest")
                || arguments.contains("-seedChangedReportUITest")
                || arguments.contains("-seedUITestData")
                || arguments.contains("-pastDateUITest") {
                model.selectedReportMonth = model.currentMonth.advanced(by: -1, calendar: .hourleaf)
            }
            if arguments.contains("-seedBibleStudyUITest") {
                let previous = model.currentMonth.advanced(by: -1, calendar: .hourleaf)
                _ = await model.updateBibleStudyCount(1, for: previous)
                _ = await model.updateBibleStudyCount(1, for: model.currentMonth)
            }
#if DEBUG
            if arguments.contains("-seedScrollPerformanceUITest") {
                settings.ledgerStartMonth = model.currentMonth.advanced(by: -24, calendar: .hourleaf)
                await model.saveSettings(settings)
                do {
                    for index in 0..<240 {
                        let date = model.currentDate.addingTimeInterval(-Double(index) * 86_400)
                        _ = try await model.repository.apply(EntryMutationCommand(
                            entryID: UUID(),
                            expectedRevision: nil,
                            operation: .create,
                            values: EntryMutationValues(
                                kind: index.isMultiple(of: 3) ? .credit : .service,
                                day: LocalDay(date, calendar: .hourleaf),
                                minutes: index % 120 + 1,
                                note: "Synthetic scroll entry \(index)"
                            ),
                            occurredAt: clock(),
                            source: .appQuickEntry
                        ))
                    }
                    await model.reload()
                } catch {
                    model.errorMessage = error.localizedDescription
                }
            }
            // UI tests use an in-memory Core Data store on every launch while
            // intentionally preserving the disposable quick-surface sidecar.
            // Re-enable the host preference through the real asymmetric flow
            // so a running session remains visible after process relaunch.
            if arguments.contains("-quickSurfacesUITestTimerVisible"),
               arguments.contains("-quickSurfacesUITest"),
               !model.quickSurfacePreferences.timerVisible {
                await model.updateQuickSurfaceTimerVisibility(true)
            }
#endif
            if arguments.contains("-enablePlanningUITest") {
                await model.updatePlanningVisibility(true)
            }
            if arguments.contains("-notificationNothingUITest") {
                let deliveryDate = model.currentDate
                session.router.publish(reminderEvent: .response(
                    ReminderNotificationResponseContext(
                        action: .nothingToRecord,
                        payload: ReminderNotificationPayload(
                            kind: .weekly,
                            reminderID: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
                        ),
                        requestIdentifier: "hourleaf.reminder.weekly.aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
                        deliveryDate: deliveryDate,
                        responseDate: deliveryDate.addingTimeInterval(60)
                    )
                ))
            }
            // Seed commands exercise the real mutation path, but their saved
            // toast is not part of the fixture being tested on first launch.
            model.dismissMutationConfirmation()
            model.finishInitialLoad()
        }

        if !usesTestStore {
            await model.rescheduleReminders()
        }
    }
}

/// Gives UI tests a stable calendar date while preserving the strict ordering
/// required by mutation history and its ten-minute undo window.
private final class FixedUITestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ value: Date) {
        self.value = value
    }

    func now() -> Date {
        lock.lock()
        defer {
            value = value.addingTimeInterval(0.001)
            lock.unlock()
        }
        return value
    }
}

@MainActor
final class HourleafAppSession {
    let persistence: PersistenceController
    let repository: CoreDataLedgerRepository
    let model: AppModel
    let router: AppRouter
    let dataManagementActions: DataManagementActions

    init(
        persistence: PersistenceController,
        repository: CoreDataLedgerRepository,
        model: AppModel,
        router: AppRouter,
        dataManagementActions: DataManagementActions
    ) {
        self.persistence = persistence
        self.repository = repository
        self.model = model
        self.router = router
        self.dataManagementActions = dataManagementActions
    }
}

@MainActor
private final class UITestReminderScheduler: ReminderScheduling {
    private let status: ReminderAuthorizationStatus
    private let requestAuthorizationResult: Bool

    init(arguments: [String]) {
        if arguments.contains("-notificationDeniedUITest") {
            status = .denied
            requestAuthorizationResult = false
        } else {
            status = .authorized
            requestAuthorizationResult = true
        }
    }

    func requestAuthorization() async throws -> Bool { requestAuthorizationResult }
    func notificationAuthorizationStatus() async -> ReminderAuthorizationStatus { status }
    func reschedule(_ reminders: [ReminderSchedule]) async throws {}
}

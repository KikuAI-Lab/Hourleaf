import Combine
import CoreData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct RootView: View {
    let dataManagementActions: DataManagementActions

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase
    @State private var observedLedgerChangeGeneration: UInt64 = 0

    var body: some View {
        Group {
            switch model.startupState {
            case .loading:
                ProgressView("startup.loading")
                    .controlSize(.large)
                    .accessibilityIdentifier("initialLoadIndicator")
            case .failed:
                ContentUnavailableView {
                    Label("startup.failed.title", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("startup.failed.message")
                }
                .accessibilityIdentifier("initialLoadFailure")
            case .ready:
                readyContent
            }
        }
        .alert(String(localized: "error.title"), isPresented: errorBinding) {
            Button("common.ok") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if ProcessInfo.processInfo.arguments.contains("-quickEntryRouteOnForegroundUITest") {
                router.route(to: .quickEntry)
            }
            Task { await model.refreshAfterForegrounding() }
        }
        .onAppear {
            consumePendingRoute()
            consumePendingReminderEvent()
            consumeLedgerChange()
        }
        .onChange(of: router.pendingRoute) { _, _ in
            consumePendingRoute()
        }
        .onChange(of: router.pendingReminderEvent) { _, _ in
            consumePendingReminderEvent()
        }
        .onChange(of: router.ledgerChangeGeneration) { _, _ in
            consumeLedgerChange()
        }
        .onChange(of: model.startupState) { _, state in
            guard state == .ready else { return }
            consumePendingRoute()
            consumePendingReminderEvent()
            consumeLedgerChange()
        }
    }

    private var readyContent: some View {
        GeometryReader { geometry in
            tabs
                .overlay(alignment: .bottomLeading) {
                    if let candidate = model.visibleMutationConfirmation {
                        MutationToastView(candidate: candidate)
                        .frame(maxWidth: min(300, geometry.size.width - 32), alignment: .leading)
                        .padding(.leading, 16)
                        .padding(.bottom, tabBarClearance(in: geometry))
                    }
                }
                .overlay {
                    if let celebration = model.monthlyGoalCelebration {
                        MonthlyGoalCelebrationView(celebration: celebration)
                            .transition(.opacity)
                            .zIndex(2)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: model.monthlyGoalCelebration)
        }
    }

    private func tabBarClearance(in geometry: GeometryProxy) -> CGFloat {
        // A bottom TabView reserves its standard 49 pt bar above the device's safe area.
        geometry.safeAreaInsets.bottom + 57
    }

    @ViewBuilder
    private func datedTab<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if model.currentMonth < model.settings.ledgerStartMonth {
            ContentUnavailableView {
                Label("ledger.future.title", systemImage: "calendar")
            } description: {
                Text(String(
                    format: String(localized: "ledger.future.message"),
                    AppDateText.month(model.settings.ledgerStartMonth)
                ))
            }
            .accessibilityIdentifier("futureLedgerStart")
        } else {
            content()
        }
    }

    private var tabs: some View {
        TabView(selection: $model.selectedTab) {
            datedTab { QuickEntryView() }
                .tabItem { Label("tab.add", systemImage: "plus.circle.fill") }
                .tag(AppModel.Tab.add)
            HistoryScreen()
                .tabItem { Label("tab.history", systemImage: "clock.arrow.circlepath") }
                .tag(AppModel.Tab.history)
            datedTab { ProgressScreen() }
                .tabItem { Label("tab.progress", systemImage: "chart.bar.fill") }
                .tag(AppModel.Tab.progress)
            SettingsScreen(dataManagementActions: dataManagementActions)
                .tabItem { Label("tab.settings", systemImage: "gearshape.fill") }
                .tag(AppModel.Tab.settings)
        }
        .accessibilityIdentifier("appReady")
        .tint(Color.accentColor)
        .onReceive(
            NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
                .receive(on: DispatchQueue.main)
        ) { _ in
            Task {
                await model.refreshAfterExternalLedgerChange()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            Task { await model.rescheduleReminders() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            Task { await model.rescheduleReminders() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
            Task { await model.rescheduleReminders() }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    private func consumePendingRoute() {
        guard model.startupState == .ready else { return }
        guard let route = router.consumePendingRoute() else { return }
        switch route {
        case .quickEntry:
            model.prepareQuickEntry()
        case .progress:
            model.prepareProgress()
        case let .progressReport(month):
            model.prepareProgress(reportMonth: month)
        }
    }

    private func consumePendingReminderEvent() {
        guard model.startupState == .ready else { return }
        guard let event = router.consumePendingReminderEvent() else { return }
        Task { await model.handleReminderEvent(event) }
    }

    private func consumeLedgerChange() {
        guard model.startupState == .ready else { return }
        let generation = router.ledgerChangeGeneration
        guard generation != observedLedgerChangeGeneration else { return }
        observedLedgerChangeGeneration = generation
        Task { await model.refreshAfterExternalLedgerChange() }
    }
}

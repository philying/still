import SwiftUI
import AuthenticatorCore
import AuthenticatorApplication

@main
struct StillApp: App {
    init() {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
           let language = ProcessInfo.processInfo.environment["STILL_TEST_LANGUAGE"] {
            UserDefaults.standard.set(language, forKey: "language")
        }
        #endif
    }
    @StateObject private var model = AppModel(dependencies: .runtime)
    @StateObject private var membership = Membership(trialStart: TrialClock.firstUse, now: Date.init, currentEntitlement: MonthlyPlan.hasEntitlement)
    @Environment(\.scenePhase) private var phase
    @AppStorage("language") private var language = AppLanguage.system.rawValue
    private var locale: Locale {
        Locale(identifier: (AppLanguage(rawValue: language) ?? .system).localeIdentifier(preferred: Locale.preferredLanguages))
    }
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(membership)
                .environment(\.locale, locale)
                .tint(Theme.green)
                .task { await MonthlyPlan.observe(membership) }
                .task(id: phase) {
                    guard phase == .active else { return }
                    // Recheck while open too, including an expiry with no new purchase.
                    repeat {
                        await membership.refresh()
                        let remaining = membership.trialEnd?.timeIntervalSinceNow ?? 30
                        let delay = membership.access == .trial ? min(30, max(0.01, remaining)) : 30
                        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    } while !Task.isCancelled
                }
                .task {
                    #if DEBUG && targetEnvironment(simulator)
                    if ProcessInfo.processInfo.arguments.contains("--ui-testing") { await model.unlock(reason: "UI test") }
                    #endif
                }
        }
    }
}

enum Theme {
    static let paper = Color("Paper")
    static let ink = Color("Ink")
    static let green = Color("Sage")
    static let soft = Color("Soft")
    static let panel = Color("Panel")
    static let muted = Color("Muted")
}

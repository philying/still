import SwiftUI
import StoreKit
import AuthenticatorApplication

@MainActor
enum MonthlyPlan {
    static let id = "design.still.authenticator.monthly"

    static func hasEntitlement() async -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing") && arguments.contains("--fixture-membership") { return true }
        #endif
        // StoreKit includes subscribed and billing-grace-period transactions here.
        for await case .verified(let transaction) in Transaction.currentEntitlements
        where transaction.productID == id && transaction.revocationDate == nil {
            return true
        }
        return false
    }

    static func observe(_ membership: Membership) async {
        for await result in Transaction.updates {
            guard case .verified(let transaction) = result, transaction.productID == id else { continue }
            await membership.refresh()
            await transaction.finish()
        }
    }
}

struct MonthlySubscriptionView: View {
    @EnvironmentObject private var membership: Membership
    @State private var message: LocalizedStringKey?
    @State private var restoring = false

    var body: some View {
        VStack(spacing: 0) {
            SubscriptionStoreView(productIDs: [MonthlyPlan.id]) {
                VStack(spacing: 12) {
                    Image(systemName: "key").font(.largeTitle).foregroundStyle(Theme.green)
                    Text("membership.title").font(.system(.largeTitle, design: .serif))
                    Text("membership.benefits").foregroundStyle(Theme.muted)
                }.multilineTextAlignment(.center).padding()
            }
            .subscriptionStoreButtonLabel(.multiline)
            .storeButton(.hidden, for: .cancellation, .restorePurchases)
            .storeButton(.visible, for: .policies)
            .subscriptionStorePolicyDestination(url: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!, for: .termsOfService)
            .subscriptionStorePolicyDestination(for: .privacyPolicy) {
                ScrollView { Text("membership.privacyDetail").padding() }.navigationTitle("membership.privacy")
            }
            .onInAppPurchaseCompletion { _, result in
                switch result {
                case .success(.success(.verified(let transaction))):
                    await membership.refresh()
                    await transaction.finish()
                case .success(.userCancelled): break
                case .success(.pending): message = "membership.pending"
                default: message = "membership.failed"
                }
            }
            Button("membership.restore") {
                Task {
                    restoring = true
                    defer { restoring = false }
                    do {
                        try await AppStore.sync()
                        await membership.refresh()
                        if membership.access != .active { message = "membership.none" }
                    } catch StoreKitError.userCancelled {
                    } catch { message = "membership.failed" }
                }
            }.disabled(restoring).padding()
        }
        .alert("membership.title", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("action.ok") { message = nil }
        } message: { if let message { Text(message) } }
    }
}

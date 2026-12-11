import Foundation
import Testing
@testable import AuthenticatorApplication

@MainActor
struct MembershipTests {
    @Test func firstWeekIsAvailableWithoutPurchaseAndExpiresAtTheBoundary() async {
        let firstUse = Date(timeIntervalSince1970: 1_000_000)
        var now = firstUse
        func launch() -> Membership {
            Membership(trialStart: { firstUse }, now: { now }, currentEntitlement: { false })
        }
        let first = launch()
        await first.refresh()
        #expect(first.access == .trial)
        #expect(first.access.canUseAccounts)
        now = firstUse.addingTimeInterval(7 * 86400 - 1)
        let relaunched = launch()
        await relaunched.refresh()
        #expect(relaunched.access == .trial)
        now.addTimeInterval(1)
        await relaunched.refresh()
        #expect(relaunched.access == .inactive)
        #expect(!relaunched.access.canUseAccounts)
    }

    @Test func storageFailureCanRetryAndNeverBlocksAPaidSubscriber() async {
        struct StorageFailure: Error {}
        var available = false
        var paid = false
        let membership = Membership(trialStart: {
            guard available else { throw StorageFailure() }
            return .now
        }, now: Date.init) { paid }
        await membership.refresh()
        #expect(membership.access == .unavailable)
        paid = true
        await membership.refresh()
        #expect(membership.access == .active)
        #expect(membership.access.canUseAccounts)
        paid = false
        available = true
        await membership.refresh()
        #expect(membership.access == .trial)
    }

    @Test func accessFollowsLatestStoreEntitlement() async {
        var entitled = false
        let membership = Membership(trialStart: { .distantPast }, now: Date.init) { entitled }
        #expect(membership.access == .checking)
        await membership.refresh()
        #expect(membership.access == .inactive)
        entitled = true
        await membership.refresh()
        #expect(membership.access == .active)
        entitled = false
        await membership.refresh()
        #expect(membership.access == .inactive)
    }

    @Test func staleRefreshCannotUnlockAfterRevocation() async {
        var first: CheckedContinuation<Bool, Never>?
        var reads = 0
        let membership = Membership(trialStart: { .distantPast }, now: Date.init) {
            reads += 1
            if reads == 1 { return await withCheckedContinuation { first = $0 } }
            return false
        }
        let earlier = Task { await membership.refresh() }
        while first == nil { await Task.yield() }
        await membership.refresh()
        first?.resume(returning: true)
        await earlier.value
        #expect(membership.access == .inactive)
    }
}

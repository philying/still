import Testing
@testable import AuthenticatorApplication

@MainActor
struct MembershipTests {
    @Test func accessFollowsLatestStoreEntitlement() async {
        var entitled = false
        let membership = Membership { entitled }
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
        let membership = Membership {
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

import Combine
import Foundation

@MainActor
public final class Membership: ObservableObject {
    public enum Access {
        case checking, trial, active, inactive, unavailable

        public var canUseAccounts: Bool { self == .trial || self == .active }
    }

    @Published public private(set) var access = Access.checking
    public private(set) var trialEnd: Date?
    private let trialStart: () throws -> Date
    private let now: () -> Date
    private let currentEntitlement: () async -> Bool
    private var revision = 0

    public init(trialStart: @escaping () throws -> Date, now: @escaping () -> Date,
                currentEntitlement: @escaping () async -> Bool) {
        self.trialStart = trialStart
        self.now = now
        self.currentEntitlement = currentEntitlement
    }

    public func refresh() async {
        revision += 1
        let request = revision
        let end = try? trialStart().addingTimeInterval(7 * 24 * 60 * 60)
        trialEnd = end
        if access == .checking, let end, now() < end { access = .trial }
        let entitled = await currentEntitlement()
        guard request == revision else { return }
        if entitled { access = .active }
        else if let end { access = now() < end ? .trial : .inactive }
        else { access = .unavailable }
    }
}

import Combine

@MainActor
public final class Membership: ObservableObject {
    public enum Access { case checking, inactive, active }

    @Published public private(set) var access = Access.checking
    private let currentEntitlement: () async -> Bool
    private var revision = 0

    public init(currentEntitlement: @escaping () async -> Bool) {
        self.currentEntitlement = currentEntitlement
    }

    public func refresh() async {
        revision += 1
        let request = revision
        let entitled = await currentEntitlement()
        guard request == revision else { return }
        access = entitled ? .active : .inactive
    }
}

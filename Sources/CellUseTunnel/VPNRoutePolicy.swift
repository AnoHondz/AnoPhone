/// A decision belongs only to one connect attempt and the interfaces seen then.
/// No provider names, addresses or device identifiers leave the controller.
struct VPNRoutePolicy {
    private let approved: Set<UInt32>

    @MainActor
    static func authorize(_ candidates: Set<UInt32>,
                          confirm: @MainActor () async -> Bool) async throws -> Self {
        try Task.checkCancellation()
        if !candidates.isEmpty {
            guard await confirm() else { throw CancellationError() }
            try Task.checkCancellation()
        }
        return Self(approved: candidates)
    }

    func permits(_ current: Set<UInt32>) -> Bool {
        current.isSubset(of: approved)
    }
}

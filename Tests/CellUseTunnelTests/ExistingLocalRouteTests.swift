#if canImport(Darwin)
import Foundation
import Testing
@testable import CellUseTunnel

struct ExistingLocalRouteTests {
    @Test func cancelledCheckCannotAdoptATunnel() async {
        let result = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await ExistingLocalRoute.verify()
        }.value
        #expect(result == nil)
    }

    @Test func ordinaryNetworkDoesNotQualify() async throws {
        guard ExistingLocalRoute.interfaceIndex() == nil else { return }
        let result = await ExistingLocalRoute.verify()
        #expect(result == nil)
    }
}
#endif

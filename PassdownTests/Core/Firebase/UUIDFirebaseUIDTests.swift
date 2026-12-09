import Foundation
import Testing
@testable import Passdown

struct UUIDFirebaseUIDTests {
    @Test func matchesTheRFCExampleForNameBasedUUIDs() throws {
        let dnsNamespace = try #require(UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8"))

        #expect(UUID(name: "www.example.com", namespace: dnsNamespace) == UUID(uuidString: "2ed6657d-e927-568b-95e1-2665a8aea6a2"))
    }

    @Test func sameUserAlwaysGetsTheSameID() {
        #expect(UUID(firebaseUID: "Xk3fQ9a1bZPm7TnV2cWd8sLr4Yh1") == UUID(firebaseUID: "Xk3fQ9a1bZPm7TnV2cWd8sLr4Yh1"))
    }

    @Test func differentUsersGetDifferentIDs() {
        #expect(UUID(firebaseUID: "Xk3fQ9a1bZPm7TnV2cWd8sLr4Yh1") != UUID(firebaseUID: "Xk3fQ9a1bZPm7TnV2cWd8sLr4Yh2"))
    }
}

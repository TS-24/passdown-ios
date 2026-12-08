import CryptoKit
import Foundation

extension UUID {
    /// Firebase user IDs are strings, but the app keys people by UUID (models, SwiftData drafts).
    /// The same uid always maps to the same UUID, so IDs compare consistently across launches.
    init(firebaseUID: String) {
        self.init(name: firebaseUID, namespace: Self.firebaseUserNamespace)
    }

    /// A name-based (version 5) UUID, as RFC 9562 defines it.
    init(name: String, namespace: UUID) {
        let namespaceBytes = withUnsafeBytes(of: namespace.uuid) { Array($0) }
        var bytes = Array(Insecure.SHA1.hash(data: namespaceBytes + Array(name.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        self.init(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                         bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // A78F29B3-6B50-4393-947E-4BC05D149AEF. Changing it would change every user's ID.
    private static let firebaseUserNamespace = UUID(uuid: (0xA7, 0x8F, 0x29, 0xB3, 0x6B, 0x50, 0x43, 0x93,
                                                     0x94, 0x7E, 0x4B, 0xC0, 0x5D, 0x14, 0x9A, 0xEF))
}

import Foundation
import CryptoKit

/// Helper for generating UUIDv5 (SHA-1 namespace-based UUIDs)
struct UUIDv5 {
    /// Generate a UUIDv5 using a namespace and a name string
    static func namespaceUUID(namespace: UUID = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!, name: String) -> UUID {
        // Convert namespace UUID to bytes
        var nsBytes = namespace.uuid
        // Convert name to bytes
        let nameBytes = Array(name.utf8)
        // Concatenate namespace and name
        var data = Data(bytes: &nsBytes, count: 16)
        data.append(contentsOf: nameBytes)
        // SHA-1 hash
        let hash = Insecure.SHA1.hash(data: data)
        var uuidBytes = [UInt8](hash.prefix(16))
        // Set version to 5
        uuidBytes[6] = (uuidBytes[6] & 0x0F) | 0x50
        // Set variant to RFC 4122
        uuidBytes[8] = (uuidBytes[8] & 0x3F) | 0x80
        let uuid = uuidBytes.withUnsafeBufferPointer {
            return UUID(uuid: (
                $0[0], $0[1], $0[2], $0[3],
                $0[4], $0[5], $0[6], $0[7],
                $0[8], $0[9], $0[10], $0[11],
                $0[12], $0[13], $0[14], $0[15]
            ))
        }
        return uuid
    }
} 
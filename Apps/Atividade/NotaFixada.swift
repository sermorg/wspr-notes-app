import ActivityKit
import Foundation

struct NotaFixada: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let titulo: String
        let trecho: String
    }

    let id: UUID

    static func link(_ id: UUID) -> URL? {
        URL(string: "wsprnotes://nota/\(id.uuidString)")
    }
}

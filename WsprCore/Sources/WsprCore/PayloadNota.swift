import Foundation

public struct PayloadNota: Codable, Sendable {
    public let texto: String
    public let titulo: String
    public let data: Date

    public init(nota: Nota) {
        texto = nota.texto
        titulo = String((nota.texto.split(whereSeparator: \.isNewline).first ?? "Nota").prefix(80))
        data = nota.criadaEm
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public var markdown: String {
        "# \(titulo)\n\n\(ISO8601DateFormatter().string(from: data))\n\n\(texto)\n"
    }
}

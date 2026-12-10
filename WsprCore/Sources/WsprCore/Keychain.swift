#if canImport(Security)
import Foundation
import Security

public enum Keychain {
    public struct Falha: LocalizedError {
        let status: OSStatus
        public var errorDescription: String? { "Não foi possível acessar o Keychain (\(status))." }
    }

    private static func consulta(_ conta: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            // Identificador histórico para clientes do núcleo que ainda usam destinos.
            kSecAttrService as String: "com.sermorg.wsprsync",
            kSecAttrAccount as String: conta
        ]
    }

    public static func ler(_ conta: String) throws -> String? {
        var query = consulta(conta)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Falha(status: status) }
        return (item as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func salvar(_ valor: String, conta: String) throws {
        let query = consulta(conta)
        if valor.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Falha(status: status) }
            return
        }
        let dados = [kSecValueData as String: Data(valor.utf8)]
        var status = SecItemUpdate(query as CFDictionary, dados as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(dados) { _, novo in novo } as CFDictionary, nil)
            if status == errSecDuplicateItem {
                status = SecItemUpdate(query as CFDictionary, dados as CFDictionary)
            }
        }
        guard status == errSecSuccess else { throw Falha(status: status) }
    }
}
#endif

import Foundation

public actor Fila {
    public enum Erro: Error {
        case recadoInexistente, transicaoInvalida
    }

    public let pasta: URL
    private let arquivo: URL
    private var itens: [Recado]

    public static func pastaPadrao() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("Wspr Sync", isDirectory: true)
    }

    public init(pasta: URL) throws {
        self.pasta = pasta
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        arquivo = pasta.appendingPathComponent("fila.json")
        do {
            itens = try JSONDecoder().decode([Recado].self, from: Data(contentsOf: arquivo))
        } catch let erro as CocoaError where erro.code == .fileReadNoSuchFile {
            itens = []
        }
    }

    public func recados() -> [Recado] {
        itens.sorted { $0.criadoEm > $1.criadoEm }
    }

    @discardableResult
    public func inserir(_ recado: Recado) throws -> Bool {
        guard !itens.contains(where: { $0.id == recado.id }) else { return false }
        try salvar(itens + [recado])
        return true
    }

    @discardableResult
    public func atualizar(
        _ id: UUID, para status: Recado.Status, transcricao: String? = nil,
        resultado: String? = nil, erro: String? = nil, destino: Destino? = nil, idioma: String? = nil
    ) throws -> Recado {
        guard let index = itens.firstIndex(where: { $0.id == id }) else { throw Erro.recadoInexistente }
        var atualizados = itens
        try atualizados[index].atualizar(
            para: status, transcricao: transcricao, resultado: resultado, erro: erro,
            destino: destino, idioma: idioma
        )
        try salvar(atualizados)
        return atualizados[index]
    }

    private func salvar(_ atualizados: [Recado]) throws {
        let dados = try JSONEncoder().encode(atualizados)
        try dados.write(to: arquivo, options: .atomic)
        itens = atualizados
    }
}

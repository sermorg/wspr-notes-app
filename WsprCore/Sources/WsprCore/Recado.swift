import Foundation

public enum Destino: Codable, Equatable, Sendable {
    case grokBot(urlDaRotina: URL?)
    case claude(modelo: String)
    case openAI(modelo: String)
    case webhook(url: URL?)

    public static let modeloClaude = "claude-sonnet-4-5"
    public static let modeloOpenAI = "gpt-5-mini"
}

public struct Recado: Codable, Equatable, Identifiable, Sendable {
    public enum Status: String, Codable, Sendable {
        case gravado, transcrevendo, enviando, enviado, erro, semInternet

        func podeIr(para novo: Self) -> Bool {
            switch (self, novo) {
            case (.gravado, .transcrevendo), (.transcrevendo, .gravado),
                 (.transcrevendo, .enviando), (.enviando, .enviado),
                 (.enviando, .semInternet), (.semInternet, .enviando),
                 (.transcrevendo, .erro), (.enviando, .erro), (.erro, .gravado),
                 (.gravado, .enviando):
                true
            default:
                self == novo
            }
        }
    }

    public static let instrucaoPadrao = "Faça o que pedi no áudio. Se faltar alguma informação, me pergunte."

    public let id: UUID
    public let criadoEm: Date
    public let duracao: TimeInterval
    public let arquivoAudio: String
    public private(set) var destino: Destino
    public private(set) var idioma: String
    public let instrucao: String
    public let apagarAudio: Bool
    public private(set) var transcricao: String?
    public private(set) var status: Status = .gravado
    public private(set) var resultado: String?
    public private(set) var detalheErro: String?

    public init(
        id: UUID = UUID(), criadoEm: Date = .now, duracao: TimeInterval,
        arquivoAudio: String, destino: Destino, idioma: String = "pt-BR",
        instrucao: String = Self.instrucaoPadrao, apagarAudio: Bool = true
    ) {
        self.id = id
        self.criadoEm = criadoEm
        self.duracao = duracao
        self.arquivoAudio = arquivoAudio
        self.destino = destino
        self.idioma = idioma
        self.instrucao = instrucao
        self.apagarAudio = apagarAudio
    }

    mutating func atualizar(
        para novo: Status, transcricao: String?, resultado: String?, erro: String?,
        destino: Destino?, idioma: String? = nil
    ) throws {
        guard status != .enviado, status.podeIr(para: novo),
              novo != .enviando || (transcricao ?? self.transcricao) != nil else {
            throw Fila.Erro.transicaoInvalida
        }
        status = novo
        self.transcricao = transcricao ?? self.transcricao
        self.resultado = resultado ?? self.resultado
        detalheErro = erro
        if let destino { self.destino = destino }
        if let idioma, self.transcricao == nil { self.idioma = idioma }
    }
}

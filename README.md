# Wspr Notes

**Português** · [English](#english)

Grave notas de voz e reuniões no iPhone e no Mac. Seus agentes transformam tudo em ação. Código aberto, licença MIT.

Notas de voz rápidas para iPhone (iOS 18+) e Mac (macOS 15+). Toque para gravar e toque de novo para parar. A transcrição em português do Brasil vira uma nota local que você pode buscar e compartilhar.

Na nota, escreva ou grave uma instrução como “resuma”, “faça uma lista de tarefas” ou “deixe formal”. A edição usa o modelo local do Apple Intelligence em aparelhos compatíveis com iOS 26 ou macOS 26. A transcrição original e cada edição ficam salvas. **Desfazer** volta à versão anterior.

No Mac, passe o mouse sobre a pílula no topo da tela principal ou pressione **⌥ Espaço** para abrir o painel. **Todas as notas** abre a biblioteca com busca e compartilhamento. No iPhone, a biblioteca aparece ao abrir o app.

## Primeiro uso

O app baixa o modelo multilíngue Whisper Base na primeira abertura e mostra o progresso. Enquanto o modelo é preparado, a transcrição usa o reconhecimento local da Apple, quando oferecido pelo aparelho em português do Brasil. Depois da preparação, o Whisper funciona offline. [Detalhes da transcrição](docs/transcricao.md)

Notas e modelos ficam em Application Support, com a pasta excluída do backup. O app usa a rede para obter os arquivos do modelo. Áudio, instruções e notas são processados no aparelho. Você escolhe o destino ao usar **Compartilhar**.

## Gerar e testar

No Mac, use Xcode 26 com XcodeGen para incluir o SDK do Apple Intelligence:

```sh
xcodegen generate
open WsprNotes.xcodeproj
```

Os esquemas são `WsprNotes` e `WsprNotesMac`. Rode `./scripts/testar-mac.sh` para compilar os apps sem assinatura e testar o núcleo. Para instalar no iPhone, selecione a sua própria equipe de assinatura no Xcode e troque os identificadores `io.polpa.wsprnotes*` em `project.yml` por identificadores seus.

No Linux, com Swift 6:

```sh
cd WsprCore
swift test
```

## Servidor de IA opcional

O app funciona sem servidor: transcrição, edição e armazenamento acontecem no aparelho. O **Modelo grande** é opcional e chama um endpoint HTTPS próprio. O endereço vem da chave `WSPRIAURL` do `Info.plist`; sem ela, o app usa o endereço do serviço hospedado do projeto. O código do servidor de IA **não faz parte deste repositório**. Para usar o seu, aponte `WSPRIAURL` para o seu endpoint.

## Segurança e licença

Para reportar uma vulnerabilidade, veja o [SECURITY.md](SECURITY.md). Não abra issue pública. Licença [MIT](LICENSE). © 2026 Sergio Morganti.

---

<a id="english"></a>

# Wspr Notes (English)

Record voice notes and meetings on iPhone and Mac. Your agents turn everything into action. Open source, MIT license.

Quick voice notes for iPhone (iOS 18+) and Mac (macOS 15+). Tap to record, tap again to stop. The transcript (Brazilian Portuguese) becomes a local, searchable, shareable note. Write or speak an instruction such as "summarize", "make a to-do list" or "make it formal"; editing uses the on-device Apple Intelligence model on compatible devices (iOS 26 / macOS 26). The original transcript and every edit are kept, and **Undo** goes back one version.

On the Mac, hover the pill at the top of the main screen or press **⌥ Space** to open the panel.

## First run

The app downloads the multilingual Whisper Base model on first launch. Until it is ready, transcription uses Apple's on-device speech recognition when available. After that, Whisper works offline. Notes and models live in Application Support, excluded from backup. Audio, instructions and notes are processed on the device; you choose the destination when sharing. See [docs/transcricao.md](docs/transcricao.md) (Portuguese).

## Build and test

On a Mac, use Xcode 26 with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
xcodegen generate
open WsprNotes.xcodeproj
```

Schemes are `WsprNotes` and `WsprNotesMac`. Run `./scripts/testar-mac.sh` to build both apps unsigned and test the core. To install on an iPhone, pick your own signing team in Xcode and replace the `io.polpa.wsprnotes*` identifiers in `project.yml` with your own.

On Linux, with Swift 6:

```sh
cd WsprCore
swift test
```

## Optional AI server

The app works without any server: transcription, editing and storage happen on the device. The optional **large model** calls an HTTPS endpoint of your own. The address comes from the `WSPRIAURL` key in `Info.plist`; without it, the app uses the project's hosted service address. The AI server code is **not part of this repository**. To use yours, point `WSPRIAURL` at your endpoint.

## Security and license

To report a vulnerability, see [SECURITY.md](SECURITY.md). Do not open a public issue. [MIT](LICENSE) license. © 2026 Sergio Morganti.

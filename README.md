# Wspr Notes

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

Os esquemas são `WsprNotes` e `WsprNotesMac`. Rode `./scripts/testar-mac.sh` para compilar os apps sem assinatura e testar o núcleo. Selecione uma equipe de assinatura para instalar no iPhone.

No Linux, com Swift 6:

```sh
cd WsprCore
swift test
```

Licença MIT. © 2026 Sergio Morganti.

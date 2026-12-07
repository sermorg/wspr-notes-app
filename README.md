# Wspr Sync

App gratuito e de código aberto para gravar um recado, transcrever no aparelho e mandar o texto para um agente. Usa Swift 6 e SwiftUI no iPhone (iOS 18+), Apple Watch (watchOS 11+) e Mac (macOS 15+). O relógio grava e entrega o áudio ao iPhone emparelhado.

## Gerar e testar

No Mac, com Xcode 16 ou posterior e XcodeGen:

```sh
xcodegen generate
open WsprSync.xcodeproj
```

Escolha um dos esquemas `WsprSync`, `WsprSyncWatch` e `WsprSyncMac`. Para compilar os três apps e rodar os testes sem assinatura, use `./scripts/testar-mac.sh`. Para instalar no iPhone e Watch, selecione uma equipe de assinatura no Xcode e use aparelhos emparelhados. O fluxo de transferência do relógio deve ser testado em aparelhos.

A parte portátil pode ser testada com Swift 6 no Linux:

```sh
cd WsprCore
swift test
```

## Configurar o envio

Em **Ajustes**, informe a URL HTTPS da rotina do Grok Bot (destino padrão) ou de um webhook. Para Claude ou OpenAI, informe e salve a chave da API e, se quiser, edite o modelo. Esses serviços podem cobrar pelo uso. As chamadas diretas usam Messages e Responses para obter uma resposta textual. Para executar ações em serviços externos, configure uma rotina ou webhook que exponha essas ações.

O Grok Bot e o webhook recebem `id`, `texto`, `instrucao`, `criadoEm` (ISO 8601) e `idioma` em JSON por POST. Podem responder com `{"resultado":"..."}`, texto simples ou um corpo vazio. O destino deve usar `Idempotency-Key` para deduplicar a execução quando a mesma mensagem for reenviada. As chamadas diretas a Claude e OpenAI podem ser repetidas se a conexão cair depois de o provedor receber a chamada.

## Privacidade e fila

O áudio é transcrito localmente, sem servidor próprio nem envio do áudio a um serviço de reconhecimento. O aplicativo manda a transcrição e a instrução diretamente ao destino escolhido. As chaves de API ficam no Keychain. A fila e o histórico ficam no Application Support e, por padrão, a cópia do áudio é apagada assim que a transcrição é salva.

Se a internet cair, o app mantém o recado na fila e volta a tentar quando detecta a conexão enquanto está em execução. Ao reabrir, retoma o trabalho pendente e reaproveita a transcrição já salva. O processamento contínuo com o app suspenso fica para um próximo passo.

## Próximos passos

Dynamic Island, widgets, complicação, atalhos do Siri e Botão de Ação, extensão de compartilhamento, notificações e respostas às perguntas do agente, acompanhamento de resultados assíncronos e avaliação de WhisperKit. Veja também [a decisão sobre transcrição](docs/transcricao.md).

Licença MIT. © 2026 Sergio Morganti.

# wspr-notes

Wspr Notes é um app gratuito e de código aberto (MIT) de notas de voz para iPhone e Mac. A transcrição, a edição e o armazenamento acontecem no aparelho.

## Rodar e testar
- Núcleo: `cd WsprCore && swift test`
- Apps (no Mac, com Xcode 26 e XcodeGen): `scripts/testar-mac.sh`

## Regras
- Trabalhe num ramo próprio e entregue por PR; não faça push direto na `main`.
- Nada de segredo no repositório: chaves, tokens, `.env`, `.xcconfig` com valores, certificados e perfis de provisionamento.
- O servidor de IA opcional não faz parte deste repositório.

## Não mexer
- Transcrição, edição e armazenamento sempre no aparelho.

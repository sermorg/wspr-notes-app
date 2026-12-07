# Transcrição no aparelho

| | Apple Speech | WhisperKit |
| --- | --- | --- |
| Tamanho | O app usa o reconhecedor do sistema e não inclui pesos no binário. A disponibilidade depende do idioma e do aparelho. | Os pesos Core ML são separados. O tamanho depende da variante. O catálogo tem modelos leves `tiny` e variantes grandes que chegam a cerca de 950 MB. |
| Português do Brasil | O app solicita `pt-BR` e verifica suporte à execução local antes de reconhecer. Falta medir precisão com recados reais em ambiente ruidoso. | Para português, usar pesos multilíngues. Falta medir precisão, tempo e memória com as mesmas amostras de recados em pt-BR. |
| Apple Watch | O relógio envia o arquivo ao iPhone pelo WatchConnectivity. | Há demonstrações com modelos pequenos em relógios recentes. Validação em pt-BR, compatibilidade, memória e bateria ainda exigem testes. |
| Mac | Usa o reconhecedor local do macOS quando disponível. | É uma opção em Apple Silicon, com tamanho e desempenho dependentes do modelo. |

O esqueleto usa Apple Speech no iPhone e no Mac com `requiresOnDeviceRecognition` sempre ligado. Se o idioma não estiver disponível para reconhecimento local, o app mostra o motivo e preserva o áudio para nova tentativa. O protocolo `Transcritor` permite acrescentar WhisperKit no futuro.

Fontes. [Apple Speech](https://developer.apple.com/documentation/speech/sfspeechrecognizer/supportsondevicerecognition) · [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) · [Catálogo de pesos](https://huggingface.co/argmaxinc/whisperkit-coreml/blob/main/config.json) · [Demonstração no Watch](https://github.com/argmaxinc/argmax-oss-swift/discussions/437)

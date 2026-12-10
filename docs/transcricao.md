# Transcrição no aparelho

O WhisperKit roda nos apps iPhone e Mac. A dependência SwiftPM fica no projeto XcodeGen, e o pacote WsprCore continua compilável no Linux sem os frameworks da Apple.

O primeiro preparo baixa os pesos multilíngues `openai_whisper-base` e carrega o tokenizador. Ambos são guardados em Application Support. O app indica o progresso dos pesos e depois a preparação do modelo. Nas aberturas seguintes, carrega os arquivos locais. O idioma inicial é português do Brasil.

Enquanto o Whisper está indisponível, o Apple Speech só é usado se o reconhecedor oferecer o idioma no aparelho e a permissão estiver concedida. A requisição exige reconhecimento local. Se a transcrição falhar, o áudio da sessão pode ser processado de novo ou descartado.

Fontes: [reconhecimento local da Apple](https://developer.apple.com/documentation/speech/sfspeechrecognizer/supportsondevicerecognition) · [WhisperKit 0.18.0](https://github.com/argmaxinc/WhisperKit/tree/v0.18.0) · [pesos do Whisper Base](https://huggingface.co/argmaxinc/whisperkit-coreml/tree/main/openai_whisper-base)

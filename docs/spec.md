# Wspr Sync

Sergio usa o iPhone ou o Apple Watch para gravar ou enviar um áudio e deixar um agente fazer a tarefa, com o mínimo de toques.

## Marca

A direção A, **Sussurro**, é o símbolo do Wspr Sync. Uma linha ganha amplitude e volta ao silêncio. O traço branco tem três ondulações suaves, com a central mais ampla, e pontas retas sobre um squircle grafite.

A prancha de 2400 × 1340 px apresenta o ícone de 1024 × 1024 px, as versões de 60 e 29 pt, a base circular do Apple Watch, a complicação com traço branco e o estado gravando. O lockup reúne o ícone à esquerda e o wordmark “Wspr Sync” em SF Pro 600.

A paleta usa grafite #121212, branco #FFFFFF e cinza #A3A3A3. O laranja #FF6A3D aparece apenas na parte ondulada durante a gravação. As pontas continuam brancas.

O ícone com base e traço está disponível em `icone-wspr-sync.svg` e `icone-1024.png`.

## Fluxo

1. No Início, Sergio vê o destino atual e os três recados mais recentes. Ele toca para gravar ou escolhe um áudio.
2. A gravação começa no toque. O tempo, a onda e a Dynamic Island indicam que está gravando.
3. Ao tocar em “Parar e mandar”, o áudio entra na fila e sobe automaticamente. Arquivos escolhidos ou recebidos pelo menu Compartilhar do WhatsApp entram na mesma fila.
4. A transcrição roda no próprio iPhone, no idioma dos Ajustes. O app envia a transcrição junto da instrução fixa para o destino escolhido.
5. O agente executa o pedido sem revisão prévia. Pode criar um boletim no Notion, bloquear um horário na agenda ou mandar WhatsApp para agendar um serviço.
6. O Histórico mostra a primeira frase, a hora, o status e uma linha com o resultado disponível. O detalhe mostra a transcrição completa e links das ações realizadas.
7. Quando falta informação, o agente faz uma pergunta e o app envia uma notificação com o título “Wspr Sync · Pergunta pra você”. Sergio responde por voz ou texto pelo detalhe. A resposta segue para o mesmo recado.
8. Nos Ajustes, Sergio escolhe Grok Bot (padrão), Claude Code, Codex ou Hermes. Também pode editar a instrução fixa, escolher o idioma e manter ou apagar o áudio após a transcrição.

## Estados e copy

| Caso | Texto e comportamento |
| --- | --- |
| Pronto | “Vai pro Grok Bot”, “Tocar pra gravar”, “ou subir um áudio” |
| Gravando | “Gravando”, “Parar e mandar” |
| Processando | “Subindo”, “Transcrevendo”, “Com o agente”, “Feito” |
| Enviado | “Pode fechar o app. Eu te aviso.” |
| Pergunta | “Pergunta pra você”, “Responder por voz”, “Responder por texto” |
| Sem internet | “Vou mandar quando voltar a internet”. Guarda o áudio no aparelho, retoma o envio quando a conexão volta e mantém o item no histórico. |
| Erro do agente | “Não deu certo. Tentar de novo”. A tentativa usa o mesmo recado e preserva o que já foi concluído. |
| Watch | “Gravar”, “Parar”, “Mandado ✓” por 2 s após a entrega para processamento. Se ficar na fila offline, mostra o aviso de conexão. |
| Instrução fixa | “Faça o que pedi no áudio. Se faltar alguma informação, me pergunte.” |

## Critérios de aceite

1. Em iPhone de 393 × 852 pt, o Início exibe destino, três recados e botão de gravação no centro inferior. Há modo claro e escuro.
2. Ao iniciar, o app atualiza o tempo, a onda e o aviso na Dynamic Island. Tocar fora do botão de parada mantém a gravação ativa.
3. Ao parar ou importar, o recado segue sozinho da fila à transcrição e à execução. É possível sair da tela sem interromper o processamento.
4. Histórico e detalhe mostram os estados com texto e ícone. Cada ação concluída com destino acessível tem link no detalhe.
5. Uma pergunta aparece como notificação e no Histórico e aceita respostas por voz e texto. O agente recebe a resposta no contexto do pedido original.
6. Sem internet, a fila persiste e reenvia ao reconectar. Repetir uma tentativa não duplica ações já concluídas.
7. Os quatro destinos são selecionáveis e o escolhido aparece no Início. A opção “Apagar áudio depois de transcrito” começa ligada e remove a cópia do áudio após a transcrição bem-sucedida.
8. No Watch de 46 mm, um toque em “Gravar” inicia a captura e um toque em “Parar” encerra. A confirmação usa vibração, sem som, e “Mandado ✓” fica visível por 2 s.
9. A complicação e os widgets “Wspr Sync” da tela inicial e da tela bloqueada iniciam a gravação com um toque. O Botão de Ação usa o atalho “Wspr Sync”, que também pode ser chamado com “E aí, Siri, Wspr Sync”. A gravação começa com as permissões necessárias já concedidas.

## Logo animado

O símbolo Sussurro fica centralizado em uma tela de 800 × 800 px com fundo grafite #121212. O ciclo dura 4 s e o parâmetro `?t=` seleciona um instante em milissegundos.

| Estado | Tempo | Comportamento |
| --- | --- | --- |
| Repouso | 0 a 0,8 s | A linha branca fica quase plana, a 15% da amplitude original. |
| Gravando | 0,8 a 3,2 s | A parte ondulada fica laranja #FF6A3D. As três ondulações variam suavemente como a voz, cada uma com fase e ritmo próprios. As pontas retas ficam fixas e brancas. |
| Retorno ao repouso | 3,2 a 4 s | A onda volta ao branco e desacelera até 15% da amplitude, fechando o ciclo sem salto de posição. |

Com Reduzir Movimento ligado, a linha fica parada na forma de repouso e somente a parte ondulada troca de branco para laranja durante a gravação.

O MP4 tem 800 × 800 px, 30 fps e H.264 com YUV 4:2:0. O GIF tem 400 × 400 px, 15 fps e ocupa menos de 3 MB.

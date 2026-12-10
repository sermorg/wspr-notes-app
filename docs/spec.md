# Wspr Notes

Uma biblioteca local de notas de voz para iPhone e Mac. Um toque começa a gravação e outro encerra. A nota aparece na biblioteca após a transcrição no aparelho.

## Biblioteca e edição

- A biblioteca mostra as notas mais recentes primeiro. A busca consulta o texto atual e a transcrição original, aceitando termos com ou sem acentos.
- O detalhe mostra o texto atual, o compartilhamento e o histórico de versões. Desfazer percorre as versões anteriores e mantém o histórico. Uma edição nova parte da versão que estiver ativa.
- Uma instrução por texto ou por voz usa o Apple Intelligence local quando disponível. A nota mostra o que é necessário para editar quando o modelo estiver indisponível.
- O áudio temporário é removido após o processamento bem-sucedido. Se houver erro, a interface oferece nova tentativa ou descarte na sessão atual.

## Mac

A pílula fica centralizada no topo da tela principal. Em Macs com notch, o controle aparece logo abaixo do recorte. O painel expande ao passar o mouse e pode ser fixado ou fechado com ⌥ Espaço. No expandido ficam a gravação, a última nota e o campo de instrução. O item na barra de menus também abre o painel e a biblioteca.

## Direção visual

Papel quente, títulos em serifa do sistema, divisórias finas e botões em pílula. O laranja aparece durante a gravação. A forma de onda respeita Reduzir Movimento. Os tokens de interface ficam em `Apps/Shared/Tema.swift`. O ícone provisório instalado fica no catálogo `Apps/Resources/Assets.xcassets/AppIcon.appiconset`, com uma fonte vetorial em `icone-wspr-notes.svg`.

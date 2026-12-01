# Deskmate

[English](README.md) · **Português** · [Español](README.es.md)

App gratuito e de código aberto para a barra de menu do macOS que dá ajustes de verdade ao seu mouse:

- **Remapeia botões** de qualquer mouse: botão do meio, laterais 4 e 5 e inclinação da roda para esquerda/direita. São 32 ações em categorias (navegação, produtividade, sistema, janelas, multimídia, zoom, cliques), entre elas voltar/avançar página, organizar janelas, teclas de mídia, atalhos e abrir apps, arquivos ou páginas web.
- **Personalize só as teclas de função**, e só as que o aparelho permite. Um teclado Logitech que declara as teclas reprogramáveis (HID++) mostra exatamente essas; qualquer outro teclado mostra F1 a F12 e as teclas de mídia. Em um teclado Logitech, cada tecla só vira outra função que o próprio teclado tem (busca, emoji, mudo…); em outros teclados, uma função de mídia.
- **Teclados Logitech por Bluetooth (HID++ 2.0):** nível de bateria e a chave das teclas do topo (mídia primeiro ou F1 a F12 primeiro). Testado em um modelo de teclado; outros aparelhos Logitech com HID++ podem funcionar.
- **Bateria** na barra de menu, com aviso de carga baixa. Usa o nível que o macOS informa, ou um perfil para aparelhos que precisam dele.
- **Níveis de DPI** para aparelhos que têm perfil.
- Detecta **qualquer acessório de qualquer marca**: mouses, teclados, monitores (inclusive monitores Dell), câmeras e dispositivos de áudio. Todo acessório aparece na tela inicial. Hoje os mouses têm remapeamento completo de botões; monitores, câmeras e teclados aparecem como detectados, e qualquer aparelho pode ganhar bateria e DPI por meio de um perfil.
- Mostra o **driver** de cada aparelho: fabricante, se o macOS já tem um ou se é de terceiros. Um botão abre uma busca na web (e a página de suporte do fabricante, nas marcas conhecidas). O Deskmate nunca baixa nem instala drivers.
- Abre ao ligar o Mac. Sem ícone no Dock.
- Fala **inglês, português (Brasil) e espanhol**, de acordo com o idioma do seu Mac.

<img alt="Tela inicial do Deskmate listando um mouse, um teclado e um monitor" src="docs/images/home.png">

<img alt="Aba Botões do Deskmate: uma ação para cada botão do mouse" src="docs/images/buttons.png">

<img alt="Aba Desempenho do Deskmate com níveis de DPI e bateria" src="docs/images/performance.png">

## Instalação
1. Baixe `Deskmate.dmg` na página de Releases, abra e arraste o Deskmate para **Applications**.
2. O app não é notarizado pela Apple (isso exige conta de desenvolvedor paga). Na primeira vez, **clique com o botão direito no app > Abrir > Abrir**.
   Se o macOS bloquear mesmo assim: Ajustes do Sistema > Privacidade e Segurança > "Abrir mesmo assim".
   Alternativa no Terminal: `xattr -dr com.apple.quarantine /Applications/Deskmate.app`.
3. Conceda **Acessibilidade** quando a janela pedir (Ajustes do Sistema > Privacidade e Segurança > Acessibilidade). Sem ela, os botões não mudam. Os botões passam a funcionar assim que você liga a chave, sem reiniciar.
4. Opcional: na engrenagem, ligue "Abrir ao ligar o Mac".

Requer macOS 13 ou mais novo. Versão universal (Intel e Apple Silicon).

**Desinstalar:** feche o app (menu > Sair), apague `Deskmate.app` de Applications e a pasta `~/Library/Application Support/Deskmate`.

## Como usar
- **Ícone na barra de menu:** bateria ao lado do ícone, cabeçalho com o estado do aparelho, seletor de DPI (quando o perfil tem níveis) e um submenu por botão.
- **Janela "Abrir o Deskmate…":**
  - **Meus dispositivos** mostra um cartão por aparelho. "Controle total" quer dizer que existe um perfil com registros. "Botões" é um mouse com remapeamento. "Detectado" é um aparelho que o app vê, mas ainda não controla.
  - **Aba Botões:** um desenho do mouse e uma ação por botão. Aperte um botão de verdade e a linha dele acende.
  - **Aba Desempenho:** níveis de DPI e bateria, quando houver.
  - **Engrenagem:** abrir ao ligar, mostrar bateria na barra, aviso de bateria baixa, restaurar padrões.
- As mudanças de botão valem para **todos os mouses** ligados ao Mac. Os botões esquerdo e direito nunca aparecem na lista, então você sempre consegue clicar.

## Perfis (sem recompilar)
Bateria e DPI não são padronizados entre aparelhos. Ensine um aparelho ao app com um perfil em `~/Library/Application Support/Deskmate/profiles.json`:

1. Na tela inicial, toque em **Abrir profiles.json**.
2. Abra um aparelho "Detectado" e toque em **Copiar trecho do perfil** para pegar um esqueleto com os ids de fabricante e produto.
3. Cole em `profiles`, preencha os campos, salve e toque em **Recarregar perfis**.

```json
{
  "name": "Meu mouse",
  "type": "mouse",
  "vid": "0x1234",
  "pid": "0x0001",
  "battery": "0x01",
  "dpiRead": "0x02",
  "dpiWrite": "0x03",
  "dpi": { "1": 800, "2": 1600, "3": 2400 }
}
```

Só preencha registros se souber o que fazem: escrever no registro errado muda a configuração do aparelho.
A detecção só lê o registro do sistema (HID, USB e telas). `Deskmate --list` mostra o que foi detectado.

## Limites
- Em teclados sem HID++, a troca das teclas de função vale para todo teclado ligado ao Mac, porque o macOS não diz qual teclado enviou a tecla. Teclas que o próprio teclado fixa (como o Easy-Switch) ficam em cinza.
- Fones e outros aparelhos de áudio Bluetooth aparecem só como detectados: sem bateria nem controles.
- Drivers só são informados, não instalados: o macOS não tem forma pública de achar o driver certo, então o Deskmate mostra o que está ligado e leva a uma busca na web, que só abre quando você clica.
- Telas, câmeras e teclados são reconhecidos, mas não controlados: seus protocolos (DDC/CI, UVC e outros) não estão implementados.
- O remapeamento é global, não por aparelho.
- Com vários aparelhos com perfil, a barra de menu mostra o primeiro.

## Compilar do código
`./build.sh` precisa de um certificado de assinatura no chaveiro (use `ID="Nome do certificado"`), ou `ID=-` para assinatura ad hoc. Com `ID=-`, a permissão de Acessibilidade se perde a cada build.
`./release.sh` gera o `dist/Deskmate.dmg` universal.

## Apoie
Se o Deskmate ajudou você, um café ajuda a pagar meu tempo e as próximas ferramentas. É opcional, e tudo continua grátis.

[☕ Buy me a coffee](https://buymeacoffee.com/yuririjo)

## Aviso legal
Deskmate é um app independente e não oficial. Não tem ligação com nenhum fabricante de hardware nem é apoiado por algum. Marcas e nomes de produtos (como Dell) são dos seus donos e aparecem só para identificar aparelhos compatíveis. A fonte Roboto (Apache License 2.0) está em `Resources/Fonts/`.

## Licença
MIT (veja `LICENSE`).

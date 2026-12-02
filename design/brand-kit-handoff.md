# Handoff de identidade visual: Water Tracker

Escrito em 2026-12-01, sobre o commit `76343b5` (branch `feature/desktop-widget`).
Para a sessão de design que vai criar o molde padronizado de ícones e logos dos
quatro apps (battery-bar, finance-app, water-tracker, dock-gesture) a partir do
design system do vleineker.com.

Este arquivo descreve só este app, como ele estava antes da versão 1.3. O que a
sessão de design decidiu, e que a 1.3 aplicou, está em
`doc_identidade-aplicar_v1.md`.

## O pedido

Criar um molde único de ícone e de logo para os quatro apps, derivado do
design system do site (repositório `vleineker-site`, pasta `design-system/`:
`tokens.json`, `tokens.css`, `brand-book.md`, `brand/`). Este handoff diz o que
o Water Tracker precisa desse molde e traz as sugestões da análise do app.

## O app

Lembrete e tracker de água que vive só na barra de menus do macOS (14 ou
superior), sem ícone no Dock. Nativo em Swift e SwiftUI, compilado com `swiftc`,
sem Xcode e sem dependências. Interface em português do Brasil. Código aberto,
licença MIT.

O que ele faz:

- Conta garrafas de água por dia rumo a uma meta, com sequência de dias e os
  últimos 7 dias.
- Lembra só quando o que foi bebido fica atrás do ritmo do dia.
- Recebe garrafas de quatro lugares além do painel: ação na notificação, widget
  de desktop, Atalho do iPhone via iCloud Drive e, opcional, Garmin Connect.
- Avisa no painel quando há versão nova no GitHub.

O app é pequeno de propósito e precisa continuar assim. A identidade entra sem
acrescentar tela, dependência ou peso.

### Nome

Até a versão 1.2 o app se chama **Gota**. Decisão de 2026-12-01: o nome Gota
sai e o app passa a se chamar **Water Tracker**, alinhado aos outros apps. O
código ainda diz "Gota" em todo lugar; a troca está no pull request 14 do
repositório e não foi aplicada. O design deve partir de "Water Tracker".

## Identidade hoje

- **Ícone do app:** gota branca sobre degradê azul do sistema (`#1A8CFF` a
  `#0070F0`), com sombra; variante com gota azul sobre branco. Em
  `Resources/AppIcon.icns`, `design/icon/` e `design/gota-handoff.md` seção 6.
- **Barra de menus:** contorno de gota de 18 pt que enche de baixo para cima
  com o progresso do dia; imagem template, que o macOS pinta de preto ou
  branco. Em `Sources/MenuBarIcon.swift` e `Sources/Core/DropShape.swift`.
- **Topo do painel:** texto "Gota" em `.headline`, cor primária do sistema, sem
  logo. Em `Sources/PanelView.swift`, `header`.
- **Cor de destaque:** azul do sistema, fixado para não ficar cinza com o
  destaque Grafite do macOS. Em `Sources/PanelView.swift`, `Color.waterTrackerAccent`.
- **Widget de desktop:** tanque com água em azul do sistema sobre fundo
  `#1C1C1F`, percentual em SF Rounded 38 e botão "+" circular branco. Em
  `Widget/GotaWidget.swift`, `TankView`.
- **Aviso de versão nova:** linha no painel com o símbolo `arrow.down.circle`
  no destaque e "Nova versão X disponível" em `.caption`; o clique abre a
  página da release. Em `Sources/PanelView.swift`, `updateRow`.
- **Crédito e link:** não existe, nem no app nem no README.
- **Tipografia:** fonte do sistema por estilos de texto, sem tamanho fixo no
  painel. Regra em `design/gota-handoff.md` seção 0.

As capturas em `design/states/` mostram o painel, mas a de Ajustes
(`05_ajustes-expandido@2x.png`) está desatualizada: os rótulos não batem mais
com o código.

## O que o app precisa do molde

### Ícone do app

- Arquivo `.icns` para macOS (16 a 1024 px), gerado a partir de um SVG do molde.
- Precisa ser reconhecível em 16 e 32 px: aparece no Finder, nas notificações,
  em Ajustes do Sistema e na galeria de widgets.
- Desenho próprio do app dentro do molde comum. Sugestão: manter a gota, que já
  é o desenho da barra de menus.

### Logo

- Nome do app sob a raiz da família, como o `logo-app-finance.svg` faz com
  "√finance" (`brand-book.md`, seção "Apps").
- Versões para tema claro e escuro, em SVG com o texto em contorno, para o app
  não precisar embutir fonte.
- Usos: topo do painel (largura total do painel: 250 pt; altura da linha: 20 pt)
  e topo do README.

### Barra de menus

- Fica como está: template monocromático de 18 pt, sem cor da marca. O macOS
  decide preto ou branco.
- Se o desenho do ícone do app mudar, a silhueta da barra deve continuar a mesma
  família de forma. O contorno atual está em `DropShape`.

### Aviso de versão nova

- Já existe e fica. O que o molde define é a forma comum aos quatro apps: uma
  linha, mesmo símbolo, mesmo texto, mesma cor.
- Texto atual: "Nova versão 1.3 disponível".

### Crédito e link para o vleineker.com

- Uma linha no pé dos Ajustes do painel e uma no README, levando a
  `https://vleineker.com`.
- O brand book já prevê "um app √vleineker · código aberto", com a raiz de 16 px
  (`brand-book.md`, "Crédito no app").
- No painel o espaço é de uma linha em `.caption` (10 pt no macOS), em 250 pt de
  largura. A raiz de 16 px não cabe nessa altura sem ajuste.

### Cores, tipografia e tom

- Cor de destaque e cor da água do widget: valores do molde para tema claro e
  escuro, mais a cor do rótulo sobre o botão principal em cada tema.
- Números do painel e do widget: indicar se usam dígitos de largura fixa.
- Tom do texto: regras de voz do brand book, para ajustar as frases do app.

## Sugestões da análise

1. **Ícone com desenho próprio, não a gralha.** O brand book diz que o ícone "no
   site e nos apps" é a cabeça da gralha. Com quatro apps instalados, a mesma
   gralha deixa os quatro iguais no Finder e nas notificações. Sugestão: molde
   comum (fundo, margem, traço, paleta) com um desenho por app.
2. **Ícone chapado.** O atual usa degradê e sombra, o que o brand book proíbe
   ("fios no lugar de sombras"). Sugestão: fundo em `azul` (`#1d69b5`) ou em
   `papel` (`#f4f5f7`), sem degradê nem sombra.
3. **Destaque da marca no lugar do azul do sistema.** `accent` é `#1d69b5` no
   claro e `#8ccfff` no escuro. Troca em duas constantes do código. No tema
   escuro o rótulo do botão principal precisa ser preto: branco sobre `#8ccfff`
   fica em cerca de 1,7:1.
4. **Água do widget em `azul`**, com texto branco e fundo `surface` escuro
   (`#191b20`). Hoje a legenda do widget, branca a 70% sobre azul do sistema,
   fica em cerca de 2,5:1.
5. **Fonte do sistema no texto corrido do painel.** A fonte da marca entra no
   logo e nas imagens do README. Embutir as fontes do site pesa o app e obriga a
   distribuir o arquivo de licença junto. É o único desvio proposto do design
   system.
6. **Barra de menus e fundo do painel ficam nativos.** Cor da marca na barra de
   menus quebra o template; fundo próprio no painel quebra o material do sistema.
7. **Formas.** A barra de progresso é uma cápsula e o "+" do widget é um
   círculo; o brand book pede raio de até 8 px e nunca pílula. A barra tem 4 pt
   de altura, então raio 2 fica igual a olho. O "+" circular é o costume do
   widget no macOS; sugestão de manter.
8. **Frases a ajustar ao tom impessoal:** a descrição do widget ("Quanto você já
   bebeu hoje…"), a confirmação "Deseja realmente remover uma garrafa?", e o
   rótulo "Ajustes" em caixa alta.

Os contrastes acima foram calculados sobre cores amostradas das capturas em
`design/states/`. O painel real usa material translúcido, então os valores são
aproximados e devem ser refeitos com as cores finais.

## Restrições

- Sem Xcode e sem catálogo de assets: o ícone entra como `.icns` pronto em
  `Resources/`, e qualquer imagem do painel entra como arquivo copiado pelo
  `build.sh` ou desenhada em código.
- Sem dependência nova no app.
- O painel tem 250 pt de largura e não deve crescer.
- O widget é de tamanho pequeno (`systemSmall`) e, com outra janela em foco, o
  macOS o reduz a tons de claro: a identidade não pode depender só de cor.
- Tema claro e escuro seguem o sistema; o app não fixa tema.

## Decisões abertas para a sessão de design

- Grafia do logo com nome de duas palavras: "√water-tracker", "√water tracker"
  ou outra forma. O finance tem uma palavra só.
- Gralha ou desenho próprio no ícone (sugestão 1).
- Se o crédito leva a raiz antes de "vleineker". O brand book registra essa
  dúvida como aberta.
- O brand book só tem regras para app web. Falta uma seção para app nativo de
  macOS: o que segue o sistema e o que segue a marca.

## Entregáveis esperados para este app

- SVG do ícone no molde, mais os tamanhos para o `.icns`.
- SVG do logo, claro e escuro, com texto em contorno.
- Valores de cor para destaque, água do widget e rótulo do botão, por tema, com
  o contraste calculado.
- Forma comum do aviso de versão nova e do crédito, com o texto exato.
- Comparação lado a lado do antes e do depois, em imagem, para a escolha final.

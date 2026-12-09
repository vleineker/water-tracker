# Identidade visual: Water Tracker — instruções para aplicar

Para a sessão de código do water-tracker. Fonte do ícone nesta pasta:
`icon-app_v1.svg`. O app se chama Water Tracker; o nome Gota sai (pull
request 14).

## O que fazer neste app

1. **Ícone do app.** Substituir `Resources/AppIcon.icns` pelo gerado de
   `icon-app_v1.svg` (gota branca com a bolha em laranja). Sai o degradê e a
   sombra do ícone atual.
2. **Logo.** Gerar "√water" (claro e `-dark`). Vai no topo do painel, no lugar
   do texto "Gota", com 20 pt de altura, e no topo do README.
3. **Barra de menus.** Fica como está: a gota template que enche.
4. **Aviso de versão.** Manter o comportamento. Texto `Nova versão X
   disponível`, sem o símbolo `arrow.down.circle`, na cor de destaque, logo
   acima do crédito.
5. **Crédito.** `um app vleineker` como última linha do painel, em `.caption`,
   abrindo o site.
6. **Destaque.** Trocar o azul do sistema por `#1d69b5` (claro) e `#8ccfff`
   (escuro) em `Color.waterTrackerAccent`. No escuro, o rótulo do botão principal fica
   preto.
7. **Widget.** Água em `#1D69B5`, texto branco, fundo `#191b20`. Recalcular o
   contraste da legenda com as cores finais.
8. **Frases.** Ajustar ao tom impessoal: a descrição do widget, a confirmação
   de remover garrafa (verbo no botão, sem "Deseja realmente") e "Ajustes" sem
   caixa alta.
9. **README.** Bloco comum: logo, linha de crédito, frase do app.

## O que não muda

- Fonte do sistema no painel e no widget; fundo do painel no material do
  sistema; painel com 250 pt.
- O "+" circular do widget e a barra de progresso de 4 pt ficam.

## Gerar o .icns

```sh
# a partir de um PNG de 1024 exportado do SVG
mkdir AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s icon-1024.png --out AppIcon.iconset/icon_${s}x${s}.png
  sips -z $((s*2)) $((s*2)) icon-1024.png --out AppIcon.iconset/icon_${s}x${s}@2x.png
done
iconutil -c icns AppIcon.iconset -o Resources/AppIcon.icns
```

## Molde comum aos quatro apps

Decidido em 2026-12-01, na sessão de design.

### Nome e logo

| Logo | Repositório e nome do app instalado |
| --- | --- |
| √battery | battery-bar |
| √dock | dock-gesture |
| √water | water-tracker (Water Tracker; o nome Gota sai) |
| √finance | finance-app |

- O logo é a raiz da família sobre o nome curto, em minúsculas.
- A raiz aparece só no logo. Nunca no ícone, no crédito nem na barra de menus.
- Gerar o SVG com `design-system/tools/build-logo.py`, no repositório
  `vleineker-site`, acrescentando a entrada da palavra. Saídas: variante clara
  e `-dark`, com o texto em contorno (o app não embute fonte).
- Cores do logo: nome em `ink` (`#111113` claro, `#ededee` escuro); teto em
  `accent` (`#1d69b5` claro, `#8ccfff` escuro).
- O logo do canvas é esboço de proporção. O arquivo que vale é o do gerador.

### Ícone do app (rota "cor cheia")

- Fundo azul `#1D69B5` chapado. Sem degradê, sombra ou contorno.
- Desenho em branco `#FFFFFF`, formas cheias, no máximo duas.
- Um ponto laranja `#E8622A` por ícone.
- Grade de 64: o desenho ocupa 38 de 64, centrado.
- Forma de fora: o quadrado arredondado do macOS (824 em tela de 1024, raio
  185). É uma das duas exceções ao teto de 8 px de raio do design system; a
  outra é a ilha do lembrete, abaixo.

### Ilha do lembrete

- Segunda exceção ao teto de 8 px de raio (decisão de 2026-12-08), porque imita
  o Dynamic Island: a forma compacta é pílula (raio = altura ÷ 2) e a expandida
  usa raio 24.
- Raio de dentro = raio de fora − padding: com padding 14, o botão cheio fica
  com raio 10.
- Fundo sempre preto, acento `#8ccfff` com rótulo preto, ponto laranja
  `#E8622A` na gota da meta batida.

### Barra de menus

- Imagem template de uma cor só, pintada pelo macOS. Sem cor da marca.

### Aviso de versão nova

- Texto exato: `Nova versão X disponível`, com X sem o "v" (ex.: `1.3`).
- Uma linha, só texto, sem símbolo colorido. Fica logo acima do crédito.
- Só aparece quando há release mais nova. O clique abre a página da release.
- Nos apps nativos: consulta à última release do GitHub no máximo uma vez a
  cada 24 horas, calada em erro. Referência: `Sources/UpdateChecker.swift` do
  water-tracker.

### Crédito

- Texto exato: `um app vleineker`, abrindo <https://vleineker.com>.
- Última linha do app: pé do painel ou da janela, ou acima de "Sair" no menu.
- No README, logo abaixo do logo: `Um app [vleineker](https://vleineker.com).`
  seguido da frase do que o app faz.

### Cor, tipografia e voz

- Nativos: fonte do sistema, com algarismos de largura fixa nos números. A
  Instrument Sans fica só no logo.
- Destaque, onde o app usa um: `#1d69b5` no claro e `#8ccfff` no escuro. Sobre
  botão cheio em céu (`#7CC4FF`), rótulo preto `#000000`.
- Texto impessoal, verbo primeiro, sem exclamação e sem emoji. Dado ausente é
  "—".

### README (bloco comum)

```html
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="design/logo-dark.svg">
  <img src="design/logo.svg" alt="NOME" height="40">
</picture>
```

### Limites desta entrega

- Os ícones não foram renderizados nem testados a 16 px num contexto real.
  Conferir no Finder antes de fechar; se o ponto laranja sumir a 16 px, o
  desenho branco precisa ler sozinho.
- Valores de cor lidos de `tokens.json` do design system em 2026-12-01.
- Pendente no design system (`vleineker-site`): regra de ícone de app, crédito
  sem a raiz no `AppCredit`, entradas novas no `build-logo.py`.

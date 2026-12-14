# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/),
versionamento conforme [SemVer](https://semver.org/lang/pt-BR/).

## [Não lançado]

## [1.9.2] — 2026-12-14

### Otimizado

- **Redução drástica de CPU em repouso (de ~9,9% para ~0,0%).**
  - Desabilitado o recálculo contínuo de Auto Layout (`sizingOptions = []`) nos `NSHostingView` dos overlays de frame fixo (`SideDockOverlay`, `NotchOverlay`, `DesktopPetOverlay`) e pausados os ícones do rail/notch (`ClaudeMascot`, `AntigravityIcon`) quando em repouso.
  - Rastreamento de janelas em `ActiveWindowTracker` otimizado para consultar apenas a janela acoplada (`.optionIncludingWindow`), guiado por notificação de troca de app (`NSWorkspace.didActivateApplicationNotification`) em vez de varreduras duplas frequentes.
  - Renderização `Canvas` otimizada com agrupamento por opacidade + `.drawingGroup()` em `DotMatrixBackground`, paths pré-computados em `ClaudeMascot`, batching de pixels por cor e taxa de quadros adaptativa em `PixelMascotSprite` (`1.0s` em repouso, respeitando Low Power Mode).
  - Física do mascote com cadência adaptativa (`1/24s` em movimento, `0.50s` parado, `1.0s` em janela acoplada) e throttle de eventos `mouseMoved`.
  - Telemetria detalhada do Mac (`MemoryMonitor`) sob demanda (`beginDetailedView`/`endDetailedView`), eliminando spawns de `/bin/ps`, disco e rede quando popover/callout/notch estão fechados.
  - Liberação imediata de `contentViewController` ao fechar Popover, Callout, Estúdio do Mascote e Lembretes, além de remoção de timers ociosos em `MascotReminderStore` e `ClaudeActivityMonitor`.

## [1.7.0] — 2026-12-10

### Adicionado

- **Dock em 4 bordas & multi-monitor (`Borda da tela`).** O dock de status
  (`SideDockOverlay`) agora pode ficar na lateral direita, lateral esquerda,
  **topo central** ou **base inferior** de qualquer monitor conectado. Arraste
  para qualquer borda ou monitor (com encaixe magnético no centro horizontal e
  pílula de destino) ou use **Posição do dock**, **Mover status para próxima
  tela** e **Tela do status** no menu.
- **Telemetria completa do MacBook.** Novo anel dedicado de **CPU** no dock e
  card **Métricas do Mac** no painel com CPU % (Usuário/Sistema, núcleos, Load
  average e gráfico sparkline ao vivo), RAM + Swap + Pressão de memória, Disco
  (usado/livre), Bateria (nível, carregamento e tempo restante via `IOKit.ps`),
  Estado térmico e Uptime — também refletidos no rodapé do notch.
- **Mascote multi-monitor, bolha de atividade, modo quieto e pendurar no topo.**
  - Balão rico ao vivo com ícone, indicador pulsante, cronômetro e detalhe;
  - Arraste o mascote entre monitores com pílula de destino e pouso de paraquedas;
  - Opção **Ficar quieto** no menu e no Estúdio do Mascote;
  - Arraste ou fixe no topo (**Grudar no topo**): ele segura com os braços
    levantados piscando os olhos e balançando as patinhas, com timer
    parametrizado (padrão 10 min) que exibe contagem regressiva de 5s e salta
    de paraquedas.
- **Lembretes de atividade parametrizados & hover.** Nova janela obsidian
  **Lembretes do mascote** com tempo de checagem configurável (padrão 30 min),
  soneca configurável, notificação opcional do macOS, pergunta automática do
  mascote (*"Já terminou?"*) com comemoração ao concluir e card de hover ao
  passar o mouse sobre o mascote listando tarefas em aberto.
- **Interação física do mascote com o dock de status.** Ao caminhar até o dock
  na base ou na lateral, o mascote pula e senta na ponta por 2 minutos
  balançando as perninhas; se o dock for movido/ocultado ou se você derrubá-lo,
  ele cai no chão e fica bravo (`💢`, fumacinha e balão rabugento).

### Corrigido

- Removido o flash rápido de foguete ao dar clique simples no mascote.
- Corrigida linha duplicada em `Resources/pt-BR.lproj/Localizable.strings`.

## [1.6.0] — 2026-12-10

### Adicionado

- **Mascote na tela (`Mascote na tela`).** O mascote em pixel art do Claude
  caminha pela base da tela, pode ser arrastado (abrindo um paraquedas ao ser
  solto no ar) e reage ao vivo ao Claude Code:
  - **Codando** com caneca de café fumegante e laptop;
  - **Pensando / Cozinhando** (frigideira com faíscas quando com chapéu de chef) e **Investigando** com lupa;
  - **Perguntas e permissões:** abre um balão popup acima da cabeça com botão
    "Ir para o Claude";
  - **Subagentes:** delega com varinha mágica e invoca mini-robôs retrô CRT
    caindo de paraquedas em `SubagentStart` / `SubagentStop`;
  - **Comemorando:** aciona o lançamento de um foguete com controle remoto ao
    concluir (`Stop`).
- **Estúdio do Mascote (`Personalizar mascote…`).** Janela escura obsidian com
  palco ao vivo, botões de aleatorizar/resetar e guarda-roupa em 4 abas:
  10 cores do corpo, 15 chapéus/acessórios, 8 óculos/visores, 14 extras/trajes/veículos
  (Skate, Carro F1, Barco Viking, Jaleco, Coração, Futebol, Faísca, Laço, Capa,
  Mochila, Cachecol, Gravata e Corrente) e 10 combos prontos.
- **Ponte com Hooks do Claude Code (`--hook`).** Opção no menu e no Estúdio
  para conectar/desconectar os hooks oficiais em `~/.claude/settings.json`
  (com backup automático e preservação dos hooks existentes).

## [1.5.0] — 2026-12-10

### Adicionado

- **Google Antigravity.** Leitura oficial das cotas via `agy usage --json`
  (Antigravity CLI), com suporte no painel, no card expandido do notch, na
  lateral direita e no `--dump`. Controlado no menu em "Mostrar Google
  Antigravity".
- **Modo Lateral direita ("Side dock").** Novo submenu **Modo de exibição**
  (`Barra de menus` / `Notch` / `Lateral direita`): faixa preta fundida à borda
  direita da tela com curvas côncavas, anéis circulares por serviço, card
  flutuante ao passar o mouse em cada anel e alça inferior arrastável para
  ajustar e salvar a posição vertical (clique abre as opções). Funciona em
  qualquer monitor, com ou sem notch.
- **Micro-animações nos ícones.** Loop em pixel art no mascote do Claude
  (piscada, passinhos e saltinho) e levitação com centelha orbitando no ícone
  do Google Antigravity (respeitando Reduzir Movimento).

### Alterado

- **Redesign do notch expandido e do popover.** Superfície escura fosca com
  textura dot-matrix, anéis circulares lado a lado (Claude em laranja `#D77757`,
  Antigravity em verde-menta `#34D399` e memória RAM em âmbar `#F5B73B`) e barra
  tátil em cápsula para a memória do Mac.

## [1.4.0] — 2026-12-10

### Adicionado

- **Uso de memória do Mac no notch.** Nova orelha à esquerda do notch mostrando
  o percentual de RAM em uso (fórmula do Monitor de Atividade: App + Residente +
  Compactada) com cor que reage à pressão de memória do sistema, além de uma
  barra com o detalhe em GB no card expandido. Pode ser ligado ou desligado pelo
  menu em "Mostrar memória do Mac no notch".

## [1.3.1] — 2026-10-30

### Alterado

- Com duas contas, o painel mostra o e-mail de cada uma no lugar de "Conta 1" e
  "Conta 2", que ficam só enquanto o e-mail não chega.

## [1.3.0] — 2026-10-26

### Adicionado

- **Segunda conta Claude.** "Adicionar segunda conta…" no menu faz o login de
  outra conta e o painel passa a mostrar o uso das duas ("Conta 1" e
  "Conta 2"). Por padrão continua uma conta só; o ícone e os avisos de 80%/95%
  seguem a conta 1.

### Corrigido

- "100%" desalinhava: o número quebrava na orelha do notch, empurrava as barras
  no card e era cortado no ícone da barra de menus. Os espaços agora cabem o
  texto mais largo.

## [1.2.0] — 2026-10-25

### Adicionado

- **Uso no notch do MacBook.** Opção "Mostrar no notch" no menu: o mascote do
  Claude Code e a porcentagem da sessão ficam à direita do notch, no lugar do
  ícone da barra de menus. Com o mouse parado em cima, desce um card no estilo
  Live Activity com a sessão em barras, a contagem até o reset e a semana.
  Clique abre o painel e clique direito abre o menu. Sem tela com notch, o
  ícone da barra volta sozinho.

### Alterado

- **Laranja do Claude Code (#D77757) como cor única do uso**, no painel, no
  ícone e no notch, no lugar do verde/amarelo/laranja/vermelho por nível. Os
  avisos de 80% e 95% continuam por notificação.

## [1.1.0] — 2026-10-25

### Adicionado

- **Login próprio ("Entrar com Claude…").** O app faz o login OAuth (PKCE,
  o mesmo fluxo do `claude auth login`) e não depende mais do Claude Code
  instalado. O token fica em
  `~/Library/Application Support/ClaudeStatusBar/token.json` (`0600`) e é
  renovado sozinho. Isso também acaba com os pedidos recorrentes do keychain:
  o CLI regrava o item dele a cada refresh e o "Sempre permitir" se perdia.
  O token do Claude Code continua como alternativa para quem não entrou pelo app.

## [1.0.13] — 2026-10-21

### Alterado

- **Distribuição em `.zip`.** A Release passa a publicar
  `ClaudeStatusBar-<versão>-macos.zip` (+ `.sha256`) no lugar do DMG, e a
  instalação pelo Terminal vira um bloco curto com `ditto -x -k`, sem montar
  imagem de disco. O `build-app.sh` ganhou a flag `--zip`; `--dmg` continua
  disponível para builds locais.
- O appcast do Sparkle aponta para o `.zip`.

### Removido

- `scripts/install.sh`: substituído pelo bloco de instalação do README.

## [1.0.12] — 2026-10-21

### Adicionado

- **Instalação em uma linha.** `scripts/install.sh` baixa o DMG da última
  Release, encerra a versão em execução, copia para `/Applications`, remove a
  quarentena e abre o app. `VERSION=vX.Y.Z` fixa uma versão específica.
- README com instalação rápida, passos manuais equivalentes e explicação da
  quarentena do Gatekeeper.

## [1.0.11] — 2026-08-26

### Corrigido

- **Pedido de autorização do keychain a cada refresh.** O token do Claude Code
  era relido do keychain em todo ciclo do timer (5 min por padrão); como o app
  é assinado ad-hoc, a ACL "Sempre Permitir" não gruda e o macOS voltava a
  perguntar de tempos em tempos. Agora o token fica em cache em memória e só é
  relido quando a API responde 401.

## [1.0.10] — 2026-08-26

### Adicionado

- **Instalador no DMG.** O disco agora traz `Instalar.command` e um
  `LEIA-ME.txt`. O script encerra a versão em execução, copia o app para
  `/Applications` (pedindo senha só quando precisa), remove a quarentena e
  abre o app.

### Corrigido

- **Falha ao instalar arrastando.** Como o app é assinado apenas ad-hoc,
  arrastar do DMG para Applications preservava o `com.apple.quarantine` e o
  macOS acusava "aplicativo danificado". O instalador resolve isso; o caminho
  manual com `xattr -dr` segue documentado.

## [1.0.9] — 2026-08-25

### Adicionado

- **Inglês e português.** A interface passou a ser localizada: inglês é o
  idioma base e o pt-BR vem como tradução, escolhidos pelo idioma do sistema.
  As datas e o countdown seguem o locale do usuário em vez de pt_BR fixo.
- **Estilo da barra de menus.** Novo submenu "Barra de menus" com quatro
  opções: anel, anel + porcentagem, só a porcentagem, e ponto.
- **Modo discreto.** "Discreto abaixo de" (25 / 50 / 75%) reduz o indicador a
  um pontinho esmaecido enquanto a sessão está longe do limite. O ícone nunca
  some de vez — continua clicável para abrir o painel e o menu.
- **Respeito ao Reduzir Movimento.** Com a opção ligada em Acessibilidade, o
  anel salta direto para o valor, para de pulsar em 95%, e as barras do painel
  perdem as animações de spring.
- **Auto-update com Sparkle.** Havendo atualização, o app baixa e instala
  sozinho, sem arrastar DMG. `scripts/make-appcast.sh` gera o `appcast.xml`
  assinado e o workflow de release o publica em `main`.

### Alterado

- "Avisar sobre novas versões" virou "Verificar atualizações automaticamente"
  e agora controla o agendamento do Sparkle.
- O aviso via API de releases do GitHub só entra em ação quando o Sparkle não
  está disponível (build sem chave pública EdDSA, ou execução sem bundle).

## [1.0.8] — 2026-08-25

### Adicionado

- Aviso de novas versões pelo sistema. O app consulta a última release
  pública do GitHub ao abrir e uma vez por dia; havendo versão mais nova,
  manda uma notificação (clicar abre a página de download) e mostra uma
  faixa "Versão X disponível" no topo do painel.
- Menu de opções ganhou "Avisar sobre novas versões" (ligado por padrão) e
  "Verificar atualizações", que vira "Baixar versão X" quando há novidade.
- Flag `--check-updates` imprime versão instalada, publicada e o veredito.

### Alterado

- Notificações agora aparecem como banner mesmo com o app em background e
  podem carregar um link, aberto ao clicar.

## [1.0.7] — 2026-08-25

### Adicionado

- Assinatura da **Cotia Labs** no app: rodapé do painel mostra
  "Claude Status por Cotia Labs" ao lado da versão, e o menu de opções ganhou
  um item que abre o repositório da Cotia Labs.
- `build-app.sh` aceita `SIGNING_IDENTITY`: com um Developer ID a assinatura
  sai com hardened runtime e timestamp; sem ele, continua ad-hoc como antes.
- Pipeline de release importa um certificado Developer ID para uma keychain
  temporária quando os secrets `SIGNING_CERTIFICATE_P12`,
  `SIGNING_CERTIFICATE_PASSWORD` e `SIGNING_IDENTITY` existem. Sem secrets,
  o build segue ad-hoc.

## [1.0.6] — 2026-08-25

### Corrigido

- Popover continuava abrindo ~115 pt abaixo do menu bar. A causa era o
  `contentSize` do `NSPopover`: sem valor explícito ele vale 320x320, e o
  AppKit posiciona o painel para esse tamanho antes do SwiftUI encolher a
  view. Agora o `NSHostingController` usa `sizingOptions = .preferredContentSize`
  e o `contentSize` é atualizado a partir do `fittingSize` antes de cada
  abertura. Medido em runtime: o topo do painel encosta no menu bar.
- Anel da barra de menus mostrava a janela mais cheia, que costuma ser a
  semanal. Passa a mostrar a **sessão atual** (janela de 5 horas), com
  fallback para a semanal em planos que não reportam sessão. Os avisos de
  80% e 95% seguem olhando a janela mais próxima do limite, qualquer que seja.
- Tooltip da barra agora identifica a janela: "Sessão atual: 5% usado".

## [1.0.5] — 2026-08-25

### Adicionado

- Licença do projeto: código aberto para uso não comercial, sob a
  [PolyForm Noncommercial License 1.0.0](LICENSE.md), com nota de copyright
  no `Info.plist` e seção de licença no README.
- Item "Licença: uso não comercial" no menu de opções, abrindo o texto.

## [1.0.4] — 2026-08-25

### Adicionado

- Versão do app no rodapé do painel e no topo do menu de opções, lida do
  `Info.plist` (`CFBundleShortVersionString`, com o número do build do CI
  quando houver).
- Flag `--version` no executável.

## [1.0.3] — 2026-08-25

### Corrigido

- Popover abria distante do topo da tela. O medidor era uma `NSView` dentro do
  botão do status item e o `button.frame` era sobrescrito a cada render, então
  o AppKit ancorava o popover numa geometria errada. Agora o medidor é
  desenhado como `NSImage` e atribuído a `button.image`: sem subview, sem
  mexer em frames, e o popover encosta no menu bar como nos demais apps.

### Alterado

- Clique passa pelo `target/action` do próprio botão, com
  `sendAction(on: [.leftMouseUp, .rightMouseUp])`; botão direito e Ctrl+clique
  seguem abrindo o menu de opções.

## [1.0.2] — 2026-08-25

### Adicionado

- Ícone do app (`logo.icns`), embutido no bundle como `AppIcon.icns` e usado
  também como ícone do volume do DMG.

## [1.0.1] — 2026-08-25

### Corrigido

- Posição do popover ajustada para apontar corretamente para a borda inferior do ícone da barra de menus.

## [1.0.0] — 2026-08-25

Primeira versão.

### Adicionado

- Widget de barra de menus com anel animado mostrando a janela de uso mais
  apertada do plano, com easing até o novo valor e pulsação acima de 95%.
- Painel com uma barra animada por janela — sessão de 5 horas, semanal de todos
  os modelos, e as semanais de Opus e Sonnet quando o plano as retorna — com
  percentual em `contentTransition(.numericText())`.
- Contador "Reinicia em 2 h 46 min" atualizado a cada segundo, virando data
  absoluta ("Reinicia sáb., 11:00") para janelas distantes.
- Leitura do uso via `GET /api/oauth/usage` com o token OAuth local
  (`~/.claude/.credentials.json`, com fallback para o keychain).
- Status da plataforma no rodapé, vindo de `status.anthropic.com`.
- Notificações locais ao cruzar 80% e 95%, rearmadas quando a janela reinicia.
- Opções: intervalo de atualização (1 / 5 / 15 / 30 min), porcentagem na barra,
  avisos de limiar e abrir no login (`SMAppService`).
- `--dump` para imprimir as janelas no terminal sem abrir a interface.
- `build-app.sh` com `--universal`, `--dmg` e `--install`; DMG universal
  (arm64 + x86_64) publicado pelo pipeline do GitHub Actions.

### Notas

- O endpoint de uso não é oficial e pode mudar sem aviso.
- Proteções contra o 429 do endpoint: `User-Agent` no formato do CLI, intervalo
  mínimo de 60 s entre chamadas, backoff que respeita `Retry-After` até 15 min,
  e painel que mantém os últimos números bons quando um refresh falha.
- O app é assinado apenas ad-hoc; não é notarizado.

[Não lançado]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.6...HEAD
[1.0.6]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.5...v1.0.6
[1.0.5]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.4...v1.0.5
[1.0.4]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.3...v1.0.4
[1.0.3]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.2...v1.0.3
[1.0.2]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/Cotia-Labs/ClaudeStatusBar/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Cotia-Labs/ClaudeStatusBar/releases/tag/v1.0.0

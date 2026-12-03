# Elemental Clash: duelo tático de cartas (Flutter + Firebase)

Jogo mobile multiplayer para 2 jogadores, com sincronização em tempo real via **Cloud Firestore**, identificação via **Firebase Anonymous Auth** e observabilidade via **Firebase Crashlytics**. Tudo cabe no plano gratuito **Spark**, sem servidor próprio e sem Cloud Functions.

---

## 1. O jogo e a arquitetura

### Regras
| Item | Valor |
|---|---|
| HP inicial | 100 (máximo 100) |
| Mão | 4 cartas aleatórias; a carta jogada é trocada por uma nova |
| Vantagens | 🔥 Fogo > 🌿 Planta · 💧 Água > 🔥 Fogo · 🌿 Planta > 💧 Água |
| Ataque com vantagem | 30 de dano (crítico) |
| Ataque em desvantagem | 8 de dano |
| Mesmo elemento | 15 de dano para cada |
| Ataque contra 🛡️ Escudo | 5 de dano; o Escudo regenera 5 HP |
| Escudo x Escudo | ambos regeneram 10 HP |
| Fim de jogo | HP de alguém = 0 → vitória/derrota; os dois zerados juntos → empate; após 20 rodadas → vence quem tem mais HP (igual = empate); abandono = vitória do oponente |

A cada rodada os dois escolhem uma carta em segredo e tocam em **Confirmar**. Quando os dois confirmam, as cartas são reveladas ao mesmo tempo.

### Documento da sala (`rooms/{CODIGO}`)
```json
{
  "code": "K9P2",
  "status": "playing",            // waiting | playing | finished
  "phase": "choosing",            // choosing | revealing
  "round": 3,
  "hostId": "uidA", "guestId": "uidB",
  "playerIds": ["uidA", "uidB"],
  "players": {
    "uidA": { "name": "Ana",  "hp": 70, "hand": ["fire","shield","water","plant"] },
    "uidB": { "name": "Beto", "hp": 85, "hand": ["plant","plant","fire","water"] }
  },
  "commits": { "uidA": "9f2c…sha256" },           // só o HASH da escolha
  "reveals": {},                                    // {uid: {card, salt}} na fase revealing
  "lastRound": { "round": 2, "cards": {"uidA":"water","uidB":"fire"},
                 "damage": {"uidA":8,"uidB":30}, "heal": {"uidA":0,"uidB":0},
                 "description": "Água vence Fogo! Crítico de 30…" },
  "log": ["R2: Ana jogou Água, Beto jogou Fogo. …"],
  "winnerId": null, "endReason": null,             // uid | 'draw' ; 'hp' | 'maxRounds' | 'abandon'
  "rematch": {}, "leftIds": [],
  "createdAt": "<serverTimestamp>", "updatedAt": "<serverTimestamp>"
}
```

### Como a escolha fica oculta (commit-reveal)
Sem servidor, qualquer coisa gravada na sala pode ser lida pelos dois clientes. Por isso a carta **nunca** é gravada em texto durante a escolha:

1. **Commit:** o jogador escolhe a carta, o app gera um `salt` aleatório (16 bytes, `Random.secure`) que fica **só na memória** e grava `commits.uid = SHA-256("CODIGO|rodada|uid|carta|salt")`. Sem o salt não dá para testar as 4 cartas possíveis contra o hash.
2. Quando o **segundo** commit chega, a mesma transação muda `phase` para `revealing`.
3. **Reveal:** cada app, ao ver `revealing`, grava automaticamente `{card, salt}`.
4. Quem revelar **por último** resolve a rodada na mesma transação: confere os dois hashes (impede trocar de carta depois), confere se a carta estava na mão, calcula dano e cura, renova as mãos, limpa `commits`/`reveals` e avança a rodada ou encerra a partida.

Todas as escritas usam `runTransaction`: se os dois clientes escrevem ao mesmo tempo, o Firestore repete a transação que perdeu já com os dados novos. É isso que impede jogadas duplicadas e resoluções em dobro.

---

## 2. Estrutura e dependências

```
elemental_clash/
├── pubspec.yaml
├── firestore.rules                  # regras de segurança do Firestore
├── android_config/                  # trechos Gradle de referência
├── lib/
│   ├── main.dart                    # Firebase + Crashlytics + Provider
│   ├── firebase_options.dart        # GERADO pelo flutterfire configure
│   ├── game/game_rules.dart         # regras puras (testáveis)
│   ├── models/card_type.dart        # enum das cartas
│   ├── models/room.dart             # Room, PlayerState, RoundResult
│   ├── services/auth_service.dart   # login anônimo
│   ├── services/room_service.dart   # lobby, commit-reveal, revanche, saída
│   ├── services/crashlytics_service.dart
│   ├── providers/game_controller.dart  # ChangeNotifier (stream → UI)
│   ├── screens/home_screen.dart     # lobby
│   ├── screens/game_screen.dart     # espera, mesa, resultado
│   ├── screens/debug_screen.dart    # painel do Crashlytics
│   └── widgets/ (element_card, hp_bar, how_to_play_dialog)
└── test/game_rules_test.dart
```

Dependências (últimas versões estáveis no pub.dev em dez/2026): `firebase_core ^5.2.0`, `firebase_auth ^7.1.0`, `cloud_firestore ^7.1.0`, `firebase_crashlytics ^6.0.1`, `provider ^6.1.5`, `crypto ^3.0.6`. Requer Flutter com Dart ≥ 3.6.

**Gerenciamento de estado:** escolhi **Provider** com um único `GameController` (ChangeNotifier). Ele assina o `snapshots()` da sala e chama `notifyListeners()`; as telas usam `context.watch`/`select`. É a forma mais direta de ligar um stream do Firebase à UI sem código gerado.

---

## 3. Configuração do Firebase e do Crashlytics

### 3.1 Criar o projeto Flutter e copiar os arquivos
```bash
flutter create --org com.example --platforms android elemental_clash
# copie lib/, test/, pubspec.yaml e firestore.rules deste pacote por cima
cd elemental_clash
flutter pub get
```

### 3.2 Console do Firebase (https://console.firebase.google.com)
1. **Criar projeto** (Analytics é opcional).
2. **Authentication › Método de login › Anônimo › Ativar.**
3. **Firestore Database › Criar banco** (modo produção, região `southamerica-east1`). Depois, em **Regras**, cole `firestore.rules` e clique em **Publicar**.
4. **Crashlytics:** abra o menu uma vez. O painel fica ativo quando o primeiro evento chegar.

### 3.3 FlutterFire CLI
```bash
npm install -g firebase-tools        # se ainda não tiver
firebase login
dart pub global activate flutterfire_cli
# (garanta que ~/.pub-cache/bin está no PATH)

flutterfire configure --project=<ID_DO_SEU_PROJETO> --platforms=android
```
Esse comando:
- registra o app Android (`com.example.elemental_clash`) no projeto;
- gera `lib/firebase_options.dart` e `android/app/google-services.json`;
- adiciona os plugins Gradle `com.google.gms.google-services` e `com.google.firebase.crashlytics`.

Rode `flutterfire configure` de novo sempre que adicionar um plugin Firebase ou mudar o package name.

### 3.4 Ajustes nativos Android (conferir depois do configure)
Projetos novos usam Kotlin DSL. Os plugins ficam declarados em `android/settings.gradle.kts`, e não mais em `android/build.gradle`. Veja `android_config/`:

- `android/settings.gradle.kts`: no bloco `plugins`, `id("com.google.gms.google-services") version "4.4.2" apply false` e `id("com.google.firebase.crashlytics") version "3.0.2" apply false`. Se o configure escrever versões mais novas, mantenha as dele.
- `android/app/build.gradle.kts`: `id("com.google.gms.google-services")` e `id("com.google.firebase.crashlytics")` no `plugins`, e **`minSdk = 23`** (exigido pelo `firebase_auth`).
- `AndroidManifest.xml` (main): `<uses-permission android:name="android.permission.INTERNET"/>` para o build release.
- Para projetos em Groovy ou com `buildscript` antigo, use `android_config/groovy_equivalente.txt`.

### 3.5 Rodar com 2 jogadores
```bash
flutter emulators --launch <emulador1>   # e um segundo AVD
flutter devices
flutter run -d emulator-5554
flutter run -d emulator-5556             # em outro terminal
```
Cada emulador ganha um UID anônimo diferente. Um celular físico + um emulador também funciona.

### 3.6 Testes de regra
```bash
flutter test
```

---

## 4. Onde está cada requisito no código

| Requisito | Arquivo |
|---|---|
| Inicialização do Crashlytics (`FlutterError.onError`, `PlatformDispatcher.instance.onError`) | `lib/main.dart` |
| Criar sala com código curto (4 caracteres, sem 0/O/1/I) | `RoomService.createRoom` |
| Entrar pelo código | `RoomService.joinRoom` |
| Escolha oculta e revelação simultânea | `commitCard` / `revealCard` (commit-reveal) |
| Bloqueio de jogada duplicada na mesma rodada | validação em `commitCard` + botão desabilitado (`canPlay`) |
| Barras de HP animadas, rodada, última jogada, histórico | `hp_bar.dart`, `game_screen.dart` |
| Modal "Como Jogar" com tabela de vantagens | `how_to_play_dialog.dart` |
| Vitória / derrota / empate, revanche, voltar ao menu | `GameRules.decideWinner`, `_ResultOverlay`, `requestRematch` |
| Painel de debug (ícone de inseto no lobby) | `debug_screen.dart` |
| Breadcrumbs em criar/entrar/confirmar/resolver/finalizar | `GameController` (`_crash.log`) |
| `setCustomKey` com sala, status, fase, rodada e HP | `CrashlyticsService.setGameContext` |

---

## 5. Roteiro de apoio para a apresentação

### Estado multiplayer compartilhado
- **Uma única fonte da verdade:** o documento `rooms/{código}` no Firestore. Os dois apps só **leem** esse documento por stream (`snapshots()`) e **escrevem** por transação. Nenhum cliente guarda o estado oficial localmente.
- **Consistência:** cada ação (entrar, confirmar, revelar, revanche, sair) roda em `runTransaction`, que lê, valida (status, fase, rodada, se já jogou) e escreve de forma atômica. Em conflito, o Firestore repete a transação com o dado mais novo. Por isso só **uma** transação consegue resolver cada rodada.
- **Segredo sem servidor:** o esquema *commit-reveal* com SHA-256 + salt. O oponente vê que você confirmou, mas não qual carta. Na revelação, o hash prova que ninguém trocou de carta.
- **Identidade:** o UID do login anônimo identifica cada instância e é usado nas regras de segurança e no Crashlytics (`setUserIdentifier`).
- **Limitações conhecidas** (bom mencionar): se o app for fechado entre confirmar e revelar, o salt se perde, e o jogador pode sair da sala (desistência). Sem Realtime Database, também não há detecção automática de desconexão (`onDisconnect`).

### Crash x Erro Não Fatal x Log
| | Como acontece no código | O que o console mostra |
|---|---|---|
| **Crash (fatal)** | `FirebaseCrashlytics.instance.crash()` no painel de debug; erros do framework via `recordFlutterFatalError`; erros assíncronos não tratados via `PlatformDispatcher` (`fatal: true`) | Aba **Crashes**: stack trace, dispositivo/SO, versão do app, % de usuários sem crash, chaves e logs anteriores. O crash nativo encerra o app e o relatório só sobe **na próxima abertura**. |
| **Erro Não Fatal** | `recordError(e, stack, fatal: false)` no `CrashlyticsService.recordNonFatal`, usado em falhas de rede/transação e no botão de teste | Aba **Non-fatals**: o mesmo nível de detalhe (stack trace, `reason`, chaves como `room_id`, `round`, `round_phase`, `my_hp`), mas o app **continua rodando**. Erros esperados de regra (sala cheia, código inválido) viram só log, sem relatório. |
| **Evento / Log (breadcrumb)** | `FirebaseCrashlytics.instance.log("Sala criada: K9P2")` em criar sala, entrar, confirmar carta, resolver rodada e finalizar | Não gera relatório sozinho. Aparece na aba **Logs** de um crash ou erro, em ordem cronológica, e mostra **o que o jogador fez antes do problema**. |

**Demonstração sugerida:** jogue 2–3 rodadas → abra o 🐞 → "Erro não fatal" → "Crash fatal" → reabra o app → mostre no console o evento com as chaves `room_id`/`round` e a trilha de logs ("Sala criada…", "Carta confirmada…", "Rodada 2 resolvida…").

# Elemental Clash — Resumo e roteiro de apresentação

**Integrantes:** _(preencher: nome completo de cada aluno)_
**Disciplina:** Programação Mobile — Projeto Final (atividade principal)

## 1. Conceito, regras e tecnologia
Duelo de cartas para 2 jogadores (Fogo, Água, Planta e Escudo). Regras completas na seção 1 do `README.md`.
- **Flutter** (Android) + **Provider** para estado.
- **Firebase Authentication (login anônimo):** identifica cada instalação com um UID único; é o "autenticador" do app.
- **Cloud Firestore:** banco em tempo real. Cada sala é um documento e os dois aparelhos o escutam com `snapshots()`, então toda jogada aparece nos dois na hora.
- **Firebase Crashlytics:** monitoramento de crashes e erros não fatais.
- Tudo no plano gratuito (Spark), sem backend próprio.

## 2. Como o estado multiplayer é compartilhado
- Sala = documento `rooms/{CÓDIGO}`; entra-se pelo código de 4 caracteres.
- Escritas via `runTransaction`: se os dois escrevem juntos, o Firestore repete a transação perdedora, o que evita jogada duplicada.
- **Commit-reveal:** a carta escolhida vai como hash SHA-256 (com salt) e só é revelada quando os dois confirmam, para que ninguém veja a jogada do outro antes.
- Regras de segurança em `firestore.rules`.

## 3. Roteiro da demonstração
1. Mostrar conceito e regras (botão "Como Jogar").
2. Abrir 2 emuladores (ou 1 celular + 1 emulador). No Firebase Console > Authentication > Usuários, mostrar os 2 UIDs anônimos.
3. Aparelho A: **Criar Sala**. Aparelho B: **Entrar na Sala** com o código.
4. Jogar até o fim (HP zerado ou 20 rodadas). Mostrar o Firestore Console atualizando a sala em tempo real.
5. Crashlytics: ícone de inseto no lobby, depois **erro não fatal** e **crash forçado**. Reabrir o app e, no Console > Crashlytics, mostrar tipo do erro, horário, versão do app, stack trace, chaves (`room_id`, `round`, `my_hp`...) e logs (breadcrumbs). O relatório pode levar alguns minutos para aparecer: dispare antes da apresentação.
6. Explicar:
   - **Crash:** falha fatal que fecha o app.
   - **Erro não fatal:** exceção tratada; o app continua, mas o erro é enviado.
   - **Evento de uso (Analytics):** registra ações do usuário, não falhas; não substitui o Crashlytics.

## 4. Checklist antes de apresentar
- [ ] Authentication > Método de login > **Anônimo** ativado
- [ ] Firestore criado e `firestore.rules` publicadas
- [ ] Pelo menos 1 erro não fatal e 1 crash já visíveis no Console
- [ ] Os 2 dispositivos com internet

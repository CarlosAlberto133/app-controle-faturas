# Acerta

App Android de finanças pessoais feito em **Flutter** com **Supabase**. Ele controla:

- **Cartões de crédito:** o seu cartão e os de outras pessoas, como "cartão da mãe". Mostra as compras de cada fatura e para quem foi cada compra.
- **Dinheiro:** salário, pix, débito, boletos e saldo atual.

Cada pessoa entra com a conta Google e vê apenas os próprios dados.

---

## O que o app faz

### Cartão de crédito
- **Vários cartões**, cada um com dia de fechamento, dia de vencimento e limite. Um cartão pode ser seu ou de outra pessoa.
- **Compras à vista ou parceladas.** As parcelas aparecem sozinhas nas faturas seguintes (2/10, 3/10…).
- **Compra já em andamento:** dá para cadastrar uma compra que está, por exemplo, na parcela 4 de 10. As parcelas anteriores contam como pagas.
- **Para quem foi:** cada compra pode ser dividida entre várias pessoas. A tela mostra quem deve quanto em cada fatura.
- **Marcar como pago:** compra por compra, por pessoa, ou "marcar tudo". O valor grande da fatura mostra o quanto **falta pagar**.
- **Fatura paga:** no seu cartão, o botão "Fatura paga" marca a fatura como paga ao banco. A tela passa para a próxima fatura.
- **Status da fatura:** Aberta · Fechada a pagar · Paga ✓ · Vencida.
- **Limite usado** e limite disponível de cada cartão.

### Dinheiro
- **Renda (salário):** mensal, quinzenal, semanal (escolhendo o dia da semana) ou diária. Entra no saldo no dia certo.
- **Lançamentos avulsos:** entrou ou saiu, por pix, dinheiro, débito, boleto ou transferência.
- **"Dinheiro agora":** saldo acumulado e extrato agrupado por dia, com o que já aconteceu e o que está previsto.
- **Faturas no saldo:**
  - A fatura do seu cartão sai do saldo no dia em que você marca "Fatura paga". Se ainda não marcou, aparece prevista no vencimento.
  - Os acertos com outras pessoas entram ou saem do saldo no dia em que foram marcados.

### Avisos do banco (Android)
- Com a permissão do usuário, o app lê as notificações dos apps de banco e de SMS:
  - compra no crédito
  - compra no débito
  - pix enviado ou recebido
  - pagamento
- Cada aviso vira uma **notificação fixa** com o valor e o local já preenchidos. Ela fica até o movimento ser registrado e, se for apagada, volta em 5 minutos.
- **Lembretes de vencimento** de fatura às 9h do dia. Eles continuam até tudo ser marcado como pago.
- Em **Ajustes → Últimos avisos lidos** há uma tela de diagnóstico. Ela mostra o que chegou do banco e se virou lembrete.

### Módulos
Em Ajustes dá para ligar ou desligar **Cartão** e **Dinheiro**. Quem quer controlar só o cartão desliga o resto.

---

## Tecnologias

| Parte | Tecnologia |
|---|---|
| App | Flutter 3 (Dart), Material 3 |
| Banco de dados e login | Supabase (Postgres + RLS + Realtime + Auth) |
| Login | Google (`google_sign_in` → `signInWithIdToken`) |
| Leitura de avisos | `NotificationListenerService` em Kotlin |
| Lembretes | `AlarmManager` + notificações nativas |
| Site de privacidade | HTML estático na Vercel (`site/`) |

---

## Estrutura do código

```
lib/
  main.dart              início do app, Supabase e roteamento login → primeiro acesso → início
  core.dart              modelos (Cartao, Compra, Pessoa, Movimento, Renda, Transacao) e regras
                         da fatura: fechamento, vencimento, parcelas, divisão entre pessoas
  repo.dart              acesso ao Supabase com atualização ao vivo, cálculos de pago/pendente,
                         saldo, extrato e lembretes de vencimento
  nativo.dart            ponte com o Android (avisos pendentes, permissões, lembretes)
  telas/
    login.dart           entrar com Google
    primeiro_acesso.dart configuração inicial (módulos, pessoas, primeiro cartão)
    inicio.dart          abas: Fatura, Dinheiro, Pessoas, Ajustes
    compra.dart          nova compra no crédito (parcelas, em andamento, para quem)
    movimento.dart       entrada ou saída de dinheiro (pix, débito, boleto…)
    dinheiro.dart        saldo atual e extrato do mês
    pessoa.dart          quanto a pessoa deve, marcar pago, compartilhar resumo
    pendentes.dart       avisos do banco ainda não registrados
    ajustes.dart         módulos, renda, pessoas, cartões, avisos, conta
    widgets.dart         componentes visuais reaproveitados

android/app/src/main/kotlin/br/com/faturafamilia/fatura_familia/
  NubankListener.kt      lê as notificações dos bancos e SMS (+ diagnóstico)
  Pendentes.kt           lista de avisos pendentes, leitura do texto do aviso, notificação fixa
  Vencimentos.kt         lembretes de vencimento das faturas (reagendados ao ligar o celular)
  MainActivity.kt        canal de comunicação com o Flutter

supabase/
  schema.sql             banco completo: tabelas, RLS e funções
  atualizacao_*.sql      migrações aplicadas depois (já incluídas no schema.sql)
  teste_auditoria.sql    teste do banco que desfaz tudo no final (rollback)

site/                    página inicial e política de privacidade (exigidas pelo Google)
test/fatura_test.dart    testes das regras de fatura, parcelas e renda
assets/icone/            ícone do app
```

### Regras importantes
- **Fatura:** uma compra feita **no dia do fechamento ou depois** entra na fatura seguinte.
- **Fatura mostrada ao abrir:** se já fechou e ainda não venceu (nem foi marcada como paga), o app mostra essa fatura. Senão, mostra a aberta.
- **Exclusões:** o Realtime do Supabase não avisa exclusões em escutas filtradas. Por isso o app remove o item da tela assim que o exclui.
- **Segurança:** todas as tabelas usam RLS. Cada usuário só lê e grava os dados da própria conta (função `is_membro()`).

---

## Como rodar

### 1. Supabase
1. Crie um projeto em https://supabase.com.
2. Em **SQL Editor**, rode o arquivo `supabase/schema.sql`.
3. Em **Project Settings → API Keys**, copie a **Project URL** e a **Publishable key**.
4. Configure o login com Google: crie clientes OAuth (Web e Android) no Google Cloud, coloque o ID e a chave secreta do cliente Web em **Authentication → Providers → Google** no Supabase, e o ID do cliente Web no `env.json`.

### 2. Chaves do app
Copie `env.example.json` para `env.json` e preencha:

```json
{
  "SUPABASE_URL": "https://SEU-PROJETO.supabase.co",
  "SUPABASE_KEY": "sb_publishable_...",
  "GOOGLE_WEB_CLIENT_ID": "....apps.googleusercontent.com"
}
```

> Use só a chave **publishable**. Nunca coloque no app a chave `service_role` ou `secret`. A chave secreta do Google fica só no painel do Supabase.

### 3. Rodar e gerar o APK
```bash
flutter pub get
flutter test
flutter run --dart-define-from-file=env.json

flutter build apk --release --dart-define-from-file=env.json
# APK: build/app/outputs/flutter-apk/app-release.apk
```

Para gerar o APK de release, o projeto precisa de `android/key.properties` e do arquivo `.jks` de assinatura. Os dois ficam **fora do Git**.

### 4. No celular
1. Instale o APK. Se o Play Protect bloquear, desative a verificação temporariamente ou instale pelo USB.
2. Entre com a conta Google.
3. Permita a **leitura de notificações**. Se o Android disser que é uma "configuração restrita", abra **Configurações → Apps → Acerta → ⋮ → Permitir configurações restritas** e tente de novo.
4. Permita as notificações do app e deixe a bateria **sem restrição**.

---

## Arquivos que NÃO vão para o GitHub

Estão no `.gitignore`. Guarde uma cópia em outro lugar, como um pendrive ou um drive pessoal:

| Arquivo | Por quê |
|---|---|
| `env.json` | chaves do Supabase e do Google |
| `android/key.properties` | senhas da assinatura do app |
| `android/app/*.jks` | chave de assinatura: **sem ela não é possível atualizar o app já instalado** |
| `android/local.properties` | caminhos desta máquina |
| `.vercel/` | login da Vercel |

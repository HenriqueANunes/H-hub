# server — backend do H-hub

API em **Go** + **PostgreSQL** (instância compartilhada do homelab, banco `h_hub`).

CRUD do Financeiro + autenticação (bcrypt, JWT HS256). As rotas estão listadas no
[README da raiz](../README.md); o deploy no servidor está no [DEPLOY.md](DEPLOY.md).

## Estrutura

```
main.go                       roteamento e wiring
invite_cli.go                 subcomando `hhub invite` (gerar/listar/revogar convites)
internal/auth/                cadastro (com convite), login, JWT, middleware
internal/invites/             códigos de convite: geração, hash, repositório
internal/ratelimit/           limite por IP nas rotas públicas
internal/expenses/            CRUD do Financeiro (nome, valor e datas cifrados no banco)
internal/fieldcrypt/          AES-256-GCM dos campos sensíveis, com rotação de chave
internal/database/            pool pgx, migrations embutidas
```

Cada domínio é dividido em `handler` → `service` → `repository`: o handler cuida
de HTTP (decodifica, valida formato, traduz erro em status), o service cuida da
regra, o repository cuida do SQL.

## Rodando local

Precisa de um `.env`:

```
DATABASE_DSN=postgres://h_hub:<senha>@<host>:5432/h_hub
JWT_SECRET=<segredo>
DATA_KEYS=1:<chave em base64>
```

O `DATA_KEYS` precisa ser **a mesma chave do servidor** quando o `.env` aponta pro banco
de lá — com outra, toda leitura de despesa dá 500. Ver [Chave de dados](DEPLOY.md#chave-de-dados).

O IP é o do servidor no Tailscale — o Postgres do homelab não é exposto na LAN.

```bash
go run .
```

Convites (o cadastro exige um). **Atenção:** o `.env` aponta pro banco do servidor, então
isto gera convite de verdade lá:

```bash
go run . invite create -nota "pra fulano"   # -dias N muda a validade (padrão 7)
go run . invite list
go run . invite revoke <id>
```

## Testes

```bash
go test ./...
```

Os testes do cadastro por convite (`internal/auth/register_test.go`) precisam de um
Postgres **descartável** — cada teste apaga as tabelas. Sem `TEST_DATABASE_DSN` eles são
pulados:

```bash
docker run -d --rm --name hhub-test-pg -e POSTGRES_PASSWORD=test \
  -e POSTGRES_DB=hhub_test -p 127.0.0.1:55432:5432 postgres:17-alpine
TEST_DATABASE_DSN=postgres://postgres:test@127.0.0.1:55432/hhub_test go test ./...
docker stop hhub-test-pg
```

## Migrations

**golang-migrate**, em `internal/database/migrations/`, um par `.up.sql`/`.down.sql`
por versão. Os arquivos vão **embutidos no binário** (`//go:embed`) e são aplicados
no startup, então subir o container já basta para migrar o banco.

Transformação que o SQL não faz sozinho (como cifrar com uma chave que só a API
conhece) entra como `database.Hook`: o `Migrate` para na versão do hook, roda o Go e
segue. É o caso da 0003 → 0004 (nome e valor) e da 0005 → 0006 (datas), com os hooks de
`expenses.MigrationHooks` no meio. A `0004` e a `0006` não têm volta pelo SQL —
reverter é restaurar o backup.

Cada mudança de schema é um arquivo novo — **nunca editar os antigos**, senão o
banco que já rodou aquela versão fica dessincronizado sem ninguém perceber.

## Dívidas conhecidas

- Rate limit em memória: reiniciar o container zera os contadores.

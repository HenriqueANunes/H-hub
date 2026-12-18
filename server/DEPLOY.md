# Deploy da API no homelab

Mesmo padrão do Hbot: o código roda em container no servidor, e um **GitHub Actions
self-hosted runner** na própria máquina faz o deploy a cada push na `master`.

- **Host:** servidor Acer (`ssh hserver`)
- **Diretório:** `/home/hman/h-hub` (clone do repo)
- **Container:** `h-hub-api`, na rede Docker `postgres`
- **Exposição:** `100.80.9.52:8090` — só pela interface do Tailscale, igual ao Postgres.
  Nada de LAN, nada de internet.

> O **front web** mora no mesmo servidor e no mesmo clone, mas é outra stack:
> container `h-hub-web` em `100.80.9.52:8091`, com workflow próprio. Ver
> [Front web](#front-web) no fim deste arquivo.

⚠️ **Porta 8090 no host, não 8080**: a 8080 do servidor é do Pi-hole, que roda em
`network_mode: host`. Dentro do container a API continua escutando na 8080.

## Setup único

Os passos abaixo rodam **uma vez**. Depois disso, deploy é só dar push.

> ✅ **Executado em 2026-07-26.** Ficam aqui como referência — para refazer o
> servidor do zero, ou para montar o deploy de outro serviço no mesmo molde.

### 1. Clonar o repositório

```bash
ssh hserver
git clone https://github.com/HenriqueANunes/H-hub.git /home/hman/h-hub
```

Se o repo for privado, usar uma **deploy key** (chave SSH read-only cadastrada em
Settings → Deploy keys do repo) e clonar pelo `git@github.com:...`.

### 2. Criar o `.env` do servidor

Em `/home/hman/h-hub/server/.env` (gitignored — o `git reset --hard` do CI não o apaga):

```
DATABASE_DSN=postgres://h_hub:<senha>@postgres:5432/h_hub?sslmode=disable
JWT_SECRET=<segredo>
DATA_KEYS=1:<chave em base64>
```

`DATA_KEYS` é a chave que cifra nome, valor e datas das despesas no banco — ver
[Chave de dados](#chave-de-dados).

⚠️ O host é **`postgres`** (nome do serviço na rede Docker), não o IP do Tailscale
que o `.env` de desenvolvimento usa. Senha e segredo saem do Vaultwarden.

Usar o **mesmo `JWT_SECRET`** do desenvolvimento só se quiser que os tokens já
emitidos continuem valendo; trocar o segredo invalida todos os logins.

### 3. Subir pela primeira vez

```bash
cd /home/hman/h-hub/server
docker compose up -d --build
docker logs -f h-hub-api
```

As migrations vão embutidas no binário e rodam no startup, então não há passo de
schema aqui. O container lê a versão em que o banco `h_hub` está e aplica só as que
faltam — a `0002` (convites) entra sozinha no primeiro deploy depois dela.

### 4. Registrar o runner

Um runner por repositório, como já é o caso do site e do Hbot. Pegar o token em
**Settings → Actions → Runners → New self-hosted runner** do repo `H-hub`:

A própria página do GitHub monta os comandos com a versão e o hash do momento —
usar os de lá, não os daqui. O que foi feito em 2026-07-26 (runner `2.336.0`):

```bash
mkdir /home/hman/actions-runner-h-hub && cd /home/hman/actions-runner-h-hub
curl -o actions-runner.tar.gz -L <url-do-tarball-que-a-página-mostra>
echo "<hash-da-página>  actions-runner.tar.gz" | sha256sum -c -
tar xzf actions-runner.tar.gz && rm actions-runner.tar.gz

./config.sh --url https://github.com/HenriqueANunes/H-hub \
            --token <token-da-página> \
            --name hserver-h-hub \
            --unattended

# Estes dois pedem senha: o sudo do servidor não é passwordless.
sudo ./svc.sh install hman
sudo ./svc.sh start
```

Sem `--labels`: os labels `self-hosted`, `Linux` e `X64` já vêm por padrão, e o
runner é registrado **no repositório** — então `runs-on: self-hosted` no workflow
já é inequívoco. Os runners do site e do Hbot não enxergam os jobs deste repo.

O runner roda como `hman`, que já está no grupo `docker` (os outros dois runners
do servidor dependem disso). O serviço fica `enabled`, então volta sozinho depois
de um reboot.

O token de registro dura cerca de 1 hora e é consumido no `config.sh` — gerar só
na hora de usar.

## Operação

```bash
# logs
docker logs -f h-hub-api

# atualizar na mão (normalmente o CI faz isso no push)
cd /home/hman/h-hub && git pull && cd server && docker compose up -d --build

# estado do runner
systemctl status actions.runner.HenriqueANunes-H-hub.hserver-h-hub.service
```

### Convites

O cadastro só funciona com convite, e convite só se gera aqui — a API pública não tem
rota pra isso. O subcomando roda **dentro do container**, que já tem o `DATABASE_DSN`
(a imagem é distroless, sem shell, mas o `docker exec` do próprio binário funciona):

```bash
docker exec h-hub-api /hhub invite create -nota "pra fulano"   # -dias N (padrão 7)
docker exec h-hub-api /hhub invite list
docker exec h-hub-api /hhub invite revoke <id>
```

O código aparece **uma vez só**, na saída do `create` — no banco fica só o SHA-256. Na
web, o link `<site>/?convite=<código>` abre direto no cadastro, já preenchido. As datas
saem em UTC (a imagem não tem fuso).

O workflow (`.github/workflows/deploy-api.yml`) só dispara em push que toque em
`server/` — commit que mexe só no Flutter não redeploya a API. Para forçar, usar
**Run workflow** (`workflow_dispatch`) na aba Actions.

### Chave de dados

Nome, valor e datas das despesas ficam cifrados no banco (AES-256-GCM, pacote
`internal/fieldcrypt`); a chave vem de `DATA_KEYS` no `.env`. Sem ela a API não sobe.

⚠️ **Perder a chave é perder esses dados** — nem o dump do banco os traz de volta. A
cópia oficial fica no Vaultwarden; o `.env` do servidor é só onde ela é usada.

Formato: pares `id:base64` separados por vírgula. Gerar uma chave nova:

```bash
echo "1:$(openssl rand -base64 32)"
```

**Rotação:** acrescentar uma chave com id maior (`DATA_KEYS=1:<antiga>,2:<nova>`) e
reiniciar. O que for gravado dali em diante usa a 2; o que já existe continua abrindo
pela 1, então a antiga só pode sair depois que tudo for regravado (ainda não há
comando pra isso).

Quem tem acesso ao container ou ao `.env` tem a chave: isso protege dump, backup e
acesso direto ao Postgres, não um servidor comprometido.

## Apontar o app para o servidor

```bash
flutter run -d linux --dart-define=API_BASE_URL=http://100.80.9.52:8090
```

## Front web

Segunda stack no mesmo clone, em `/home/hman/h-hub/app`.

- **Container:** `h-hub-web` — nginx, também na rede Docker `postgres`
- **Exposição:** `100.80.9.52:8091` (8090 é a API, 8080 é o [Pi-hole], 8000 o Portainer)
- **Workflow:** `.github/workflows/deploy-web.yml`, com `paths: ['app/**']` — push que
  mexe só no Go não rebuilda o Flutter, e vice-versa. **Mesmo runner** da API: o runner
  é registrado por repositório e isto é um monorepo. Um runner roda um job por vez, então
  um push que toque nos dois lados enfileira os deploys.

O container faz duas coisas: serve os estáticos que o `flutter build web` gerou **e**
faz `proxy_pass` de `/auth` e `/expenses` pro `h-hub-api:8080`. É de propósito — front e
API na mesma origem significa **zero CORS** e, quando isto sair pro público em HTTPS,
zero risco de mixed content. O upstream vem da env `API_UPSTREAM` (o nginx da imagem
oficial roda `envsubst` nos templates no boot), o que permite testar a mesma imagem no
desktop apontando pra outro endereço — ver o README da raiz.

⚠️ O `proxy_pass` usa `resolver 127.0.0.11`, então o container **precisa estar numa rede
Docker user-defined** (na bridge padrão o DNS embutido não existe e tudo vira 502). Aqui
isso está garantido pela rede `postgres` do compose.

```bash
# subir/atualizar à mão (normalmente o CI faz)
cd /home/hman/h-hub/app && docker compose up -d --build

# logs
docker logs -f h-hub-web
```

O primeiro build baixa o SDK do Flutter (1,5 GB, pinado na versão do `.tool-versions`) e
leva vários minutos; os seguintes reaproveitam a camada. **Não precisa de `.env`** — o
front não conhece segredo nenhum, o token vive no navegador.

## Acesso público (Cloudflare Tunnel)

No ar desde 2026-12-18 em **`https://hub.hserver.dev.br`**. O túnel é o `cloudflared` que
já existia no servidor (rede Docker `homelab`), gerenciado pelo painel Zero Trust da
Cloudflare: a rota é *Public Hostname* `hub.hserver.dev.br` → `HTTP` `h-hub-web:80`.

- O `h-hub-web` está nas redes `postgres` (pra alcançar a API) **e** `homelab` (pra ser
  alcançado pelo `cloudflared`). O contrário — pôr o `cloudflared` na `postgres` — daria
  ao túnel acesso direto ao banco.
- O nginx confia no `CF-Connecting-IP` só de conexões vindas da sub-rede da `homelab`
  (`TUNNEL_NETWORK` no compose). Se a rede for recriada com outra sub-rede, atualizar ali,
  senão o rate limit passa a ver todo mundo como o `cloudflared`.
- `http://` → 301 pra `https://` no próprio nginx (o "Always Use HTTPS" da zona está
  desligado), HSTS só pra quem chega por HTTPS, e `Cache-Control: no-cache` pra a
  Cloudflare não segurar um `main.dart.js` velho depois de um deploy.
- A API (8090) continua só no Tailscale; o caminho público passa sempre pelo nginx.

## Pendências
- **Healthcheck no compose** — a imagem é distroless (sem shell nem curl), então
  um `healthcheck` teria que vir de um endpoint próprio no binário.

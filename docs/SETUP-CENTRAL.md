# SETUP da central (validação de ID + blacklist)

Faz na ordem. Nenhum segredo vai para arquivo, chat, print ou relatório: só para o campo de secret do Supabase.

Projetos:
- **Central**: `sistema-clas-central` (`nhtmkyvxtomusxiyhktg`)
- **Clã Dead (piloto)**: `dead-piloto` (`povnptjxzuaprnuklyhb`)

Onde ficam os secrets: Supabase Dashboard → projeto → **Edge Functions → Secrets** → *Add new secret*.

## 1. Banco e funções (agente/coordenador)

1. Central: aplica `central/migrations/C001_central.sql` (já aplicada em 2026-12-21) e roda `central/testes/C001_smoke.sql`
   no SQL Editor. Tem de terminar com a linha `C001 smoke OK`.
2. Central: deploya `central/functions/central-api/index.ts` como função **`central-api`** com **Verify JWT desligado**
   (a função autentica pelo segredo do clã).
3. Clã Dead: aplica `supabase/migrations/0030_integracao_central.sql`, roda `supabase/testes/0030_smoke.sql`.
4. Clã Dead: deploya `supabase/functions/promocao-validar` e `supabase/functions/blacklist`, as duas com
   **Verify JWT desligado** (cada uma valida o login com `auth.getUser`).

## 2. Secrets da central (projeto `nhtmkyvxtomusxiyhktg`)

| Secret | Valor | Como gerar |
|---|---|---|
| `VOLSEVER_API_KEY` | Tua chave da Volsever | Copia do painel da Volsever e cola direto no campo. |
| `MODERADOR_SECRET` | Senha longa só tua (moderação) | No teu computador: `openssl rand -hex 32` e cola direto no campo. Guarda no teu gerenciador de senhas. |

`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` e `SUPABASE_DB_URL` já existem por padrão. Não cadastra.

Depois de salvar o `MODERADOR_SECRET`, cadastra-te como moderador (uma vez):

```bash
curl -X POST https://nhtmkyvxtomusxiyhktg.supabase.co/functions/v1/central-api/moderar/moderador \
  -H "x-moderador-secret: $(cat ~/.moderador-secret)" \
  -H 'Content-Type: application/json' -d '{"nome":"dono","descricao":"Dono do sistema"}'
```
(Salva o segredo em `~/.moderador-secret` com `chmod 600` para não digitar no terminal.)

## 3. Registrar o Clã Dead na central

A função `central.registrar_cla` gera o segredo do clã, grava **só o hash** e devolve o segredo em claro **uma única vez**.
Ninguém mais consegue ver esse valor depois (nem o banco).

1. Abre o SQL Editor do **central** e roda:
   ```sql
   select * from central.registrar_cla('Clã Dead', 'dead', 'povnptjxzuaprnuklyhb');
   ```
2. Vai aparecer uma linha com `cla_id` e `segredo`. **Não tira print, não cola no chat.**
3. Abre em outra aba o projeto **dead-piloto** → Edge Functions → Secrets e cria:

| Secret (dead-piloto) | Valor |
|---|---|
| `CENTRAL_URL` | `https://nhtmkyvxtomusxiyhktg.supabase.co/functions/v1/central-api` |
| `CENTRAL_CLA_ID` | o `cla_id` da linha |
| `CENTRAL_CLA_SECRET` | o `segredo` da linha (copia e cola direto) |
| `ALLOWED_ORIGINS` (opcional) | domínios do site do clã separados por vírgula, ex.: `https://dead.vercel.app` |

4. Fecha a aba do SQL Editor sem salvar a query (o resultado não fica guardado).
5. Vazou ou ficou em dúvida? Troca:
   ```sql
   select * from central.trocar_segredo_cla('dead');
   ```
   e cola o novo valor em `CENTRAL_CLA_SECRET`. O antigo para de funcionar na hora.

Desligar um clã (nada se apaga): `update central.clas_sistema set ativo = false where slug = '<slug>';`

## 4. Conferir

1. Central: roda `central/testes/central-api.sh preparar`, executa o SQL impresso (cria o clã `teste-agente`, só com hash),
   salva o id em `/tmp/central-teste.id`, roda `central/testes/central-api.sh`. Tem de terminar com `falhas: 0`.
   Depois: `update central.clas_sistema set ativo = false where slug = 'teste-agente';`
2. Clã: `supabase/testes/0030_funcoes.sh` (sem login → 401). Com JWT de seguidor (`JWT_SEGUIDOR=...`) → tudo 403.
3. Confere a resposta real da Volsever (ver `docs/DECISOES.md`, linha "volsever parser"): faz UMA consulta com um ID
   que tu sabes que existe e uma com um ID inventado, e anota o formato da resposta (status HTTP + corpo) para o agente
   ajustar o parser se precisar. A chave fica no teu terminal, nunca no chat:
   ```bash
   curl -s -i "https://gate.volsever.com/proxy/api/game/oxide-survival-island?id=<ID>" -H "X-API-Key: $(cat ~/.volsever-key)"
   ```

## 5. Limites (mudam sem deploy)

```sql
update central.config set valor = '45' where chave = 'volsever_limite_dia';      -- consultas/dia (plano Free)
update central.config set valor = '15' where chave = 'validacoes_por_cla_dia';   -- por clã
update central.config set valor = '5'  where chave = 'ocorrencias_por_semana';   -- registros por clã/semana
update central.config set valor = '24' where chave = 'reconsulta_invalido_horas';
update central.config set valor = '30' where chave = 'punicao_dias_padrao';      -- denúncia falsa
```

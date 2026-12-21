# PLANO — Sistema de clãs (Oxide: Survival Island)

Fonte de verdade para todos os agentes. Leia inteiro antes de mexer. Textos de interface em pt-BR,
diretos e imperativos ("Digita / Escolhe / Confere"). Prompt original do dono: `docs/PROMPT-DONO.md`.

## Decisões fechadas com o dono
- Piloto: Clã Dead, projeto Supabase próprio **dead-piloto** (`povnptjxzuaprnuklyhb`). O site atual
  deadfarm.vercel.app e o projeto antigo `cla-dead` NÃO são tocados.
- Central (blacklist, validação de ID) + outros clãs: projeto **sistema-clas-central** (`nhtmkyvxtomusxiyhktg`).
  O mesmo schema de clã (`supabase/migrations`) roda nos dois projetos; o schema `central` só no central.
- Um repositório, front estático PWA (HTML/CSS/JS ES modules, sem build, sem React), tema por clã.
- Login: Google + e-mail/senha. Beta grátis. Dono = líder supremo (intocável) e único moderador da blacklist.
- Patentes modelo (11) + permissões finas — ver `criar_cla` em 0001. Código de entrada 48h, uso único.
- Meta semanal padrão (diária opcional por clã), recursos configuráveis por clã.
- Ficha: ID Oxide, nick, patente, status, entrada, grupo; idade opcional e só liderança vê.
- Status automático: 3 dias sem entrega aprovada → risco; 7 → inativo; ausência avisada pausa. Ajustável.
- Volsever: cache por ID (ID válido nunca reconsulta). Sem cota → pedido espera. Nunca aprova sem validar.
  Chave só em secret de edge function (`VOLSEVER_API_KEY`), nunca no front, nunca em log/relatório.
- Leitura de print: **OCR no navegador (Tesseract.js via CDN jsdelivr)** para perfil (nick+ID) e entregas
  (números). Itens por ícone (cofre/loot) ficam manuais nesta versão — IA com conta depois.
  OCR só pré-preenche; baixa confiança (<70) → campo vazio, preenchimento manual. Anti-fraude: hash
  SHA-256 do arquivo de print guardado; print repetido é sinalizado.

## Regras invioláveis (do dono)
1. Seguidor não busca nada: só tela inicial vazia. Nenhuma consulta de ID/blacklist para seguidor.
2. Promoção: valida ID no Oxide → consulta blacklist → só então o oficial aprova.
3. Ficha segue o ID no Oxide (nick muda, ficha não).
4. IA/OCR preenche, nunca aprova.
5. Nada se apaga: correção = registro novo (`corrige_id` / status `anulada`). Sem DELETE para clientes.
6. Meta nunca muda sozinha.
7. Blacklist só com prova; níveis relatado/confirmado; direito de resposta; só líderes dos clãs do sistema.
8. Permissões por patente em toda tela e toda RPC (`tem_permissao(chave)` no banco; front só esconde).

## Convenções de banco (todas as migrations)
- Toda tabela de clã: `cla_id uuid not null references clas(id)`, RLS ligada, políticas usando
  `meu_cla()`, `sou_membro()`, `tem_permissao('chave')`, `modulo_ligado('modulo')`.
- Escrita por RPC `security definer set search_path = public`, que checa permissão e módulo e chama
  `registrar_evento(...)`. Tabelas: só SELECT para `authenticated` via policy; INSERT/UPDATE revogados.
- Nunca DELETE. Correção por registro novo. Status de aprovação: `pendente|aprovado|recusado|anulado`.
- Ao fim de cada migration: `revoke execute on all functions in schema public from public, anon;
  grant execute on all functions in schema public to authenticated;` e re-revogar as internas
  (`registrar_evento`, `gravar_validacao_promocao`, `criar_cla`, `tornar_lider_supremo`, + as suas internas).
- Índices em `(cla_id, ...)` para toda consulta de lista. Checar `get_advisors` (security e performance) no fim.
- Faixas de numeração: 0001 fundação (pronta) · 0002–0009 farm/núcleo · 0010–0029 módulos ·
  0030–0039 integração com a central (lado clã). Central: `central/migrations/C001...`.
- Testes: `supabase/testes/NNNN_smoke.sql` — roda dentro de transação com `rollback`, simulando usuários com
  `set local role authenticated; set local request.jwt.claims = '{"sub":"<uuid>"}'`. Cobrir: permissão negada,
  isolamento entre 2 clãs, seguidor sem acesso, nada apagável.

## Contratos (RPCs que o front usa) — nomes fixos
Fundação (0001, pronta): `entrar_no_cla(slug,nome)`, `minhas_permissoes()`, `gerar_codigo_entrada()`,
`pedir_promocao(codigo,id_oxide,nick,print_path,ocr_nick,ocr_id,ocr_confianca)`,
`decidir_promocao(pedido,aprovar,patente,motivo)`, `editar_ficha(membro,nick,status,grupo,idade,patente,alt_de)`,
`salvar_permissoes_patente(patente,permissoes[])`. Views/tabelas: `membros_publico`, `patentes`,
`patente_permissoes`, `permissoes`, `pedidos_promocao`, `codigos_entrada`, `clas`, `eventos`.

Farm/núcleo (0002–0009): resumo — assinaturas exatas na seção "Contratos do farm/núcleo (0001–0009)" no fim.
`recursos`, `salvar_recurso`, `metas`, `definir_meta`, `metas_atuais`, `entregas`, `registrar_entrega`, `decidir_entrega`,
`corrigir_entrega`, `anular_entrega`, `ranking`, `minha_situacao`, `status_membros`, `ausencias`, `avisar_ausencia`,
`cancelar_ausencia`, `fila_lider`, `virada_semana_checklist`, `texto_cobranca`, `medalhas`, `conceder_medalha`,
`anular_medalha`, `destaques`, bucket `prints`.

Módulos (0010+): cofre (`cofre_movimentos`, `cofre_saldo()`, `registrar_movimento_cofre`, `decidir_movimento_cofre`,
`cofre_conferencias` + `registrar_conferencia`, `pedidos_craft`), loot (`raids_loot`, `registrar_loot`, `dividir_loot`),
calendário (`eventos_cla`, `confirmar_presenca`), wipe (`wipes`, `confirmar_volta_wipe`, `funcoes_wipe`),
defesa (`plantoes`, `raids_registro`, `presencas`), battle (`batalhas`, `batalha_pontos`), alianças (`aliancas`),
upkeep (`upkeep_metas`, entregas com `destino='upkeep'`), sucessão (`sucessao`, `decisoes_lideranca`),
alts (`membros.alt_de` + `vincular_alt`), recrutamento (`vagas`, `candidaturas` — candidatura pública via RPC
`candidatar(slug,...)` com rate-limit, executável por anon só ela).

Central (lado clã, 0030+): edge function `promocao-validar` (no projeto do clã) — recebe JWT do oficial,
checa `aprovacoes_membros`, chama a central com segredo do clã (`CENTRAL_CLA_SECRET`), grava com
`gravar_validacao_promocao`. Edge function `blacklist` (proxy do clã → central) para consultar/registrar/responder,
exigindo `blacklist_consultar`/`blacklist_registrar`.

Central (projeto central, schema `central`): `clas_sistema` (clãs autorizados + hash do segredo),
`id_cache` (id_oxide, valido, consultado_em), `cota_diaria`, `ocorrencias` (id_oxide, nick, clã autor, tipo,
descrição, provas[], nível relatado|confirmado, status ativo|expirado|revogado|falsa, expira_em),
`respostas` (direito de resposta), `moderacao` (decisões do moderador), `denunciantes_punidos`.
Edge functions: `central-validar-id`, `central-blacklist`. Moderador = dono (lista em `central.moderadores`).

## Front-end
- `web/` estático. `web/config.js` mapeia hostname → { supabaseUrl, supabaseKey (publishable), slug }.
  Fallback por `?cla=slug` em localhost. Tema: `clas.tema` (cores) + `web/temas/<slug>/` (logo, ícones, manifest).
- Módulos JS: `web/js/app.js` (boot, auth, roteador por hash, barra inferior ≤5 itens), `web/js/api.js`
  (cliente supabase via CDN `@supabase/supabase-js@2` jsdelivr), `web/js/ui.js` (componentes), `web/js/telas/*.js`
  (uma por tela), `web/js/ocr.js` (Tesseract lazy). Registro único de navegação em `web/js/navegacao.js`
  (id, rótulo, curto, grupo, permissão, módulo, badge) — menu e barra derivam dele.
- Seguidor: só `#inicio` vazio + "Tenho um código". Barra por papel como no DEAD FARM.
- Mobile-first ≤420px, escuro, legível, sem excesso por tela; alvos de toque ≥44px; safe-area.
- PWA: `sw.js` com versão; atualização entra sozinha.

## Verificação (antes de dizer "pronto")
- Smoke SQL de cada migration passando. `get_advisors` security sem ERROR.
- Playwright (skill webapp-testing) em 360/390/420px: cadastro, seguidor vazio, código→pedido, aprovação,
  entrega→aprovação→ranking, cofre. Ler console: zero erro.
- Code review + revisão de segurança (RLS, vazamento entre clãs, chave Volsever, XSS: nunca `innerHTML` com dado de usuário).

## Decisões assumidas sem o dono
Registrar em `docs/DECISOES.md`: uma linha por decisão, com módulo e motivo. O dono revisa depois.

## Contratos da central
Front chama só as funções do **próprio clã** (nunca a central). Sempre `POST`, `Content-Type: application/json`,
`Authorization: Bearer <access_token do usuário>` (o `supabase.functions.invoke` já manda). Mostrar só para quem tem a
permissão (seguidor nunca vê botão); o servidor checa de novo.

**`POST /functions/v1/promocao-validar`** — permissão `aprovacoes_membros`. Chamar ao abrir/“Validar” um pedido.
- Corpo: `{ "pedido_id": "<uuid>" }`
- 200: `{ "pedido_id", "validacao": "valido"|"invalido"|"sem_cota"|"erro", "blacklist": { "total", "confirmadas",
  "relatadas", "clas_distintos", "expiradas", "consultado_em" } | null, "pode_aprovar": bool }`
  - `sem_cota`: “Cota do dia acabou. Tenta amanhã.” · `erro`: “Não deu para validar agora. Tenta de novo.”
  - `invalido`: “ID não existe no Oxide.” · `pode_aprovar` só `true` com `valido` + blacklist consultada.
  - O resultado também fica gravado em `pedidos_promocao.validacao/blacklist` (relê a lista depois).
- Erros: 401 `login_necessario` · 403 `sem_permissao` · 400 `pedido_invalido`|`json_invalido` ·
  404 `pedido_nao_encontrado` · 409 `pedido_nao_esta_aberto` · 503 `central_nao_configurada` · 500 `erro_ao_gravar`.

**`POST /functions/v1/blacklist/<rota>`** — resposta é a da central, repassada com o mesmo status.
| Rota | Permissão | Corpo | 2xx |
|---|---|---|---|
| `consultar` | `blacklist_consultar` | `{id_oxide}` | 200 `{id_oxide,total,confirmadas,relatadas,clas_distintos,expiradas,consultado_em, ocorrencias:[{id,tipo,nivel,nick_na_epoca,descricao,qtd_provas,cla_autor,criado_em,expira_em,respostas:[{texto,status,criado_em}]}]}` |
| `upload-url` | `blacklist_registrar` ou `blacklist_consultar` | `{extensao: png\|jpg\|jpeg\|webp\|mp4\|webm\|mov}` | 200 `{path, signed_url, token}` → front faz `PUT signed_url` com o arquivo (Content-Type do arquivo, máx. 20 MB) e guarda `path` |
| `registrar` | `blacklist_registrar` | `{id_oxide, nick, tipo: roubo_cofre\|traicao\|golpe\|outro, descricao (10–2000), provas: [path ou https://…] (1–10)}` | 201 `{ocorrencia_id, nivel:"relatado"}` |
| `responder` | `blacklist_consultar` | `{ocorrencia_id, texto (10–2000), contato?, provas?: [...]}` | 201 `{resposta_id, status:"pendente"}` |
| `provas` | `blacklist_consultar` | `{ocorrencia_id}` | 200 `{urls:[...], expira_em_s:300}` (só ocorrência ativa) |

Erros (`{erro: "<codigo>"}`): 401 `login_necessario` · 403 `sem_permissao` · 404 `rota_inexistente`|`ocorrencia_nao_encontrada` ·
400 `id_oxide_invalido`|`nick_invalido`|`tipo_invalido`|`descricao_invalida`|`provas_obrigatorias`|`prova_invalida`|`texto_invalido`|`extensao_invalida` ·
409 `ja_registrada` (teu clã já tem ocorrência ativa desse ID) · 429 `limite_semanal`|`respostas_pendentes_demais` ·
403 `cla_punido` (denúncia falsa comprovada: bloqueado por X dias) · 502 `central_indisponivel`|`central_recusou_credencial` ·
503 `central_nao_configurada`.
Textos: nível “Relatado” (1 clã falou, sem moderação) vs “Confirmado” (moderador conferiu as provas); sempre mostrar
“Relatado por N clãs diferentes”. Central (server-to-server, só para as funções acima): `central-api` em
`https://nhtmkyvxtomusxiyhktg.supabase.co/functions/v1/central-api/{validar-id,blacklist/*,moderar/*}` — ver `docs/SETUP-CENTRAL.md`.

## Contratos dos módulos (0010–0029)
Substitui o parágrafo "Módulos (0010+)" acima onde houver diferença (ex.: calendário e upkeep mudaram de nome/forma).
Regras comuns: toda RPC exige login + ficha ativa no clã + módulo ligado (`clas.config.modulos.<modulo>`) + a permissão
indicada; erro vem como exceção com texto em pt-BR ("sem permissão (...)", "módulo X desligado neste clã", "sem acesso: só
membros do clã"). Leituras são SELECT direto nas tabelas/views (RLS: só o próprio clã, só membro, módulo ligado).
Nada se apaga: não existe DELETE; correção = anular (com motivo) e/ou lançar de novo (`corrige_id`). IDs de membro são
`membros.id` (ficha), nunca `auth.users.id`. Status de aprovação: `pendente|aprovado|recusado|anulado`.
`print_hash` = SHA-256 do arquivo; se repetido no mesmo módulo/clã, o registro sai com `print_repetido=true` (só sinaliza).
Internas (não chamar do front): `exigir_modulo`, `membro_do_cla`, `upkeep_inicio_periodo`, `membros_alt_valida`.
**Migrations posteriores** que fizerem `revoke execute on all functions ... from anon` devem re-conceder
`candidatar(text,text,text,text,text,uuid)` e `vagas_abertas(text)` a anon, e nunca usar grant em massa para authenticated.

### Cofre — módulo `cofre` (0010)
- `cofre_saldo() → table(item text, saldo bigint, ultima_movimentacao timestamptz)` — `cofre_ver`; só aprovados.
- `registrar_movimento_cofre(p_tipo text 'deposito'|'retirada', p_item text, p_qtd int, p_motivo text=null, p_print_path text=null, p_print_hash text=null) → uuid` — `cofre_registrar`; retirada exige motivo; nasce `pendente`.
- `decidir_movimento_cofre(p_mov uuid, p_aprovar bool, p_motivo text=null) → void` — `cofre_aprovar`; quem lançou não decide; retirada sem saldo é recusada com erro.
- `anular_movimento_cofre(p_mov uuid, p_motivo text) → void` — `cofre_aprovar` (ou autor, se ainda pendente).
- `corrigir_movimento_cofre(p_mov uuid, p_item text|null, p_qtd int|null, p_motivo text) → uuid` — `cofre_aprovar`; anula o antigo, cria novo pendente com `corrige_id`.
- `registrar_conferencia(p_itens jsonb [{"item","qtd"}], p_print_path=null, p_print_hash=null, p_obs=null) → uuid` — `cofre_conferir`.
- `anular_conferencia(p_conferencia uuid, p_motivo text) → void` — `cofre_conferir`.
- `pedir_craft(p_item text, p_qtd int, p_motivo text=null) → uuid` — `cofre_registrar`.
- `atualizar_craft(p_pedido uuid, p_status text, p_obs text=null) → void` — aberto→aceito|recusado|cancelado, aceito→pronto|cancelado, pronto→entregue; `cofre_aprovar` (autor só cancela o próprio).
- Leitura: `cofre_movimentos` (cofre_ver vê tudo; sem ela, só os próprios), `cofre_conferencias` + `cofre_conferencia_itens` (contado null = não contado; `divergencia` = contado − saldo_sistema) — `cofre_ver`; `pedidos_craft` (cofre_ver ou próprios).

### Loot de raid — módulo `loot` (0011)
- `registrar_loot(p_data date, p_alvo text, p_participantes uuid[], p_itens jsonb [{"item","qtd"}], p_print_path=null, p_print_hash=null, p_obs=null, p_corrige uuid=null) → uuid` — `loot_registrar`; com `p_corrige` a raid antiga vira `anulado`.
- `dividir_loot(p_raid uuid, p_divisao jsonb [{"membro_id","item","qtd"}]) → int (versão)` — `loot_registrar` ou `loot_aprovar`; só raid pendente; só participantes; soma ≤ itens da raid.
- `decidir_loot(p_raid uuid, p_aprovar bool, p_motivo text=null) → void` — `loot_aprovar`; exige divisão; quem lançou não decide.
- `anular_loot(p_raid uuid, p_motivo text) → void` — `loot_aprovar`.
- Leitura (todo membro): `raids_loot`, `raids_loot_participantes`, `raids_loot_itens`, `raids_loot_divisao` (todas as versões), view `loot_divisao_atual` (só a última versão).

### Calendário — módulo `calendario` (0012)
- `criar_evento_cla(p_titulo text, p_inicio timestamptz, p_fim timestamptz=null, p_descricao text=null, p_local text=null, p_tipo text='outro') → uuid` — `calendario_gerenciar`.
- `editar_evento_cla(p_evento uuid, p_titulo=null, p_inicio=null, p_fim=null, p_descricao=null, p_local=null) → void` — `calendario_gerenciar`.
- `cancelar_evento_cla(p_evento uuid, p_motivo text) → void` — `calendario_gerenciar`.
- `confirmar_presenca(p_evento uuid, p_resposta text 'vou'|'nao_vou'|'talvez') → void` — qualquer membro (a própria); evento não cancelado e não passado.
- Leitura: `calendario_eventos`, `calendario_presencas`, view `calendario_resumo` (id, titulo, descricao, tipo, local, inicio, fim, cancelado, vou, talvez, nao_vou, minha_resposta).

### Wipe — módulo `wipe` (0013)
- `criar_wipe(p_servidor text, p_quando timestamptz, p_obs text=null) → uuid` — `wipe_gerenciar`.
- `cancelar_wipe(p_wipe uuid, p_motivo text) → void` — `wipe_gerenciar`.
- `confirmar_volta_wipe(p_wipe uuid, p_resposta text 'volto'|'nao_volto'|'talvez', p_obs text=null) → void` — qualquer membro.
- `definir_funcao_wipe(p_wipe uuid, p_membro uuid, p_funcao text, p_obs text=null) → uuid` — `wipe_gerenciar`.
- `encerrar_funcao_wipe(p_funcao uuid, p_motivo text=null) → void` — `wipe_gerenciar` (ativa=false).
- Leitura: `wipes`, `wipes_confirmacoes`, `funcoes_wipe` (filtrar `ativa`).

### Defesa — módulo `defesa` (0014)
- `criar_plantao(p_membro uuid, p_inicio timestamptz, p_fim timestamptz, p_obs text=null) → uuid` — `defesa_gerenciar`; máx. 24h; sem sobreposição.
- `cancelar_plantao(p_plantao uuid, p_motivo text) → void` — `defesa_gerenciar`.
- `registrar_raid_defesa(p_tipo text 'feita'|'sofrida', p_quando timestamptz, p_contra text, p_resultado text 'vitoria'|'derrota'|'parcial'|'outro', p_obs=null, p_print_path=null, p_print_hash=null) → uuid` — `defesa_gerenciar`.
- `anular_raid_defesa(p_raid uuid, p_motivo text) → void` — `defesa_gerenciar`.
- `registrar_presenca_defesa(p_membro uuid, p_presente bool, p_plantao uuid=null, p_raid uuid=null, p_obs text=null) → uuid` — `defesa_gerenciar`; exatamente um de plantão/raid.
- Leitura: `plantoes`, `raids_registro`, `presencas`.

### Clan Battle — módulo `battle` (0015)
- `registrar_batalha(p_quando timestamptz, p_adversario text, p_resultado text 'vitoria'|'derrota'|'empate'|'outro', p_pontos jsonb [{"membro_id","pontos","recompensa"}], p_obs=null, p_print_path=null, p_print_hash=null, p_corrige uuid=null) → uuid` — `battle_gerenciar`.
- `anular_batalha(p_batalha uuid, p_motivo text) → void` — `battle_gerenciar`.
- `battle_ranking(p_desde date=null) → table(membro_id uuid, nick text, batalhas bigint, pontos bigint)` — qualquer membro; só batalhas `valida`.
- Leitura: `batalhas` (status `valida|anulada`), `batalha_pontos`.

### Alianças — módulo `aliancas` (0016)
- `registrar_alianca(p_nome_cla text, p_tag=null, p_contato=null, p_obs=null) → uuid` — `aliancas_gerenciar`.
- `mudar_status_alianca(p_alianca uuid, p_status text 'ativa'|'suspensa'|'encerrada', p_motivo text) → void` — encerrada é final.
- `registrar_acordo(p_alianca uuid, p_texto text, p_inicio date=current_date, p_fim date=null) → uuid`.
- `mudar_status_acordo(p_acordo uuid, p_status text 'encerrado'|'quebrado'|'anulado', p_motivo text) → void` — só de `vigente`.
- Leitura (todo membro): `aliancas`, `aliancas_acordos`.

### Upkeep — módulo `upkeep` (0017) — tabelas próprias, NÃO usa `entregas`
- `definir_meta_upkeep(p_recurso text, p_quantidade int, p_periodo text 'dia'|'semana'|'mes', p_vigente_desde date=current_date) → uuid` — `upkeep_gerenciar`; encerra a meta ativa do mesmo recurso.
- `encerrar_meta_upkeep(p_meta uuid, p_motivo text) → void` — `upkeep_gerenciar`.
- `contribuir_upkeep(p_meta uuid, p_qtd int, p_obs=null, p_print_path=null, p_print_hash=null) → uuid` — qualquer membro; nasce pendente.
- `decidir_upkeep(p_contribuicao uuid, p_aprovar bool, p_motivo text=null) → void` — `upkeep_gerenciar`; não a própria.
- `anular_upkeep(p_contribuicao uuid, p_motivo text) → void` — `upkeep_gerenciar` (ou autor se pendente).
- `upkeep_situacao() → table(meta_id uuid, recurso text, quantidade int, periodo text, inicio_periodo timestamptz, feito bigint, falta bigint, pendente bigint)` — período corrente (America/Sao_Paulo).
- Leitura (todo membro): `upkeep_metas` (filtrar `ativa`), `upkeep_contribuicoes`.

### Sucessão — módulo `sucessao` (0018)
- `definir_segundo_comando(p_membro uuid|null, p_motivo text=null) → uuid|null` — SÓ o líder supremo; null = sem segundo.
- `registrar_decisao(p_titulo text, p_texto text, p_corrige uuid=null) → uuid` — `sucessao_gerenciar`.
- `anular_decisao(p_decisao uuid, p_motivo text) → void` — `sucessao_gerenciar`.
- Leitura: `sucessao` (todo membro; `ativo=true` é o atual), `decisoes_lideranca` (só `sucessao_gerenciar`/`relatorios_ver`).

### Alts — módulo `alts` (0019)
- `vincular_alt(p_alt uuid, p_principal uuid) → void` — `membros_gerenciar`; alt ≠ principal, mesmo clã, principal não é alt, alt não tem alts, líder supremo não vira alt.
- `desvincular_alt(p_alt uuid, p_motivo text) → void` — `membros_gerenciar`.
- Leitura: `membros_publico.alt_de` (0001). Histórico em `eventos` (acao `vincular_alt`/`desvincular_alt`).

### Recrutamento — módulo `recrutamento` (0020)
- PÚBLICAS (anon e logado): `vagas_abertas(p_slug text) → table(id uuid, titulo text, descricao text, requisitos text, criada_em timestamptz)`;
  `candidatar(p_slug text, p_nick text, p_id_oxide text, p_mensagem text, p_contato text, p_vaga uuid=null) → boolean` —
  sem consulta de ID/blacklist; limites: 3 por id_oxide/clã/7 dias, 30 por clã/hora, nick 2–40, mensagem ≤500, contato ≤100.
- `criar_vaga(p_titulo text, p_descricao=null, p_requisitos=null) → uuid`, `fechar_vaga(p_vaga uuid, p_motivo=null) → void`,
  `decidir_candidatura(p_candidatura uuid, p_status text 'em_analise'|'aceita'|'recusada'|'arquivada', p_motivo=null) → void` — `recrutamento_gerenciar`.
  Aceitar NÃO cria membro: a liderança gera código de entrada e o candidato segue a promoção normal.
- Leitura: `vagas` (todo membro), `candidaturas` (só `recrutamento_gerenciar`).

### Fila do líder (0029)
- `pendencias_modulos() → table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)` —
  `area` ∈ `cofre_movimento` | `pedido_craft` | `loot` | `upkeep` | `candidatura`; só o que o usuário pode decidir agora
  (módulo ligado + permissão + não é o próprio lançamento). `fila_lider()` (farm) deve fazer `union all` com ela; o front
  decide cada item com a RPC da área (`decidir_movimento_cofre`, `atualizar_craft`, `decidir_loot`, `decidir_upkeep`, `decidir_candidatura`).

## Extensão da fila_lider
`fila_lider()` (0008) não tem lista fixa: junta, com `UNION ALL` e ordem `criado_em`, **toda** função que cumpra:
- `public.pendencias_<algo>()`, sem argumentos, `security definer`, criada pelo mesmo dono das migrations (postgres);
- retorno exatamente `table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)`.
Funções fora desse formato são ignoradas (sem erro). Hoje entram `pendencias_farm()` (0008: `promocao`, `entrega`) e
`pendencias_modulos()` (0029: `cofre_movimento`, `pedido_craft`, `loot`, `upkeep`, `candidatura`).
Para somar uma área nova (outro módulo, central 0030+): crie `pendencias_<area>()` nesse formato, filtrando **dentro dela**
por `meu_cla()`, `sou_membro()`, `modulo_ligado(...)`, `tem_permissao(...)` e "quem lançou não decide"; `grant execute` a
`authenticated`. Não precisa mexer em `fila_lider`. `area` é a chave que o front usa para escolher a RPC de decisão
(`promocao` → `decidir_promocao`, `entrega` → `decidir_entrega`; as dos módulos na seção "Fila do líder (0029)").

## Contratos do farm/núcleo (0001–0009)
Erros: exceção com texto pt-BR ("sem permissão (farm_metas)", "sem acesso: só membros do clã", ...). Nada se apaga.
Datas no fuso America/Sao_Paulo (`hoje_br()`); semana = segunda a domingo (`inicio_semana(date)`).
Só entregas **aprovadas** contam em meta, ranking, status e destaques.

### Fundação (mudanças de 0001)
- `pedidos_promocao`: cliente NÃO lê a coluna `blacklist` (grant por coluna). Selecionar colunas explícitas, nunca `*`.
  Liderança (`aprovacoes_membros`) lê tudo, inclusive `blacklist`, na view **`pedidos_promocao_lideranca`** (mesmas colunas da tabela).
  ⚠ `web/js/telas/fila.js` lê `blacklist` de `pedidos_promocao`: trocar a tabela para `pedidos_promocao_lideranca`.
- `membros_publico`: quem não tem `membros_ver` (Recruta) vê só a própria linha.
- Bucket **`prints`** (0009): privado, 5 MB, `image/*`. Caminho do objeto `<cla_id>/<user_id>/<arquivo>` (o `print_path`
  gravado nas RPCs é esse caminho, sem o nome do bucket). Sobe só na própria pasta; lê o dono e a liderança do clã
  (quem aprova entrada/farm/cofre/loot/upkeep/defesa/battle ou `relatorios_ver`) via signed URL. Sem update/delete.

### Recursos (0002) — leitura: tabela `recursos` (id, chave, nome, icone, ativo, ordem) — todo membro
- `salvar_recurso(p_id uuid, p_nome text, p_icone text = null, p_ativo boolean = null) → uuid` — `farm_metas`; `p_id` null cria
  (chave gerada do nome); na edição, null = mantém. `icone`: emoji ou arquivo em `web/temas/<slug>/`.

### Metas (0003) — leitura: `metas` (histórico) — todo membro
- `definir_meta(p_periodo text 'semanal'|'diaria', p_recurso_id uuid, p_quantidade int, p_grupo text = 'todos', p_vigente_desde date = hoje) → uuid`
  — `farm_metas`; sempre registro novo; `vigente_desde` não pode ser passado; `grupo` 'todos' ou do membro ('elite','casual'...).
  Meta do grupo do membro tem prioridade sobre 'todos'. Quantidade 0 = sem meta. Período usado = `clas.config.meta_periodo`.
- `metas_atuais() → table(meta_id uuid, recurso_id uuid, recurso text, icone text, grupo text, periodo text, quantidade int, vigente_desde date)`.

### Entregas (0004) — leitura: `entregas` (próprias; todas com `farm_aprovar_entregas`/`relatorios_ver`)
Colunas: id, membro_id, registrado_por, recebido_por, data, itens `[{recurso_id,qtd}]`, print_path, print_hash, print_repetido,
ocr, status `pendente|aprovado|recusado|anulado`, decidido_por/em, motivo, corrige_id, anulado_por/em, criado_em.
- `registrar_entrega(p_itens jsonb, p_print_path text = null, p_print_hash text = null, p_ocr jsonb = null, p_recebido_por uuid = null) → uuid`
  — membro, ficha própria; itens de recursos ativos, qtd inteira > 0 (repetidos somam); `print_hash` = SHA-256 hex;
  hash já usado no clã → `print_repetido=true`; `p_recebido_por` = `membros.id`.
- `decidir_entrega(p_entrega uuid, p_aprovar boolean, p_motivo text = null) → void` — `farm_aprovar_entregas`; só pendente;
  não a própria (salvo líder supremo); recusar exige motivo.
- `corrigir_entrega(p_entrega uuid, p_itens jsonb, p_motivo text) → uuid` — autor (pendente/recusada → nova pendente) ou
  liderança (qualquer não anulada; se estava aprovada, a nova já sai aprovada). Antiga vira `anulado`, nova tem `corrige_id`.
- `anular_entrega(p_entrega uuid, p_motivo text) → void` — autor só pendente; liderança qualquer.

### Situação, status, ranking, ausência (0005) — leitura: `ausencias` (próprias; liderança vê todas)
- `minha_situacao() → jsonb` `{membro_id, nick, periodo, inicio, fim, grupo, status, dias_sem_entrega, ausente_ate, meta_batida,
  itens:[{recurso_id, recurso, icone, meta, feito, pendente, falta}]}` (todos os recursos ativos; `status` ativo|risco|inativo|ausente).
- `status_membros() → table(membro_id uuid, nick text, grupo text, patente text, patente_ordem int, ultima_entrega date, dias_sem_entrega int, ausente_ate date, status text)`
  — `relatorios_ver`|`membros_gerenciar`|`farm_aprovar_entregas`; dias sem entrega aprovada sem contar ausência; limites em
  `clas.config.dias_risco`/`dias_inativo`; ordenado inativo → risco → ausente → ativo.
- `ranking(p_periodo text 'dia'|'semana', p_ref date = hoje) → table(posicao int, membro_id uuid, nick text, grupo text, total bigint, itens jsonb [{recurso_id,recurso,icone,qtd}])` — todo membro.
- `avisar_ausencia(p_de date, p_ate date, p_motivo text = null) → uuid` — a própria; máx. 30 dias, início ≥ hoje−2 e ≤ hoje+60, sem sobrepor.
- `cancelar_ausencia(p_ausencia uuid, p_motivo text = null) → void` — autor ou `membros_gerenciar`.

### Medalhas e destaques (0006) — leitura: `medalhas` (todo membro; filtrar `status='ativa'`)
- `destaques(p_periodo text = 'semana', p_ref date = hoje) → table(categoria text 'top_total'|'top_recurso'|'meta_batida', recurso_id uuid, recurso text, membro_id uuid, nick text, valor bigint)` — todo membro.
- `conceder_medalha(p_membro uuid, p_titulo text, p_motivo text = null, p_tipo text = 'manual', p_ref date = null) → uuid` — `farm_metas`;
  tipo `manual|destaque_semana|destaque_dia|meta_batida|top_recurso`; não a si mesmo (salvo supremo); automática não repete.
- `anular_medalha(p_medalha uuid, p_motivo text) → void` — `farm_metas`.

### Cobrança e virada (0007) — liderança (`relatorios_ver`|`membros_gerenciar`|`farm_aprovar_entregas`)
- `texto_cobranca(p_membro uuid) → text` — texto pronto pt-BR (faltas por recurso, pendentes, dias sem entrega, prazo).
- `virada_semana_checklist() → table(ordem int, chave text, item text, ok boolean, qtd int, detalhe text)` — chaves:
  `entregas_pendentes`, `prints_repetidos`, `pedidos_promocao`, `inativos`, `em_risco`, `meta_proxima`, `ausencias_acabando`, `destaques`.
  Semana que fecha = semana de ontem.

### Fila do líder (0008)
- `fila_lider() → table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)` — ordem de chegada.
  Áreas do núcleo (`pendencias_farm()`): `promocao` (→ `decidir_promocao`; `membro_id` null), `entrega` (→ `decidir_entrega`;
  `detalhe` traz "⚠ print repetido", "sem print", "correção", dia). Demais áreas: ver "Extensão da fila_lider".

### Internas (não chamar do front)
`semear_recursos_padrao`, `meta_vigente`, `periodo_meta_cla`, `normalizar_itens`, `lideranca_farm`, `somas_aprovadas`,
`calcular_status`, `situacao_de`, `pode_ver_prints_do_cla` (esta é usada pelas policies do storage).
Seed do piloto: `supabase/seed/dead.sql` (clã `dead`, meta diária, madeira/sulfur/gasolina ativos, pedra/metal desligados).

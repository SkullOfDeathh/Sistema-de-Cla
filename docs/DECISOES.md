# Decisões assumidas sem o dono

| Módulo | Decisão | Motivo |
|---|---|---|
| infra | Central criada na conta nova do Supabase (não na antiga) | Conector passou para a conta nova |
| infra | Lista de 11 patentes/permissões redesenhada (banco antigo inacessível) | Seed original estava só no banco cla-dead |
| visual | Logo real do Dead (do repo cla-dead-farm) no lugar de logo provisória | Arte já existia |
| fundação | `membros_publico` virou view `security_invoker` sobre a função `membros_publico_lista()`; membro sem `membros_ver` (ex.: Recruta) só vê a própria ficha | Advisor marca view security definer como ERROR; a permissão `membros_ver` existia e não era checada |
| fundação | `tem_permissao`: líder supremo (ficha) mantém poderes mesmo se a patente for desativada; patente do supremo não pode ser editada por ninguém | Desativar a patente "Líder" tirava todos os poderes do dono |
| fundação | Cliente só edita colunas `clas(nome,tag,tema,config)`, `perfis(display_name)`, `patentes(nome,ordem,cor,ativa)` | Antes o usuário podia mudar o próprio `papel` e o `slug`/`lider_supremo` |
| fundação | `decidir_promocao` recusa ID que já tem ficha ativa (ou do supremo); `pedir_promocao` recusa quem já é membro | Evita outra conta "tomar" a ficha de um membro ativo |
| fundação | `gen_random_bytes` chamado como `extensions.gen_random_bytes` | Com search_path=public a função não era encontrada |
| central | Uma edge function `central-api` com rotas (em vez de `central-validar-id` + `central-blacklist` do PLANO) | Pedido do coordenador; um ponto só de autenticação |
| central | `central-api` acessa o schema `central` por conexão direta (`SUPABASE_DB_URL`, npm:postgres), não pela API REST | Schema `central` não é exposto; nenhum papel anon/authenticated tem USAGE nele |
| central | **volsever parser (CONFIRMAR)**: 404/400/422 = inválido; 200 com `valid`/`isValid`/`exists`/`found`/`valido` booleano, ou `status`/`result` = "valid"/"invalid", ou `data.{...}` = válido/inválido; 200 sem campo reconhecível, 401/403/429/5xx, timeout 8s = `erro` (nunca válido) | API não documentada; dono confirma com 1 consulta real (ver SETUP-CENTRAL §4.3) |
| central | Sem `VOLSEVER_API_KEY` → `sem_cota` (motivo `chave_nao_configurada`), sem gastar cota | Pedido espera, como sem cota |
| central | Cota contada por dia UTC; reserva é feita antes da chamada e não é devolvida se a Volsever falhar | Não dá para saber se a chamada contou lá; erra para o lado seguro |
| central | Limite por clã: 15 validações/dia na Volsever (cache não conta), configurável em `central.config` | Um clã sozinho não queima as 45 do dia de todos |
| central | Um clã só tem 1 ocorrência ativa por ID; limite 5 registros/semana por clã; punição padrão 30 dias | Anti-abuso entre rivais e "clãs distintos" real |
| central | Ocorrência ativa vencida (`expira_em`) conta como expirada na consulta, sem job | Simples; moderador também pode `expirar` |
| central | Consulta não devolve autor, caminho de prova nem contato; provas só por URL assinada de 5 min (`/blacklist/provas`) de ocorrência ativa | "Sem dados pessoais além do necessário" |
| central | Provas: caminho `<cla_id>/<arquivo>` no bucket privado `central-provas` (upload por URL assinada via `/blacklist/upload-url`) ou URL https | Clã não aponta prova de outro clã |
| central | Direito de resposta encaminhado pelo clã (`blacklist/responder`) com permissão `blacklist_consultar`; máx. 3 respostas pendentes por ocorrência | Jogador não tem conta na central; recrutador conversa com o candidato |
| central | Nada se apaga na central: gatilhos bloqueiam DELETE/TRUNCATE; `moderacao` e `punicoes_denunciante` sem UPDATE | Regra 5 |
| central | Segredo do clã: 32 bytes aleatórios, só o sha256 fica no banco (`central.registrar_cla` devolve em claro uma vez) | Alta entropia dispensa bcrypt; comparação em tempo constante |
| integração | `promocao-validar` grava no pedido só as contagens da blacklist (sem descrições) e, se a blacklist falhar, grava `validacao='erro'` | O próprio seguidor lê o próprio pedido (RLS da 0001); regra 2 exige blacklist antes de aprovar |
| integração | Edge functions do clã com Verify JWT desligado + `auth.getUser` + `tem_permissao` pelo JWT do usuário | Funciona com chaves novas (publishable/JWT assimétrico) |
| integração | 0030 não faz o `grant execute on all functions ... to authenticated` da convenção | Rodando depois de 0002–0029 re-exporia funções internas de outros módulos |

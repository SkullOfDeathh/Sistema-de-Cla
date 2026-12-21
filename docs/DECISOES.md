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
| módulos | Tabela do calendário chama `calendario_eventos` (+ `calendario_presencas`, view `calendario_resumo`), não `eventos_cla` | Nome colide com o índice `eventos_cla` da 0001 (mesmo namespace de relações) |
| módulos | Fim das migrations 0010–0029: `revoke ... from public, anon` + `grant execute` RPC a RPC; internas revogadas uma a uma; candidatar/vagas_abertas re-concedidas a anon | Grant em massa re-exporia internas de outras migrations; revoke em massa de anon tiraria a página pública |
| cofre | Depósito também fica pendente e precisa de aprovação de outra pessoa (não só a retirada) | Depósito falso inflaria o saldo |
| cofre | Ninguém aprova o próprio movimento, nem o líder supremo | Regra "quem pede não aprova"; clã com 1 aprovador fica travado de propósito |
| cofre | Item é texto livre; saldo agrupa por `lower(trim(item))` | Itens por ícone são manuais nesta versão |
| cofre | Conferência lista também itens com saldo ≠ 0 não contados (`contado` nulo) e conta como divergência | Item sumido do cofre é o caso mais importante |
| loot | Todo membro vê loot; divisão versionada (`versao`), vale a maior; só raid pendente aceita divisão | Transparência entre participantes; nada se apaga |
| loot | Divisão só para participantes e no máximo a quantidade do item na raid | Evita divisão inventada |
| defesa | Plantão máx. 24h, sem sobreposição para o mesmo membro; presença reenviada sobrescreve (valor anterior no log) | Simplicidade da escala |
| upkeep | Uma meta ativa por recurso; nova meta encerra a anterior (`substitui_id`); período no fuso America/Sao_Paulo (semana começa segunda) | Meta nunca muda sozinha, só por ação da liderança |
| sucessão | Decisões da liderança só visíveis a `sucessao_gerenciar`/`relatorios_ver`; quem é o segundo, todo membro vê | Decisões podem ser sensíveis |
| alts | Regras de alt também num trigger em `membros` (vale para `editar_ficha` da 0001) | `editar_ficha` aceita `p_alt_de` sem checar regras |
| recrutamento | Limites extras: 30 candidaturas por clã por hora; nick 2–40, mensagem ≤500, contato ≤100; aceitar não cria membro (usa código de entrada) | Anti-spam; promoção segue regra 2 |
| módulos | 0021 (ausências/medalhas) não criada | PLANO atribui `avisar_ausencia` e `medalhas` ao farm (0002–0009) |
| módulos | `pendencias_modulos()` (0029) para a fila do líder; `fila_lider()` do farm deve fazer UNION com ela | Não havia seção "Extensão da fila_lider" no PLANO |
| fundação | Coluna `pedidos_promocao.blacklist` fechada para clientes (grant por coluna); liderança (`aprovacoes_membros`) lê tudo pela view `pedidos_promocao_lideranca` | Seguidor não pode ver o resumo da blacklist sobre si mesmo |
| farm | Quem lançou a entrega não aprova/corrige como liderança a própria (exceto o líder supremo); recusar e corrigir exigem motivo | Mesma regra dos módulos ("quem lançou não decide"); supremo liberado para clã pequeno não travar |
| farm | Correção feita pela liderança de uma entrega já aprovada sai aprovada; correção do autor volta para pendente | Evita aprovar duas vezes a mesma entrega; autor não pode se autoaprovar |
| farm | Entrega também pode ser anulada sem substituta (`anular_entrega`): autor só se pendente, liderança qualquer | Lançamento por engano sem precisar "corrigir para zero" |
| farm | Ausência: no máx. 30 dias, começando no máx. 2 dias atrás e até 60 dias à frente, sem sobrepor; não precisa de aprovação; cancelável pelo autor ou `membros_gerenciar` | Evita "ausência eterna" para fugir de cobrança; liderança vê todas |
| farm | Status calculado tem 5º valor `ausente` (ausência ativa hoje); dias de ausência não contam para risco/inativo | "Ausência avisada pausa" do PLANO |
| farm | `status_membros()` liberado para `relatorios_ver`, `membros_gerenciar` ou `farm_aprovar_entregas`; ranking visível a todo membro | Oficial aprova entregas e precisa ver quem está em risco |
| farm | Semana começa na segunda, fuso America/Sao_Paulo | Padrão BR; igual ao DEAD FARM |
| farm | Medalhas concedidas/anuladas por quem tem `farm_metas` (não existe permissão própria); ninguém dá medalha à própria ficha, salvo o supremo; destaques são calculados na hora (não gravam) | Evitar permissão nova no catálogo; destaque é derivado das entregas aprovadas |
| storage | Bucket `prints` também guarda prints dos módulos; liderança com qualquer permissão de aprovar/conferir (entrada, farm, cofre, loot, upkeep, defesa, battle) ou `relatorios_ver` lê os prints do clã; cada um lê os próprios | Um bucket só, caminho `<cla_id>/<user_id>/arquivo` |
| storage | Sem update/delete em prints para clientes | "Nada se apaga"; print novo = arquivo novo |
| seed | Clã Dead com meta **diária** e só madeira/sulfur/gasolina ativos (pedra/metal desligados); ícones do DEAD FARM copiados para `web/temas/dead/` | Regra do dono no DEAD FARM v55 ("a meta zera todo dia") e recursos que o Dead já farma |
| front | `clas.tema` aceito como `{fundo, superficie, texto, destaque, logo, nome_curto}` (cores #rrggbb; logo = arquivo em `web/temas/<slug>/`); valor fora do formato é ignorado e o texto em vermelho é clareado até contraste AA | Formato do tema não estava definido; evita injeção de CSS e texto ilegível |
| front | supabase-js fixado em `@2.121.0` e Tesseract.js em `@5.1.1` (+ `@tesseract.js-data/eng@1.0.0`) no jsdelivr | Versão fixa não muda sozinha em produção; continua sendo a v2 pedida |
| front | Modo demonstração `?demo=1` (dados falsos em memória, `web/js/demo.js`) só liga em localhost/127.0.0.1; nunca carrega em produção | Banco vazio; permite ver e testar telas sem servidor |
| front | Início do seguidor não consulta nada; a tela "Tenho um código" lê só o último pedido do próprio usuário (colunas sem `blacklist`) para não pedir duas vezes | Regra 1 trata de ID/blacklist; o próprio pedido é dado do usuário |
| front | Print do perfil é obrigatório no pedido de promoção; prints são reduzidos para JPEG ≤1600px antes do upload; hash SHA-256 é do arquivo ORIGINAL | Regra 2 (nick confirmado por print); bucket tem limite de 5 MB; mesmo print = mesmo hash |
| front | OCR de entrega: número na mesma linha do nome do recurso vai direto para o campo dele; o resto vira botão "usar no próximo campo vazio" | Evita preencher recurso errado por ordem |
| front | Barra inferior: membro = Hoje · Registrar · Entregas · Ficha · Mais; liderança = Hoje · Registrar · Fila · Fichas · Mais | Padrão do DEAD FARM (máx. 5) |
| front | Fila do líder decide na hora (Aprovar/Recusar) entrega, cofre, loot, upkeep e craft; promoção fica no cartão com validação; candidatura abre Recrutamento | Contrato `area → RPC` do PLANO |
| front | Loot: só "Dividir igual" (sobra vai 1 a 1 para os primeiros); divisão manual por item fica para depois | Cobre o caso comum sem tela pesada |
| front | Página pública `#recrutar` não usa sessão: quem está logado e abre o link vê a mesma página pública | Simplicidade; nenhuma consulta além de `vagas_abertas`/`candidatar` |
| piloto | Piloto passou a ser o Clã Lobo (registro dead renomeado para lobo), azul e preto, meta semanal, 5 recursos ativos | Pedido do dono em 21/12 |
| visual | Logo do Lobo é original (SVG feito aqui), não baixada da internet | Logo de terceiros tem dono/direitos |
| central | Cada clã usa a própria chave da Volsever (secret VOLSEVER_API_KEY no projeto do clã); central guarda só o cache compartilhado e a blacklist | Pedido do dono em 21/12 |

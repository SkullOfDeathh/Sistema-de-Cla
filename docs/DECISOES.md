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

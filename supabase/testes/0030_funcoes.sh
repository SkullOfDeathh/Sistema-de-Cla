#!/usr/bin/env bash
# Teste básico das funções do clã (dead-piloto) depois do deploy.
# Sem usuário: tudo tem de recusar. Com JWT de um SEGUIDOR (export JWT_SEGUIDOR=...): tudo 403.
# Com JWT de oficial com aprovacoes_membros (JWT_OFICIAL + PEDIDO_ID): promocao-validar responde
# validacao in (valido|invalido|sem_cota|erro); sem chave Volsever nunca 'valido' para ID novo.
set -uo pipefail
BASE="${CLA_URL:-https://povnptjxzuaprnuklyhb.supabase.co}/functions/v1"
falhas=0
checa() { if [[ "$3" == *"$2"* ]]; then echo "OK   $1"; else echo "FALHA $1 (esperado '$2', veio '$3')"; falhas=$((falhas+1)); fi; }
post() { curl -s -w ' %{http_code}' -X POST "$BASE/$1" -H 'Content-Type: application/json' ${2:+-H "Authorization: Bearer $2"} -d "$3"; }

checa "promocao-validar sem login"  "401" "$(post promocao-validar '' '{"pedido_id":"00000000-0000-0000-0000-000000000000"}')"
checa "blacklist sem login"          "401" "$(post blacklist/consultar '' '{"id_oxide":"12345678"}')"
checa "blacklist token lixo"         "401" "$(post blacklist/consultar 'lixo' '{"id_oxide":"12345678"}')"
checa "blacklist rota inexistente"   "404" "$(post blacklist/apagar '' '{}')"

if [[ -n "${JWT_SEGUIDOR:-}" ]]; then
  checa "seguidor: promocao-validar" "403" "$(post promocao-validar "$JWT_SEGUIDOR" '{"pedido_id":"00000000-0000-0000-0000-000000000000"}')"
  for r in consultar registrar responder upload-url provas; do
    checa "seguidor: blacklist/$r" "403" "$(post blacklist/$r "$JWT_SEGUIDOR" '{"id_oxide":"12345678"}')"
  done
fi
if [[ -n "${JWT_OFICIAL:-}" && -n "${PEDIDO_ID:-}" ]]; then
  R=$(post promocao-validar "$JWT_OFICIAL" "{\"pedido_id\":\"$PEDIDO_ID\"}")
  echo "     $R"
  checa "oficial: promocao-validar responde" '"validacao"' "$R"
fi
echo "falhas: $falhas"; exit $falhas

#!/usr/bin/env bash
# Teste da edge function central-api deployada (sem chave Volsever: validar-id NUNCA pode dar "valido"
# para ID fora do cache).
#
# Preparação (uma vez), sem o segredo aparecer na tela:
#   1) ./central-api.sh preparar
#      → gera /tmp/central-teste.segredo (chmod 600) e imprime SÓ o SQL com o hash para criar o clã de teste.
#   2) Rode o SQL impresso no SQL Editor do central e copie o id retornado para /tmp/central-teste.id
#   3) ./central-api.sh
#   4) Fim do teste: update central.clas_sistema set ativo = false where slug = 'teste-agente';
set -euo pipefail
URL="${CENTRAL_URL:-https://nhtmkyvxtomusxiyhktg.supabase.co/functions/v1/central-api}"
SEG=/tmp/central-teste.segredo
IDF=/tmp/central-teste.id

if [[ "${1:-}" == "preparar" ]]; then
  umask 077
  openssl rand -hex 32 | tr -d '\n' > "$SEG"
  H=$(sha256sum < "$SEG" | cut -d' ' -f1)
  echo "insert into central.clas_sistema(nome, slug, segredo_hash) values ('Teste agente','teste-agente','$H') returning id;"
  exit 0
fi

falhas=0
checa() { # nome esperado obtido
  if [[ "$3" == *"$2"* ]]; then echo "OK   $1"; else echo "FALHA $1 (esperado '$2', veio '$3')"; falhas=$((falhas+1)); fi
}
req() { # rota corpo [com_credencial]
  local h=()
  if [[ "${3:-sim}" == "sim" ]]; then h=(-H "x-cla-id: $(cat "$IDF")" -H "x-cla-secret: $(cat "$SEG")"); fi
  curl -s -o /tmp/central-teste.out -w '%{http_code}' -X POST "$URL$1" -H 'Content-Type: application/json' "${h[@]}" -d "$2"
  printf ' '; cat /tmp/central-teste.out
}

checa "GET recusado"              "405" "$(curl -s -o /dev/null -w '%{http_code}' "$URL/validar-id")"
checa "sem credencial → 401"      "401" "$(req /validar-id '{"id_oxide":"12345678"}' nao)"
checa "segredo errado → 401"      "401" "$(curl -s -o /dev/null -w '%{http_code}' -X POST "$URL/validar-id" \
                                        -H "x-cla-id: $(cat "$IDF")" -H 'x-cla-secret: errado' -d '{}')"
checa "sem CORS para navegador"   "vazio" "$(curl -s -D - -o /dev/null -X POST "$URL/validar-id" -H 'Origin: https://evil.example' | grep -qi '^access-control-allow-origin' && echo tem || echo vazio)"
checa "moderar sem segredo → 401/503" "0" "$(c=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$URL/moderar/fila" -d '{}'); [[ $c == 401 || $c == 503 ]]; echo $?)"
checa "ID malformado → 400"       "400" "$(req /validar-id '{"id_oxide":"abc"}')"
R=$(req /validar-id '{"id_oxide":"98765432101"}')
checa "validar-id sem chave → sem_cota/erro" "200" "$R"
if [[ "$R" == *'"valido"'* ]]; then echo "FALHA validar-id retornou valido sem chave"; falhas=$((falhas+1)); else echo "OK   nunca 'valido' sem chave"; fi
checa "consultar → resumo"        '"clas_distintos"' "$(req /blacklist/consultar '{"id_oxide":"98765432101"}')"
checa "registrar sem provas → 400" "provas_obrigatorias" "$(req /blacklist/registrar '{"id_oxide":"98765432101","nick":"x","tipo":"golpe","descricao":"teste sem provas aqui","provas":[]}')"
checa "prova fora da pasta do clã → 400" "prova_invalida" "$(req /blacklist/registrar '{"id_oxide":"98765432101","nick":"x","tipo":"golpe","descricao":"teste com prova ruim","provas":["outro-cla/a.png"]}')"
checa "rota inexistente → 404"    "404" "$(req /nada '{}')"

echo "falhas: $falhas"; exit $falhas

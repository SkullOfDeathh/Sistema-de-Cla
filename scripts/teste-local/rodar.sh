#!/bin/bash
# uso: rodar.sh  -> recria banco "nucleo", aplica 0001..0030 e roda todos os smoke
set -e
R=/home/claude/sistema-clas/supabase
P="sudo -u postgres psql -X -q -v ON_ERROR_STOP=1 -d nucleo"
cd /tmp
sudo -u postgres dropdb --if-exists nucleo
sudo -u postgres createdb nucleo
sudo -u postgres psql -X -q -d nucleo -c "alter database nucleo set search_path = \"\$user\", public, extensions"
$P -f /tmp/nucleo/bootstrap.sql
for f in $R/migrations/0*.sql; do
  $P -f "$f" > /tmp/nucleo/mig.log 2>&1 || { echo "ERRO em $(basename $f)"; cat /tmp/nucleo/mig.log; exit 1; }
done
echo "migrations ok"
fail=0
for t in ${TESTES:-$R/testes/0*_smoke.sql}; do
  out=$($P -f "$t" 2>&1) && echo "PASSOU $(basename $t)" || { echo "FALHOU $(basename $t)"; echo "$out" | grep -E "ERROR|FALHOU" | head -5; fail=1; }
done
exit $fail

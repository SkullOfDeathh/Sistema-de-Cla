#!/bin/bash
# monta supabase/testes/NNNN_smoke.sql = fixture + corpo
for c in /tmp/nucleo/corpo/*.sql; do
  n=$(basename $c .sql)
  { echo "-- Smoke test $n — rodar inteiro (psql ou execute_sql): termina em ROLLBACK, não deixa dados."
    echo "-- Sucesso = última linha 'OK $n'. Qualquer 'FALHOU: ...' (RAISE EXCEPTION) indica o caso quebrado."
    cat /tmp/nucleo/fixture.sql; echo; cat $c; echo "select 'OK $n' as resultado;"; echo "rollback;"; } > /home/claude/sistema-clas/supabase/testes/${n}_smoke.sql
done

#!/bin/bash
# Confere se os scripts que devem ser idênticos no qa-card e no qa-campo continuam iguais. Sai 1 se algum divergir.
cd "$(dirname "${BASH_SOURCE[0]}")/../plugins" || exit 1
RC=0
for f in guarda-qa.sh api-branch.sh migrar-local.sh login-api.sh sql-local.sh; do
  cmp -s "qa-card/skills/qa-card/scripts/$f" "qa-campo/skills/qa-campo/scripts/$f" && echo "ok      $f" || { echo "DIFERE  $f"; RC=1; }
done
exit $RC

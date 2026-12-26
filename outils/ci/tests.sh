#!/usr/bin/env bash
# Lance les tests rapides. Une erreur de script sans échec déclaré compte aussi comme un échec.
set -uo pipefail
echecs=0
for t in phase0 combat campagne ressources cadence; do
	echo "== $t"
	journal=$(mktemp)
	timeout 300 godot --headless --path . -s "tests/test_$t.gd" >"$journal" 2>&1
	code=$?
	cat "$journal"
	if [ $code -ne 0 ] || grep -q 'SCRIPT ERROR' "$journal" || ! grep -q ' 0 échec(s)\|^0 échec(s)' "$journal"; then
		echo "::error::Le test $t a échoué (code $code)."
		echecs=1
	fi
	rm -f "$journal"
done
exit $echecs

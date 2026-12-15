#!/usr/bin/env bash
# Parses every GDScript file and reports compile errors (CI helper).
cd "$(dirname "$0")/../.."
fail=0
for f in $(find scripts tests tools -name "*.gd"); do
  out=$(timeout 60 godot --headless --path . --check-only --script "res://$f" 2>&1 | grep -E "SCRIPT ERROR|Parse Error|Compile Error" | grep -vE "Identifier not found: (Settings|Sound|Registry|CombatFeel|GameEvents)|Failed to compile depended" )
  if [ -n "$out" ]; then echo "== $f"; echo "$out"; fail=1; fi
done
exit $fail

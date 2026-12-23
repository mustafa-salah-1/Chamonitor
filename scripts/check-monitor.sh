#!/bin/bash
# Checks whether this Mac can control each external monitor through its cable or adapter.
# Changes the brightness for two seconds, then restores it.
set -u
builtin_uuid="37D8832A-2D66-02CA-B9F7-8F30A301B230"  # every MacBook's own screen
if ! command -v m1ddc >/dev/null; then
  echo "m1ddc isn't installed. Run: brew install m1ddc"; exit 1
fi
found=0; working=0
while IFS= read -r line; do
  [[ $line =~ ^\[([0-9]+)\] ]] || continue
  number=${BASH_REMATCH[1]}
  [[ $line == *"$builtin_uuid"* ]] && continue
  found=1
  echo "Checking $line"
  before=$(m1ddc display "$number" get luminance 2>&1 </dev/null)
  if ! [[ $before =~ ^[0-9]+$ ]]; then
    echo "  NOT WORKING: ${before:-no answer}"
    continue
  fi
  echo "  Brightness now: $before"
  target=20; [ "$before" -le 30 ] && target=80
  m1ddc display "$number" set luminance "$target" >/dev/null </dev/null; sleep 2
  after=$(m1ddc display "$number" get luminance 2>&1 </dev/null)
  m1ddc display "$number" set luminance "$before" >/dev/null </dev/null
  if [ "$after" = "$target" ]; then
    echo "  WORKING: your adapter passes monitor commands."; working=1
  else
    echo "  UNCLEAR: asked for $target, but the monitor reported: $after. Did the screen change?"
  fi
done < <(m1ddc display list)
[ $found = 1 ] || echo "No external monitor found."
[ $working = 1 ]

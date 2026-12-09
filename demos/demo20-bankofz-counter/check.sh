#!/usr/bin/env bash
# Counter-race demo (design-time, no traces). Account-number allocation modelled relationally
# (the number is an abstract Ticket sort), so uniqueness is in the EPR fragment and `analyse` proves it.
#   allocate-atomic   : reserve + mark used in one step (ENQ held)       -> prevent duplicate PROVED
#   allocate-racy     : reserve, then commit later (lock dropped)         -> prevent duplicate REFUTED (names `reserve`)
#   allocate-twophase : split kept, but reserve claims + is guarded on it -> prevent duplicate PROVED (the clunky fix)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ALLIUM="${ALLIUM:-$(cat "$HERE/.allium-path" 2>/dev/null || echo allium)}"
for s in allocate-atomic allocate-racy allocate-twophase; do
  echo "### analyse spec/$s.allium"
  "$ALLIUM" analyse "$HERE/spec/$s.allium"
  echo
done

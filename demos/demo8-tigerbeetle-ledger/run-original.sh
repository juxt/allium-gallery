#!/usr/bin/env bash
# Run the unadulterated TigerBeetle and show it enforces debits_must_not_exceed_credits,
# the same rule Ledger.allium proves at design time. Captured against TigerBeetle 0.17.9.
# The binary is fetched into a scratch dir and is NOT committed anywhere.
set -euo pipefail

DIR="${TB_DIR:-/tmp/tb-run}"
ADDR="${TB_ADDR:-3000}"
mkdir -p "$DIR"; cd "$DIR"

if [ ! -x ./tigerbeetle ]; then
  echo "== fetching TigerBeetle =="
  curl -Lo tigerbeetle.zip https://mac.tigerbeetle.com
  unzip -o tigerbeetle.zip
fi
./tigerbeetle version

rm -f ./0_0.tigerbeetle
./tigerbeetle format --cluster=0 --replica=0 --replica-count=1 ./0_0.tigerbeetle
./tigerbeetle start --addresses="$ADDR" ./0_0.tigerbeetle >server.log 2>&1 &
SRV=$!
trap 'kill "$SRV" 2>/dev/null || true' EXIT
sleep 2

repl() { ./tigerbeetle repl --cluster=0 --addresses="$ADDR" --command="$1"; }

echo "== create flagged account 1 (debits_must_not_exceed_credits) =="
repl 'create_accounts id=1 code=1 ledger=1 flags=debits_must_not_exceed_credits;'
echo "== create account 2 =="
repl 'create_accounts id=2 code=1 ledger=1;'
echo "== overdraw account 1 against zero credits -> expect exceeds_credits =="
repl 'create_transfers id=1 debit_account_id=1 credit_account_id=2 amount=100 code=1 ledger=1;'
echo "== credit account 1 -> expect created =="
repl 'create_transfers id=2 debit_account_id=2 credit_account_id=1 amount=100 code=1 ledger=1;'
echo "== debit account 1 within limit -> expect created =="
repl 'create_transfers id=3 debit_account_id=1 credit_account_id=2 amount=100 code=1 ledger=1;'
echo "== lookup account 1 -> debits_posted=100, credits_posted=100 (at the bound) =="
repl 'lookup_accounts id=1;'

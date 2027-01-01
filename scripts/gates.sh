#!/usr/bin/env bash
# Every check of AGENTS.md's "Required Local Checks", in parallel parts.
#
#   scripts/gates.sh   run them all; exit 1 if one failed
#
# *Why:* one after the other the list takes most of half an hour, so every
# sprint wrote a script like this one into a directory that went with the
# session (Sprint 45 plan, Lane R). No check is left out and none is weakened:
# scripts/test_gates.py holds the list against AGENTS.md's, both ways.
#
# What runs beside what, and why it may:
# * The compile comes first, because credo, sobelow, dialyzer and the gettext
#   check read what it built; those then run beside each other.
# * `mix coveralls` runs the whole suite under MIX_ENV=test, which is what
#   `mix test` runs, so the two are one part.
# * The browser walks run in three partitions, as CI runs them, each with a
#   database of its own, and start when the suite has ended. Each of the two
#   fills the machine; started together, on three cores and on ten, a walk left
#   a page before its figures stood and a test of ten seconds took sixty.
#
#   GATES_LOG_DIR    a log per check (default tmp/gates)
#   GATES_MIX_IN     words put before every `mix` and every `npm` command, to
#                    run them in a container ("docker exec -w /app web")
#   GATES_MAX_CASES  test cases at once in the suite (default 8)
#   DATABASE_NAME    the suite's database (default portfolixir_test); the
#                    walks use <name>_walk1 to _walk3, made when absent
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2

logs="${GATES_LOG_DIR:-tmp/gates}"
db="${DATABASE_NAME:-portfolixir_test}"
cases="${GATES_MAX_CASES:-8}"
mkdir -p "$logs"
rm -f "$logs"/*.log "$logs"/*.exit

# check <name> <command...>: runs one check into its log and records its exit.
check() {
  local name="$1"; shift
  case "$1" in
    # shellcheck disable=SC2086 # the prefix is words on purpose
    mix | npm | env) set -- ${GATES_MIX_IN:-} "$@" ;;
  esac
  local began=$SECONDS
  "$@" > "$logs/$name.log" 2>&1
  local status=$?
  echo "$status" > "$logs/$name.exit"
  printf '%-14s exit %-3s %4ss\n' "$name" "$status" "$((SECONDS - began))"
}

began=$SECONDS
echo "gates on $(git rev-parse --short HEAD 2>/dev/null || echo '?'), logs in $logs"

(
  check format mix format --check-formatted
  check compile mix compile --force --warnings-as-errors
  check gettext mix gettext.extract --check-up-to-date
  check credo mix credo --strict &
  check sobelow mix sobelow --skip --exit --no-config &
  check dialyzer mix dialyzer --format short &
  (
    check unlock mix deps.unlock --check-unused
    check hex-audit mix hex.audit
    check deps-audit mix deps.audit
  ) &
  wait
) &

(
  check mcp-test npm test --prefix mcp-server
  check mcp-build npm run build --prefix mcp-server
  check mcp-audit npm audit --audit-level=high --prefix mcp-server
  check walk-audit npm audit --audit-level=high --prefix test/browser
  check pre-commit pre-commit run --all-files
) &

(
  check coveralls env MIX_ENV=test "DATABASE_NAME=$db" mix coveralls --max-cases "$cases"
  for part in 1 2 3; do
    check "walk$part-db" env MIX_ENV=test "DATABASE_NAME=${db}_walk$part" mix do ecto.create --quiet + ecto.migrate --quiet
  done
  for part in 1 2 3; do
    check "walk$part" env MIX_ENV=test "MIX_TEST_PARTITION=$part" "DATABASE_NAME=${db}_walk$part" mix test test/browser --only browser --partitions 3 &
  done
  wait
) &

wait

failed=()
for file in "$logs"/*.exit; do
  [ "$(cat "$file")" = 0 ] || failed+=("$(basename "$file" .exit)")
done

if [ "${#failed[@]}" -gt 0 ]; then
  echo "red after $((SECONDS - began))s: ${failed[*]}"
  for name in "${failed[@]}"; do echo "--- $logs/$name.log"; tail -n 15 "$logs/$name.log"; done
  exit 1
fi
echo "all green after $((SECONDS - began))s"

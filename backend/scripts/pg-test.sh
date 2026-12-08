#!/usr/bin/env bash
# Portable PostgreSQL helper for the backend test suite (Git Bash on Windows).
#
#   bash scripts/pg-test.sh          start PostgreSQL, run pytest, stop again
#   bash scripts/pg-test.sh start    start only
#   bash scripts/pg-test.sh stop     stop only
#   bash scripts/pg-test.sh status   report whether it is running
#
# PGTEST_BIN, PGTEST_DATA and PGTEST_PORT override the defaults below, and
# PYTHON selects the interpreter (the backend virtualenv is used by default).
set -euo pipefail

PORT="${PGTEST_PORT:-55432}"
PGBIN="${PGTEST_BIN:-$LOCALAPPDATA/pgsql/bin}"
PGDATA="${PGTEST_DATA:-$LOCALAPPDATA/pg17data}"
BACKEND_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG="$PGDATA/server.log"
DATABASE_URL="postgresql+psycopg://postgres@127.0.0.1:$PORT/postgres"

die() {
  echo "error: $*" >&2
  exit 1
}

server_status() {
  [ -x "$PGBIN/pg_ctl.exe" ] || die "PostgreSQL binaries not found: $PGBIN (set PGTEST_BIN)"
  "$PGBIN/pg_ctl.exe" -D "$(cygpath -w "$PGDATA")" status >/dev/null 2>&1
}

start_server() {
  [ -d "$PGBIN" ] || die "PostgreSQL binaries not found: $PGBIN (set PGTEST_BIN)"
  [ -d "$PGDATA" ] || die "data directory not found: $PGDATA (set PGTEST_DATA)"
  if server_status; then
    echo "PostgreSQL is already running on 127.0.0.1:$PORT"
    return 1
  fi
  "$PGBIN/postgres.exe" -D "$(cygpath -w "$PGDATA")" -p "$PORT" \
    -c listen_addresses=127.0.0.1 >>"$LOG" 2>&1 &
  for _ in $(seq 1 50); do
    if "$PGBIN/pg_isready.exe" -h 127.0.0.1 -p "$PORT" >/dev/null 2>&1; then
      echo "PostgreSQL started on 127.0.0.1:$PORT"
      return 0
    fi
    sleep 0.2
  done
  die "PostgreSQL did not become ready; see $LOG"
}

stop_server() {
  if ! server_status; then
    echo "PostgreSQL is not running"
    return 0
  fi
  "$PGBIN/pg_ctl.exe" -D "$(cygpath -w "$PGDATA")" stop -m fast >/dev/null
  echo "PostgreSQL stopped"
}

run_tests() {
  local started=0 status=0
  if server_status; then
    echo "PostgreSQL is already running on 127.0.0.1:$PORT"
  else
    start_server
    started=1
  fi
  cd "$BACKEND_DIR"
  local python="${PYTHON:-$BACKEND_DIR/.venv/Scripts/python.exe}"
  if [ ! -x "$python" ]; then
    python=python
  fi
  TEST_DATABASE_URL="$DATABASE_URL" "$python" -m pytest -q "$@" || status=$?
  if [ "$started" = 1 ]; then
    stop_server
  fi
  return "$status"
}

case "${1:-test}" in
  start) start_server || true ;;
  stop) stop_server ;;
  status) server_status && echo "PostgreSQL is running on 127.0.0.1:$PORT" ;;
  test) shift || true; run_tests "$@" ;;
  *) die "usage: $0 [start|stop|status|test]" ;;
esac

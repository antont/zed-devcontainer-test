#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZED="${ZED:-zed}"
PROJECT="${PROJECT:-$SCRIPT_DIR}"
ITERATIONS="${1:-100}"
TIMEOUT="${TIMEOUT:-120}"
LOG_DIR="${LOG_DIR:-$SCRIPT_DIR/logs}"
ZED_LOG="$HOME/Library/Logs/Zed/Zed.log"

pass=0
fail=0

mkdir -p "$LOG_DIR"

cleanup_docker() {
    local containers
    containers=$(docker ps -a --filter "label=devcontainer.local_folder=${PROJECT}" -q 2>/dev/null || true)
    if [[ -n "$containers" ]]; then
        docker rm -f $containers >/dev/null 2>&1 || true
    fi

    containers=$(docker ps -a --filter "name=devcontainer-test" -q 2>/dev/null || true)
    if [[ -n "$containers" ]]; then
        docker rm -f $containers >/dev/null 2>&1 || true
    fi

    local networks
    networks=$(docker network ls --filter "label=devcontainer.local_folder=${PROJECT}" -q 2>/dev/null || true)
    if [[ -n "$networks" ]]; then
        docker network rm $networks >/dev/null 2>&1 || true
    fi

    local volumes
    volumes=$(docker volume ls --filter "label=devcontainer.local_folder=${PROJECT}" -q 2>/dev/null || true)
    if [[ -n "$volumes" ]]; then
        docker volume rm $volumes >/dev/null 2>&1 || true
    fi
}

cleanup_zed() {
    local pid=$1
    if kill -0 "$pid" 2>/dev/null; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
}

# Tail Zed.log from a starting line, looking for success or failure
wait_for_result() {
    local start_line=$1
    local deadline=$((SECONDS + TIMEOUT))
    while [[ $SECONDS -lt $deadline ]]; do
        # Check for failure
        if tail -n +"$start_line" "$ZED_LOG" 2>/dev/null | grep -q "Failed to open project\|Failed to start dev container\|DevContainer creation failed"; then
            return 1
        fi

        # Check for success: remote server is connected
        if tail -n +"$start_line" "$ZED_LOG" 2>/dev/null | grep -q "SshRemoteClient connected!"; then
            return 0
        fi

        sleep 1
    done
    return 2
}

extract_error() {
    local start_line=$1
    tail -n +"$start_line" "$ZED_LOG" 2>/dev/null \
        | grep -o "Failed to open project:.*\|Failed to start dev container.*\|DevContainer creation failed.*" \
        | head -1
}

echo "Stress test: $ITERATIONS iterations"
echo "Zed: $ZED"
echo "Project: $PROJECT"
echo "Timeout per iteration: ${TIMEOUT}s"
echo "Zed log: $ZED_LOG"
echo "Run logs: $LOG_DIR"
echo "---"

for i in $(seq 1 "$ITERATIONS"); do
    logfile="$LOG_DIR/run-$(printf '%03d' "$i").log"
    echo -n "[$i/$ITERATIONS] "

    cleanup_docker

    # Record where the log file is now so we only look at new lines
    log_start=$(wc -l < "$ZED_LOG" 2>/dev/null || echo 0)
    log_start=$((log_start + 1))

    # Start Zed
    "$ZED" --dev-container "$PROJECT" &
    zed_pid=$!

    wait_for_result "$log_start"
    result=$?

    # Save this run's log lines
    tail -n +"$log_start" "$ZED_LOG" > "$logfile" 2>/dev/null || true

    case $result in
        0)
            echo "PASS"
            ((pass++))
            ;;
        1)
            error=$(extract_error "$log_start")
            echo "FAIL: ${error:-unknown error}"
            ((fail++))
            ;;
        2)
            echo "FAIL: timeout after ${TIMEOUT}s"
            ((fail++))
            ;;
    esac

    cleanup_zed "$zed_pid"
    cleanup_docker

    sleep 1
done

echo "---"
echo "Results: $pass passed, $fail failed out of $ITERATIONS"
if [[ $fail -gt 0 ]]; then
    echo "Failed run logs in: $LOG_DIR"
fi
exit $((fail > 0 ? 1 : 0))

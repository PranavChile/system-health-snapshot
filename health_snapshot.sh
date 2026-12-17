#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="/etc/health-snapshot/snapshot.conf"
SAVE_REPORT=false

usage() {
  echo "Usage: $0 [--save]"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --save) SAVE_REPORT=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

if [[ -r "$CONFIG_FILE" ]]; then
  # shellcheck source=/etc/health-snapshot/snapshot.conf
  source "$CONFIG_FILE"
else
  DISK_WARN_PCT=80
  TOP_PROC_COUNT=5
  JOURNAL_ERR_LINES=15
  SNAPSHOT_DIR="/var/log/health-snapshots"
fi

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

HOSTNAME_VAL="$(hostname)"
KERNEL_VAL="$(uname -r)"
OS_VAL="$(. /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-Linux}" || uname -s)"
UPTIME_VAL="$(uptime -p 2>/dev/null || uptime)"
LOAD_VAL="$(awk '{print $1, $2, $3}' /proc/loadavg 2>/dev/null || echo "N/A")"
NOW_HUMAN="$(date '+%Y-%m-%d %H:%M:%S %Z')"
NOW_FILE="$(date '+%Y-%m-%d_%H-%M-%S')"

ALERTS=()

# Check disk thresholds
if have_cmd df; then
  while read -r fs size used avail pct mount; do
    pct_num="${pct%%%}"
    if [[ "$pct_num" =~ ^[0-9]+$ ]] && [[ "$pct_num" -ge "$DISK_WARN_PCT" ]]; then
      ALERTS+=("High disk usage on ${mount} (${fs}): ${pct} (threshold:${DISK_WARN_PCT}%)")
    fi
  done < <(df -hP | awk 'NR>1 {print $1, $2, $3, $4, $5, $6}')
fi

# Check failed systemd units
FAILED_UNITS=""
if have_cmd systemctl; then
  FAILED_UNITS="$(systemctl --failed --no-legend 2>/dev/null || true)"
  if [[ -n "$FAILED_UNITS" ]]; then
    ALERTS+=("Failed systemd unit(s) detected")
  fi
fi

generate_report() {
  echo "# System Health Snapshot — ${HOSTNAME_VAL}"
  echo "- **Generated:** ${NOW_HUMAN}"
  echo "- **OS / Kernel:** ${OS_VAL} (${KERNEL_VAL})"
  echo "- **Uptime:** ${UPTIME_VAL}"
  echo "- **Load Average (1m / 5m / 15m):** ${LOAD_VAL}"
  echo ""

  echo "## Anomaly Summary"
  if [[ "${#ALERTS[@]}" -eq 0 ]]; then
    echo "- Status: **OK** — No disk mounts at or above ${DISK_WARN_PCT}% and no failed systemd units."
  else
    echo "- Status: **ATTENTION REQUIRED**"
    for item in "${ALERTS[@]}"; do
      echo "  - ${item}"
    done
  fi
  echo ""

  echo "## Memory & Swap"
  if have_cmd free; then
    echo '```text'
    free -h
    echo '```'
  else
    echo "Command 'free' not available."
  fi
  echo ""

  echo "## Top ${TOP_PROC_COUNT} Processes by Memory"
  echo '```text'
  ps -eo pid,ppid,cmd,%mem,%cpu --sort=-%mem | head -n "$((TOP_PROC_COUNT + 1))"
  echo '```'
  echo ""

  echo "## Top ${TOP_PROC_COUNT} Processes by CPU"
  echo '```text'
  ps -eo pid,ppid,cmd,%cpu,%mem --sort=-%cpu | head -n "$((TOP_PROC_COUNT + 1))"
  echo '```'
  echo ""

  echo "## Filesystem Usage"
  if have_cmd df; then
    echo '```text'
    df -hP
    echo '```'
  else
    echo "Command 'df' not available."
  fi
  echo ""

  echo "## Listening Sockets & Ports"
  if have_cmd ss; then
    echo '```text'
    ss -tulnp 2>/dev/null || ss -tuln
    echo '```'
  elif have_cmd netstat; then
    echo '```text'
    netstat -tulnp 2>/dev/null || netstat -tuln
    echo '```'
  else
    echo "Neither 'ss' nor 'netstat' is available."
  fi
  echo ""

  echo "## Failed systemd Units"
  if have_cmd systemctl; then
    if [[ -n "$FAILED_UNITS" ]]; then
      echo '```text'
      echo "$FAILED_UNITS"
      echo '```'
    else
      echo "No failed systemd units."
    fi
  else
    echo "Command 'systemctl' not available."
  fi
  echo ""

  echo "## Recent Error Logs (journalctl)"
  if have_cmd journalctl; then
    echo '```text'
    journalctl -p err -n "$JOURNAL_ERR_LINES" --no-pager 2>/dev/null || echo "Unable to read journalctl errors (check permissions)."
    echo '```'
  else
    echo "Command 'journalctl' not available."
  fi
}

REPORT_CONTENT="$(generate_report)"
printf "%s\n" "$REPORT_CONTENT"

if [[ "$SAVE_REPORT" == "true" ]]; then
  mkdir -p "$SNAPSHOT_DIR"
  OUT_FILE="${SNAPSHOT_DIR}/snapshot_${NOW_FILE}.md"
  printf "%s\n" "$REPORT_CONTENT" > "$OUT_FILE"
  echo "Saved snapshot to: ${OUT_FILE}" >&2
fi

# System Health Snapshot Generator

A lightweight, read-only Linux diagnostic utility written in Bash that consolidates system uptime, CPU/memory pressure, disk usage, listening sockets, failed `systemd` units, and recent error logs into a single structured Markdown report.

Built for fast first-response troubleshooting, baseline audits, and automated periodic health logging via `systemd` timers.

## Features
- **Upfront Anomaly Summary:** Flags filesystems at or above the configured disk threshold (default `80%`) and any failed `systemd` units right at the top of the report.
- **Portable & Defensive:** Checks command availability (`df`, `free`, `ss`/`netstat`, `systemctl`, `journalctl`) before execution so it runs cleanly on full VMs and minimal environments.
- **Read-Only & Safe:** Makes no destructive system changes; safe to run during live incidents or interviews.
- **Optional File Archiving:** Prints to `stdout` by default and saves timestamped Markdown reports with `--save`.
- **Automated Scheduling:** Includes a `systemd` oneshot service and timer for periodic snapshots (every 6 hours).

## Project Structure
```text
/opt/health-snapshot/health_snapshot.sh    # Main diagnostic script
/etc/health-snapshot/snapshot.conf         # Threshold and path configuration
/etc/systemd/system/health-snapshot.service
/etc/systemd/system/health-snapshot.timer
/var/log/health-snapshots/                 # Saved timestamped Markdown reports

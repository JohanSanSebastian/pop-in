#!/usr/bin/env bash
set -euo pipefail
source "${LP_ROOT:-/opt/lemonpepper}/lib/common.sh"
require_root
load_config
cat > /etc/cron.d/lemonpepper-backup <<EOF
# Nightly lemonpepper backup
0 ${BACKUP_HOUR:-3} * * * root /usr/local/bin/lemonpepper backup >> /var/log/lemonpepper-backup.log 2>&1
EOF
ok "nightly backup at ${BACKUP_HOUR:-3}:00 -> $BACKUP_DIR (keeping $BACKUP_KEEP)"

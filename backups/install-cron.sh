#!/usr/bin/env bash
set -euo pipefail
source "${POPIN_ROOT:-/opt/pop-in}/lib/common.sh"
require_root
load_config
cat > /etc/cron.d/pop-in-backup <<EOF
# Nightly pop-in backup
0 ${BACKUP_HOUR:-3} * * * root /usr/local/bin/pop-in backup >> /var/log/pop-in-backup.log 2>&1
EOF
ok "nightly backup at ${BACKUP_HOUR:-3}:00 -> $BACKUP_DIR (keeping $BACKUP_KEEP)"

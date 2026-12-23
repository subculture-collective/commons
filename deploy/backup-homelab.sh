#!/usr/bin/env bash
set -euo pipefail
# Settings come from the unit's EnvironmentFile (/etc/commons/backup.env):
#   COMMONS_RESTIC_REPO  restic repository, e.g. sftp:backup@192.0.2.50:/srv/backups/commons/restic
#   COMMONS_SFTP_KEY     private key used for the sftp connection, e.g. /root/.ssh/id_ed25519
repo=${COMMONS_RESTIC_REPO:?set COMMONS_RESTIC_REPO to the restic repository}
sftp_key=${COMMONS_SFTP_KEY:?set COMMONS_SFTP_KEY to the sftp private key path}
exec 9>/run/commons-backup.lock
flock -n 9
root=/srv/apps/projects/commons
stamp=$(date -u +%Y%m%dT%H%M%SZ)
snapshot="$root/backups/commons-$stamp.sqlite"
export RESTIC_PASSWORD_FILE=/etc/nuc-router-backup/restic-password
sftp_args="-i $sftp_key -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/root/.ssh/known_hosts"
docker compose --env-file "$root/.env" -p commons -f "$root/current/compose.yaml" -f "$root/current/deploy/compose.homelab.yaml" exec -T app node scripts/backup.mjs "/backups/commons-$stamp.sqlite"
restic -r "$repo" -o "sftp.args=$sftp_args" backup --tag commons "$snapshot" "$root/.env" "$root/current/compose.yaml" "$root/current/deploy" "$root/operations"
restic -r "$repo" -o "sftp.args=$sftp_args" forget --tag commons --group-by host,tags --keep-daily 7 --keep-weekly 4
# Only local Commons snapshots older than the off-host retention window are removed.
find "$root/backups" -maxdepth 1 -type f -name 'commons-*.sqlite' -mtime +35 -delete

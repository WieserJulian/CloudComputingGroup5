#!/usr/bin/env bash
# Registers this VM as a node in the Panel and runs Wings on it as a systemd service. Safe to run again.
# Needs root or passwordless sudo. FQDN is set by wings.tf.
set -euo pipefail

VERSION=v1.11.13
artisan() { docker exec panel php artisan "$@"; }

# First run only. Limits are in MB; change them later in the Panel (Nodes -> Settings).
if ! artisan p:node:configuration 1 >/dev/null 2>&1; then
  artisan p:location:make --no-interaction --short=local --long="OpenTofu VM" || true # exists if an earlier run stopped here
  artisan p:node:make --no-interaction --name="$FQDN" --description="Wings on the OpenTofu VM" --locationId=1 \
    --fqdn="$FQDN" --public=1 --scheme=http --proxy=0 --maintenance=0 \
    --maxMemory=4096 --overallocateMemory=0 --maxDisk=20000 --overallocateDisk=0 \
    --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
fi
config=$(artisan p:node:configuration 1)

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL -o "$tmp" "https://github.com/pterodactyl/wings/releases/download/$VERSION/wings_linux_$(dpkg --print-architecture)"

sudo -n mkdir -p /etc/pterodactyl
sudo -n install -m 600 /dev/stdin /etc/pterodactyl/config.yml <<<"$config"
sudo -n install -m 755 "$tmp" /usr/local/bin/wings
sudo -n install -m 644 "$(dirname "$0")/wings.service" /etc/systemd/system/wings.service
sudo -n systemctl daemon-reload
sudo -n systemctl enable wings
sudo -n systemctl restart wings

# Any HTTP answer (401 without a token) means Wings is up
curl -s -o /dev/null --retry 12 --retry-delay 5 --retry-connrefused http://127.0.0.1:8080 ||
  { sudo -n journalctl -u wings -n 30 --no-pager; exit 1; }

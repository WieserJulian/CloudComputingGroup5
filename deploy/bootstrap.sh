#!/bin/ash
set -eu
cd /app
ln -sf /app/var/.env /app/.env

query() {
    MYSQL_PWD="$DB_PASSWORD" mariadb --skip-ssl -h "$DB_HOST" -u "$DB_USERNAME" -N "$DB_DATABASE" -e "$1"
}

case "$PANEL_HOST" in
    ''|*[!a-zA-Z0-9.-]*) echo "Invalid PANEL_HOST" >&2; exit 1 ;;
esac
for limit in "$WINGS_MEMORY_MB" "$WINGS_DISK_MB"; do
    case "$limit" in
        ''|*[!0-9]*) echo "Invalid Wings limit" >&2; exit 1 ;;
    esac
    [ "$limit" -gt 0 ] || exit 1
done

admins=$(query "SELECT COUNT(*) FROM users WHERE root_admin = 1")
if [ "$admins" = 0 ]; then
    php artisan p:user:make --no-interaction --admin=1 --username=admin \
        --name-first=Admin --name-last=Admin --email="$APP_SERVICE_AUTHOR" --password="$ADMIN_PASSWORD"
fi

location=$(query "SELECT id FROM locations ORDER BY id LIMIT 1")
if [ -z "$location" ]; then
    php artisan p:location:make --no-interaction --short=local --long="OpenTofu VM"
    location=$(query "SELECT id FROM locations WHERE short='local'")
fi

node=$(query "SELECT id FROM nodes WHERE fqdn='$PANEL_HOST'")
if [ -z "$node" ]; then
    php artisan p:node:make --no-interaction --name="$PANEL_HOST" --description="Wings on the OpenTofu VM" \
        --locationId="$location" --fqdn="$PANEL_HOST" --public=1 --scheme=http --proxy=0 \
        --maintenance=0 --maxMemory="$WINGS_MEMORY_MB" --overallocateMemory=0 \
        --maxDisk="$WINGS_DISK_MB" --overallocateDisk=0 --uploadSize=100 \
        --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
    node=$(query "SELECT id FROM nodes WHERE fqdn='$PANEL_HOST'")
fi
case "$node" in
    ''|*[!0-9]*) echo "Expected one Wings node for $PANEL_HOST" >&2; exit 1 ;;
esac
query "UPDATE nodes SET memory=$WINGS_MEMORY_MB, disk=$WINGS_DISK_MB WHERE id=$node"

umask 077
config=/etc/pterodactyl/config.yml
tmp=$(mktemp "$config.XXXXXX")
trap 'rm -f "$tmp"' EXIT
php artisan p:node:configuration "$node" > "$tmp"
grep -q '^token:' "$tmp"
mv "$tmp" "$config"

#!/usr/bin/env bash
# Netifi Cloud — Agent Installer
# Targets: AlmaLinux 9 / Rocky Linux 9
# Run as root: curl -fsSL https://install.netifi.cloud | bash

set -euo pipefail

NETIFI_VERSION="${NETIFI_VERSION:-latest}"
AGENT_PORT="${AGENT_PORT:-8181}"
HMAC_SECRET="${HMAC_SECRET:-}"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

log()    { echo -e "${GREEN}[netifi]${NC} $*"; }
warn()   { echo -e "${YELLOW}[warn]${NC}  $*"; }
error()  { echo -e "${RED}[error]${NC} $*" >&2; exit 1; }

[[ $EUID -ne 0 ]] && error "Must be run as root"
[[ -z "$HMAC_SECRET" ]] && error "HMAC_SECRET env var is required (get it from the admin panel)"

# ── Detect OS ─────────────────────────────────────────────────────────────────
. /etc/os-release
[[ "$ID" != "almalinux" && "$ID" != "rocky" ]] && warn "Untested OS: $ID. Proceeding anyway."

log "Installing Netifi Cloud Agent on $PRETTY_NAME"

# ── System packages ───────────────────────────────────────────────────────────
log "Installing base packages..."
dnf install -y epel-release
dnf install -y \
  nginx httpd \
  firewalld fail2ban \
  restic \
  acme.sh \
  curl wget git unzip

# ── PHP (Remi repo, multi-version) ────────────────────────────────────────────
log "Setting up PHP (Remi repo)..."
dnf install -y https://rpms.remirepo.net/enterprise/remi-release-9.rpm || true
for ver in 7.4 8.0 8.1 8.2 8.3; do
  dnf install -y "php${ver//./}-php-fpm" "php${ver//./}-php-cli" \
    "php${ver//./}-php-mysqlnd" "php${ver//./}-php-pgsql" \
    "php${ver//./}-php-mbstring" "php${ver//./}-php-xml" \
    "php${ver//./}-php-curl" "php${ver//./}-php-zip" || warn "PHP $ver not available"
done

# ── MySQL 8.0 ─────────────────────────────────────────────────────────────────
log "Installing MySQL 8.0..."
dnf install -y mysql-server || {
  # Community repo fallback
  dnf install -y https://dev.mysql.com/get/mysql80-community-release-el9-5.noarch.rpm || true
  dnf install -y mysql-community-server
}
systemctl enable --now mysqld
log "MySQL installed. Root password in: /var/log/mysqld.log"

# ── PostgreSQL 15 ─────────────────────────────────────────────────────────────
log "Installing PostgreSQL 15..."
dnf install -y https://download.postgresql.org/pub/repos/yum/reporpms/EL-9-x86_64/pgdg-redhat-repo-latest.noarch.rpm || true
dnf install -y postgresql15-server postgresql15
/usr/pgsql-15/bin/postgresql-15-setup initdb || true
systemctl enable --now postgresql-15

# ── PowerDNS ──────────────────────────────────────────────────────────────────
log "Installing PowerDNS..."
dnf install -y pdns pdns-backend-sqlite3 || warn "PowerDNS not available in repos"
systemctl enable --now pdns || true

# ── Nginx + Apache hybrid config ──────────────────────────────────────────────
log "Configuring Nginx/Apache hybrid mode..."
# Nginx on port 80/443, Apache on port 8080
sed -i 's/^Listen 80/Listen 8080/' /etc/httpd/conf/httpd.conf 2>/dev/null || true
sed -i 's/^Listen 443//' /etc/httpd/conf/httpd.conf 2>/dev/null || true

systemctl enable --now nginx
systemctl enable --now httpd

# ── Firewall ──────────────────────────────────────────────────────────────────
log "Configuring firewall..."
systemctl enable --now firewalld
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
firewall-cmd --permanent --add-service=ssh
firewall-cmd --reload

# ── Netifi Agent ──────────────────────────────────────────────────────────────
log "Installing Netifi Cloud Agent..."
mkdir -p /opt/netifi/agent /var/log/netifi

# Download agent binary
if [[ "$NETIFI_VERSION" == "latest" ]]; then
  AGENT_BIN_URL="https://dl.netifi.cloud/agent/latest/netifi-agent-linux-amd64"
else
  AGENT_BIN_URL="https://dl.netifi.cloud/agent/${NETIFI_VERSION}/netifi-agent-linux-amd64"
fi

# If binary not downloadable, build from source
if ! curl -fsSL "$AGENT_BIN_URL" -o /opt/netifi/agent/netifi-agent 2>/dev/null; then
  warn "Could not download binary — building from source requires Go 1.22+"
  if command -v go &>/dev/null; then
    cd /tmp && git clone --depth 1 https://github.com/netifi-cloud/panel.git netifi-panel 2>/dev/null || true
    log "Build from source not available in installer — place binary manually at /opt/netifi/agent/netifi-agent"
  fi
else
  chmod +x /opt/netifi/agent/netifi-agent
fi

# ── Systemd service ───────────────────────────────────────────────────────────
MYSQL_ROOT_PASS=$(grep 'temporary password' /var/log/mysqld.log 2>/dev/null | tail -1 | awk '{print $NF}' || echo "")
MYSQL_DSN="root:${MYSQL_ROOT_PASS}@tcp(127.0.0.1:3306)/"
PG_DSN="host=127.0.0.1 port=5432 user=postgres dbname=postgres sslmode=disable"

cat > /etc/systemd/system/netifi-agent.service <<EOF
[Unit]
Description=Netifi Cloud Agent
After=network.target mysqld.service postgresql-15.service

[Service]
Type=simple
User=root
WorkingDirectory=/opt/netifi/agent
ExecStart=/opt/netifi/agent/netifi-agent
Restart=always
RestartSec=5

# Security: agent ONLY listens on localhost
Environment=AGENT_BIND=127.0.0.1
Environment=AGENT_PORT=${AGENT_PORT}
Environment=AGENT_HMAC_SECRET=${HMAC_SECRET}
Environment=AGENT_MYSQL_DSN=${MYSQL_DSN}
Environment=AGENT_POSTGRES_DSN=${PG_DSN}

StandardOutput=append:/var/log/netifi/agent.log
StandardError=append:/var/log/netifi/agent-error.log

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable netifi-agent

log "✓ Installation complete!"
echo ""
echo "Next steps:"
echo "  1. Add this server in the Netifi admin panel"
echo "  2. systemctl start netifi-agent"
echo "  3. Check logs: journalctl -u netifi-agent -f"
echo ""
echo "Agent listens on: 127.0.0.1:${AGENT_PORT} (localhost only)"

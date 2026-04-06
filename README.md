# Netifi Installer

Install scripts and systemd unit files for setting up Netifi Cloud managed servers.

## What it installs

- `netifi-agent` — the execution agent that manages web hosting, databases, mail, and more
- `netifi-agent-mail` — mail service agent (Postfix, Dovecot, queue management)
- `netifi-agent-monitor` — metrics collection and quota monitoring
- `netifi` CLI — command-line tool for server administrators

## Quick Install

From the Netifi admin panel: **Servers → Add Server → copy the install command**

Or manually:

```bash
curl -fsSL https://get.netifi.cloud/install.sh | bash -s -- \
  --hmac-secret YOUR_HMAC_SECRET \
  --core-url https://your-panel.com
```

## Install Modes

```
[1] Standard    — 3 agent processes (recommended for most deployments)
[2] Minimal     — 1 process (low RAM environments, under 512 MB)
[3] Distributed — per-service processes (large deployments, 10+ servers)
```

## Manual Setup

```bash
git clone https://github.com/NetifiPvtLtd/netifi-installer.git
cd netifi-installer

# Copy and edit config
cp agent.env.example /etc/netifi/agent.env
cp core.env.example /etc/netifi/core.env
# Edit /etc/netifi/agent.env with your HMAC secret and core URL

# Install systemd units
cp netifi-agent.service /etc/systemd/system/
cp netifi-core.service /etc/systemd/system/

systemctl daemon-reload
systemctl enable --now netifi-agent
systemctl enable --now netifi-core
```

## Requirements

- Ubuntu 22.04 LTS or Ubuntu 24.04 LTS
- systemd
- Nginx 1.18+ (for web hosting)
- MySQL 8.0+ and/or PostgreSQL 13+ (for database hosting)
- Postfix 3.5+ and Dovecot 2.3+ (for mail hosting — optional)

## License

MIT — see [LICENSE](LICENSE)

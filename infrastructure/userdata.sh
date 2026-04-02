#!/bin/bash
set -euo pipefail

NEXUS_VERSION="${nexus_version}"
NEXUS_HOME="/opt/nexus"
NEXUS_DATA="/opt/nexus/sonatype-work"
NEXUS_USER="nexus"
DOWNLOAD_URL="https://download.sonatype.com/nexus/3/nexus-$${NEXUS_VERSION}-unix.tar.gz"

# ── System updates & Java 17 ──────────────────────────────────────────────────
dnf update -y
dnf install -y java-17-amazon-corretto-headless wget

# ── Create nexus user ─────────────────────────────────────────────────────────
useradd -r -m -d "$NEXUS_HOME" -s /bin/bash "$NEXUS_USER"

# ── Download & extract Nexus ──────────────────────────────────────────────────
cd /tmp
wget -q "$DOWNLOAD_URL" -O nexus.tar.gz
tar -xzf nexus.tar.gz -C /opt
EXTRACTED_DIR=$(ls /opt | grep "nexus-" | head -1)
mv "/opt/$${EXTRACTED_DIR}" "$NEXUS_HOME/nexus"

# ── Set ownership ─────────────────────────────────────────────────────────────
chown -R "$NEXUS_USER":"$NEXUS_USER" "$NEXUS_HOME"

# ── Configure nexus to run as nexus user ──────────────────────────────────────
echo "run_as_user=\"$NEXUS_USER\"" > "$NEXUS_HOME/nexus/bin/nexus.rc"

# ── Increase file descriptors ─────────────────────────────────────────────────
cat >> /etc/security/limits.conf <<EOF
$NEXUS_USER - nofile 65536
EOF

# ── Systemd service ───────────────────────────────────────────────────────────
cat > /etc/systemd/system/nexus.service <<EOF
[Unit]
Description=Sonatype Nexus Repository Manager
After=network.target

[Service]
Type=forking
LimitNOFILE=65536
ExecStart=$NEXUS_HOME/nexus/bin/nexus start
ExecStop=$NEXUS_HOME/nexus/bin/nexus stop
User=$NEXUS_USER
Restart=on-abort
TimeoutSec=600

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable nexus
systemctl start nexus

# ── Set initial admin password ────────────────────────────────────────────────
# Wait for Nexus to create the nexus3 data directory on first boot,
# then write the initial admin password before the setup wizard runs.
echo "Waiting for Nexus data directory..."
for i in $(seq 1 30); do
  if [ -d "$NEXUS_DATA/nexus3" ]; then
    break
  fi
  sleep 10
done

mkdir -p "$NEXUS_DATA/nexus3"
echo -n "nexusadmin" > "$NEXUS_DATA/nexus3/admin.password"
chown "$NEXUS_USER":"$NEXUS_USER" "$NEXUS_DATA/nexus3/admin.password"
echo "Initial admin password set."

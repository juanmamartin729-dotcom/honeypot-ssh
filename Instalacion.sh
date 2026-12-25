#!/usr/bin/env bash
# Honeypot SSH con Cowrie en Ubuntu Server 24.04. Al ejecutarlo usa sudo para dicho script "instalacion.sh"
set -e

LOG_DIR="/home/${SUDO_USER:-$USER}/cowrie/log"

# 1. Sistema y SSH
apt update && apt upgrade -y
apt install -y openssh-server

# 2. Mover el SSH real al puerto 3456
sed -i 's/^#\?Port .*/Port 3456/' /etc/ssh/sshd_config
grep -q "^Port 3456" /etc/ssh/sshd_config || echo "Port 3456" >> /etc/ssh/sshd_config
systemctl disable --now ssh.socket
systemctl restart ssh

# 3. Docker
apt install -y docker.io
systemctl enable --now docker

# 4. Cowrie en Docker (puerto 22 -> 2222 del contenedor)
mkdir -p "$LOG_DIR"
chown -R 999:999 "$LOG_DIR"
docker rm -f cowrie 2>/dev/null || true
docker run -d --name cowrie --restart unless-stopped -p 22:2222 \
  -v "$LOG_DIR:/cowrie/cowrie-git/var/log/cowrie" \
  cowrie/cowrie:latest

echo "Listo. Honeypot en el puerto 22, SSH real en el 3456."

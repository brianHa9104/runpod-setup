#!/usr/bin/env bash

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

echo "===== Installing packages ====="
apt-get update
apt-get install -y openssh-server iproute2 procps

echo "===== Preparing SSH directories ====="
mkdir -p /run/sshd /root/.ssh
chmod 700 /root/.ssh

touch /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys

echo "===== Generating SSH host keys ====="
ssh-keygen -A

echo "===== Configuring SSH server ====="
mkdir -p /etc/ssh/sshd_config.d

cat > /etc/ssh/sshd_config.d/00-runpod.conf <<'CONF'
Port 22
PermitRootLogin prohibit-password
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
CONF

echo "===== Validating SSH configuration ====="
/usr/sbin/sshd -t

echo "===== Starting SSH server ====="
if pgrep -x sshd > /dev/null; then
    echo "SSH server is already running"
else
    /usr/sbin/sshd
fi

echo "===== Checking SSH process ====="
ps aux | grep '[s]shd' || true

echo "===== Checking TCP port 22 ====="
ss -lntp 'sport = :22'

echo "===== Checking authorized keys ====="
if [ -s /root/.ssh/authorized_keys ]; then
    echo "[OK] Authorized keys found"
else
    echo "[WARNING] authorized_keys is empty"
    echo "Please add your SSH public key"
fi

echo "===== SSH setup completed ====="

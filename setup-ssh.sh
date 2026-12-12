#!/usr/bin/env bash
set -euo pipefail
umask 077

die() { echo "[ERROR] $*" >&2; exit 1; }

# Require an existing key or one trusted public key before installing anything.
(( EUID == 0 )) || die "Run as root inside the Pod."
(( $# <= 1 )) || die "Usage: $0 [public-key.pub]"
auth=/root/.ssh/authorized_keys
key=
if (( $# )); then
    [[ -r $1 ]] || die "Cannot read public key file."
    key=$(cat -- "$1")
    [[ $key != *$'\n'* && $key =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521))[[:space:]] ]] ||
        die "Expected a single OpenSSH public key."
elif [[ ! -s $auth ]]; then
    die "No authorized keys. Run $0 /path/to/your-key.pub with a trusted public key."
fi

if ! command -v sshd >/dev/null || ! command -v ss >/dev/null || ! command -v ssh-keygen >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    echo "[SSH] Installing OpenSSH and iproute2"
    (umask 022; apt-get update && apt-get install -y --no-install-recommends openssh-server iproute2)
fi

# Preserve existing keys. Compare key type and data independently of comments.
install -d -m 0755 /run/sshd /etc/ssh/sshd_config.d
install -d -m 0700 /root/.ssh
touch "$auth"
chmod 600 "$auth"
if [[ -n $key ]]; then
    ssh-keygen -lf - <<<"$key" >/dev/null || die "Invalid public key."
    read -r kind blob _ <<<"$key"
    if ! awk -v k="$kind" -v b="$blob" '$1==k && $2==b {found=1} END{exit !found}' "$auth"; then
        if [[ -s $auth && -n $(tail -c1 "$auth") ]]; then printf '\n' >>"$auth"; fi
        printf '%s %s\n' "$kind" "$blob" >>"$auth"
    fi
fi
ssh-keygen -lf "$auth" >/dev/null || die "No valid authorized keys."

# Generate missing host keys and configure key-only root access.
ssh-keygen -A
cat > /etc/ssh/sshd_config.d/00-runpod.conf <<'CONF'
Port 22
PermitRootLogin prohibit-password
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
CONF

# Check the effective configuration, including any settings inherited from the image.
/usr/sbin/sshd -t
config=$(/usr/sbin/sshd -T)
for setting in 'port 22' 'passwordauthentication no' 'kbdinteractiveauthentication no' 'pubkeyauthentication yes'; do
    grep -Fxq "$setting" <<<"$config" || die "Check sshd settings: expected $setting"
done
grep -Eq '^permitrootlogin (without-password|prohibit-password)$' <<<"$config" || die "Check PermitRootLogin"

# Only reload a verified sshd process. A reset can leave a stale PID file.
if [[ -s /run/sshd.pid ]] && pid=$(cat /run/sshd.pid) && [[ $pid =~ ^[1-9][0-9]*$ && $(cat "/proc/$pid/comm" 2>/dev/null) == sshd ]]; then
    kill -HUP "$pid"
else
    /usr/sbin/sshd
fi

# Report the fingerprint once sshd owns the listening socket.
for attempt in {1..10}; do
    if ss -H -lntp 'sport = :22' | grep -q '"sshd"'; then
        echo "[OK] SSH listening on TCP 22. Verify this host fingerprint before connecting:"
        ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
        exit 0
    fi
    sleep 0.3
done
die "sshd did not bind TCP 22."

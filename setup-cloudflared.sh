#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
[[ $(uname -sm) == 'Linux x86_64' ]] || { echo 'Linux amd64 required' >&2; exit 1; }

# The same installer supports Caddy alone or Caddy with Cloudflare Tunnel.
tunnel=0
if [[ -n ${CLOUDFLARE_TUNNEL_TOKEN:-} ]]; then tunnel=1; fi
: "${VLLM_API_KEY:?Set the same key used by vLLM}"

# Hold the lock across startup and inherit it in the gateway process.
dir=/run/omnicrafts-tunnel
mkdir -p "$dir"
exec 9>"$dir/lock"

# An unauthenticated 401 confirms the gateway is enforcing its key.
ready() {
    [[ $(curl -s --max-time 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:18000/) == 401 ]] &&
        { (( ! tunnel )) || curl -fs --max-time 2 http://127.0.0.1:20241/ready >/dev/null; }
}
if ! flock -n 9; then
    ready || { echo "Gateway locked. Check $dir/tunnel.log and the running mode." >&2; exit 1; }
    echo 'Gateway already running. Stop it first to change configuration.'
    exit 0
fi

# Verify each new download against its pinned checksum before installation.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
download() {
    curl -fsSL --retry 3 --proto '=https' "$1" -o "$tmp/$2"
    echo "$3  $tmp/$2" | sha256sum -c -
}
if (( tunnel )) && [[ ! -x $dir/cloudflared ]]; then
    download https://github.com/cloudflare/cloudflared/releases/download/2026.12.0/cloudflared-linux-amd64 \
        cloudflared \
        55a73f40dfac9bee4a3bde83d8e8ff9364ba35816c4921adca949dc4fb9ba3ef
    install -m 700 "$tmp/cloudflared" "$dir/cloudflared"
fi
if [[ ! -x $dir/caddy ]]; then
    download https://github.com/caddyserver/caddy/releases/download/v2.11.9/caddy_2.11.9_linux_amd64.tar.gz \
        caddy.tar.gz \
        5b8cb7faf8726a2028ad96a66e54e6e81e8f361bc6175e5d22bbd997cc5177fb
    tar -xzf "$tmp/caddy.tar.gz" -C "$tmp" caddy
    install -m 700 "$tmp/caddy" "$dir/caddy"
fi

# Validate before detaching so configuration errors reach the terminal.
export PATH="$dir:$PATH"
caddy validate --config ./Caddyfile
nohup setsid ./scripts/tunnel.sh >"$dir/tunnel.log" 2>&1 </dev/null &
pid=$!
echo "$pid" > "$dir/pid"

# Wait for the requested services, stopping early if the launcher exits.
for attempt in {1..30}; do
    if ! kill -0 "$pid" 2>/dev/null; then break; fi
    if ready; then
        echo "Gateway ready. Cloudflare Tunnel enabled=$tunnel"
        exit 0
    fi
    sleep 1
done
echo "Not ready. Check $dir/tunnel.log" >&2
exit 1

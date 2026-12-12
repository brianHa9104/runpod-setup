#!/usr/bin/env bash
set -euo pipefail
: "${VLLM_API_KEY:?Missing VLLM_API_KEY}"

cd "$(dirname "$0")/.."
umask 077

# Without a tunnel token, Caddy alone owns the gateway process.
if [[ -z ${CLOUDFLARE_TUNNEL_TOKEN:-} ]]; then
    exec caddy run --config ./Caddyfile --adapter caddyfile
fi

# Route all tunnel traffic to Caddy. The Caddyfile selects the destination.
config=$(mktemp)
trap 'rm -f "$config"' EXIT
printf 'ingress:\n  - service: http://127.0.0.1:18000\n' >"$config"

# Give Caddy the API key and cloudflared the connector token.
env -u CLOUDFLARE_TUNNEL_TOKEN caddy run --config ./Caddyfile --adapter caddyfile &
gateway=$!
export TUNNEL_TOKEN="$CLOUDFLARE_TUNNEL_TOKEN"
unset CLOUDFLARE_TUNNEL_TOKEN VLLM_API_KEY
cloudflared tunnel --config "$config" --no-autoupdate --metrics 127.0.0.1:20241 run &
connector=$!

# If either child exits, stop its peer so the supervisor can restart the pair.
trap 'kill "$gateway" "$connector" 2>/dev/null || true; wait || true; rm -f "$config"' EXIT
trap 'exit 0' INT TERM
wait -n || exit $?
exit 1

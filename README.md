# SSH for RunPod

Expose TCP port 22. Run the script as root in the Pod's Web Terminal. On a fresh Pod, supply a single trusted OpenSSH public key. Keep the private key on your computer.

```bash
cd /workspace/runpod-setup
read -r -p 'Paste your public key: ' pub
printf '%s\n' "$pub" > runpod.pub
./setup-ssh.sh runpod.pub
```

After a container reset, verify the saved public key and run `./setup-ssh.sh runpod.pub` again. With an existing authorized key, `./setup-ssh.sh` also works. The script preserves other keys and disables password authentication.

Check the current external TCP port in RunPod Connect and compare the displayed host fingerprint before accepting a new host key.

## Caddy gateway and optional Cloudflare Tunnel

On Linux amd64 with Bash, curl, tar, sha256sum, flock and setsid, provide VLLM_API_KEY via RunPod Secrets. Run `./setup-cloudflared.sh` as root. Skip manual setup if the image already starts Caddy.

- **RunPod Proxy alone** exposes 18000/http. Leave CLOUDFLARE_TUNNEL_TOKEN unset. Only Caddy is installed and started. Call https://<pod-id>-18000.proxy.runpod.net with /v1/models, /v1/chat/completions, /embed, /api/v1/asr/transcribe or /api/v1/tts/synthesize.
- **Tunnel alone** requires CLOUDFLARE_TUNNEL_TOKEN and no exposed HTTP ports. Use an existing locally managed tunnel with proxied CNAMEs for the four runpod-* hosts in Caddyfile. The script starts cloudflared and forwards to Caddy at 127.0.0.1:18000. Check `curl -fsS http://127.0.0.1:20241/ready`.
- **Both** require the token and 18000/http. Clients choose the route.

Caddy listens on 0.0.0.0:18000 and requires the vLLM Bearer key. Keep backend ports private. Expect HTTP 401 from `curl -i http://127.0.0.1:18000/` without credentials. Inspect /run/omnicrafts-tunnel/tunnel.log on failure. Stop the verified process recorded in /run/omnicrafts-tunnel/pid before switching modes. Run setup again after a container reset.

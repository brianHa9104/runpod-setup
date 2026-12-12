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

## Cloudflare Tunnel for the RunPod AI stack

On Linux amd64 with Bash, curl, tar, flock and setsid, inject the existing `CLOUDFLARE_TUNNEL_TOKEN` and `VLLM_API_KEY` via RunPod Secrets. Run `./setup-cloudflared.sh` in the Pod. It verifies the downloads, starts Caddy on loopback and connects cloudflared. It does not create a tunnel or DNS records.

The supplied Caddyfile routes the four runpod-* hosts on omnicrafts.uk to ports 8000, 8081, 8082 and 8093. Clients must send the vLLM bearer key. Keep these ports private. Use a dedicated locally managed tunnel with proxied CNAMEs for the configured hosts. Adjust the Caddyfile before using another domain.

Check `curl -fsS http://127.0.0.1:20241/ready` and `/run/omnicrafts-tunnel/tunnel.log`. Run the script again after a container reset. Skip this step if the image already starts the tunnel.

#!/usr/bin/env bash
# Expose a local ERPNext (nginx on :80) through a Cloudflare Tunnel.
# Uses a *remotely-managed* tunnel: create it in the Cloudflare Zero Trust dashboard
# (Networks > Tunnels), copy the connector token, and pass it here.
#
# Usage:
#   cloudflared-setup.sh --site erp.example.com [--bench-dir ~/frappe-bench] [--token-file FILE]
# The token is read from --token-file, $CLOUDFLARE_TUNNEL_TOKEN, or prompted for (hidden).
set -euo pipefail
umask 022

SITE=""; BENCH_DIR="$HOME/frappe-bench"; TOKEN_FILE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --site) SITE="$2"; shift 2 ;;
    --bench-dir) BENCH_DIR="$2"; shift 2 ;;
    --token-file) TOKEN_FILE="$2"; shift 2 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done
[[ -n "$SITE" ]] || { echo "--site is required" >&2; exit 2; }
[[ -d "$BENCH_DIR/sites/$SITE" ]] || { echo "No site $SITE in $BENCH_DIR" >&2; exit 1; }

# 1. Token (never echoed, never placed on the command line of anything but cloudflared itself)
if [[ -n "$TOKEN_FILE" ]]; then TOKEN="$(head -n1 "$TOKEN_FILE")"
elif [[ -n "${CLOUDFLARE_TUNNEL_TOKEN:-}" ]]; then TOKEN="$CLOUDFLARE_TUNNEL_TOKEN"
elif [[ -t 0 ]]; then read -rsp "Cloudflare tunnel token: " TOKEN; echo
else echo "No tunnel token provided." >&2; exit 1; fi
[[ -n "$TOKEN" ]] || { echo "Empty token." >&2; exit 1; }

# 2. Install cloudflared from Cloudflare's apt repo
if ! command -v cloudflared >/dev/null; then
  sudo mkdir -p --mode=0755 /usr/share/keyrings
  curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg | sudo tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null
  echo 'deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main' \
    | sudo tee /etc/apt/sources.list.d/cloudflared.list >/dev/null
  sudo apt-get update -y && sudo apt-get install -y cloudflared
fi

# 3. Tell Frappe its public URL (correct links in emails/redirects) and trust the proxy
( cd "$BENCH_DIR" && bench --site "$SITE" set-config host_name "https://$SITE" )

# 4. Install/refresh the tunnel as a systemd service
sudo cloudflared service uninstall >/dev/null 2>&1 || true
sudo cloudflared service install "$TOKEN"
unset TOKEN

cat <<MSG

Cloudflared connector installed and running.
Final step (Cloudflare dashboard): Networks > Tunnels > <your tunnel> > Public Hostname
  Hostname : $SITE
  Service  : HTTP  ->  localhost:80
Then browse to https://$SITE
Status    : systemctl status cloudflared
MSG

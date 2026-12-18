# Serving ERPNext through a Cloudflare Tunnel

A Cloudflare Tunnel makes the server dial *out* to Cloudflare, so you can serve ERPNext publicly with **no inbound ports open**, **no public IP / port-forwarding**, and **TLS handled by Cloudflare** (no certbot). It works behind NAT and home/office networks.

```
Browser --HTTPS--> Cloudflare edge <==tunnel==  cloudflared (on your server) --HTTP--> nginx :80 --> gunicorn / socketio
```

## Prerequisites

* ERPNext installed in **production** mode (nginx + supervisor listening on `:80`).
* A domain on Cloudflare (DNS managed by Cloudflare).
* A Cloudflare account with Zero Trust enabled (the free plan is enough).
* The ERPNext **site name must equal the public hostname**, e.g. site `erp.example.com` served at `https://erp.example.com`. (Frappe picks the site from the `Host` header.)

## 1. Create the tunnel

1. Cloudflare dashboard -> **Zero Trust -> Networks -> Tunnels -> Create a tunnel**.
2. Choose **Cloudflared**, name it (e.g. `erpnext`).
3. On the "Install connector" step, copy the **token** from the shown command (the long string after `--token` / `service install`). Save it to a file only you can read:
   ```bash
   umask 077; read -rsp "Token: " T; printf '%s\n' "$T" > ~/.cf-tunnel.token; unset T
   ```
   Treat it like a password: anyone with it can run your tunnel.

## 2. Install the connector on the server

```bash
bash scripts/cloudflared-setup.sh --site erp.example.com --token-file ~/.cf-tunnel.token
```

The script: adds Cloudflare's apt repo, installs `cloudflared`, runs `bench --site erp.example.com set-config host_name https://erp.example.com`, and installs the connector as a systemd service. Verify:

```bash
systemctl status cloudflared      # active (running)
```
In the dashboard the tunnel should show **HEALTHY**.

## 3. Add the public hostname

Tunnel -> **Public Hostname -> Add**:

| Field | Value |
|---|---|
| Subdomain / Domain | `erp` / `example.com` |
| Service type | `HTTP` |
| URL | `localhost:80` |

Cloudflare creates the proxied CNAME for you. Open `https://erp.example.com` and log in as `Administrator`.

## Notes and gotchas

* **Multiple sites / wrong site served**: nginx routes by `Host`. Keep one public hostname per site, matching the site name. For an alias, add it with `bench setup add-domain alias.example.com --site erp.example.com` and then `bench setup nginx && sudo systemctl reload nginx`.
* **Real-time (socket.io) updates** work through the tunnel (WebSockets are supported). If notifications don't refresh, check `sudo supervisorctl status` for `node-socketio`.
* **Upload size**: Cloudflare's free plan caps request bodies at 100 MB. Larger attachments must be uploaded another way.
* **SSL**: do *not* run certbot / `ERPNEXT_SSL=yes` in tunnel mode; Cloudflare terminates TLS. Set the zone's SSL mode to *Full* if you later add a local certificate.
* **Lock it down**: with a tunnel you can close ports 80/443 entirely (`sudo ufw default deny incoming; sudo ufw allow 22/tcp; sudo ufw enable`). Consider a Cloudflare Access policy in front of `/app` for admin-only deployments.
* **Rotate the token**: tunnel -> *Refresh token*, then re-run the setup script with the new token.
* **Remove**: `sudo cloudflared service uninstall`, then delete the tunnel and DNS record in the dashboard.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Error 1033 / tunnel DOWN | `journalctl -u cloudflared -n 50`; check outbound access to Cloudflare on 7844 (QUIC/TCP). |
| 502 Bad Gateway | nginx/gunicorn down: `sudo supervisorctl status`, `sudo systemctl status nginx`. |
| `404 ... does not exist` on the page | Site name != hostname. Rename the site or add the domain as above. |
| Links/emails use `http://` | `bench --site erp.example.com set-config host_name https://erp.example.com`. |

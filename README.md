# ERPNext Quick Install

Unattended installer for **ERPNext / Frappe v15, v16 and develop** on **Ubuntu 26.04 (latest)**, with **Ubuntu 24.04 as the fallback**, plus optional **Cloudflare Tunnel** exposure (no open ports, no Let's Encrypt).

This is a maintained fork of [flexcomng/erpnext_quick_install](https://github.com/flexcomng/erpnext_quick_install) (MIT). All credit for the original installer goes to its authors.

## What's different from upstream

| Area | Change |
|---|---|
| Ubuntu 26.04 | Accepted and handled like 24.04 (PEP 668 / system Python 3.14, nvm Node 24 for v16). |
| pip `click` conflict | `pip install frappe-bench` no longer dies on Debian's RECORD-less `click` package (`--ignore-installed click`). |
| umask | Forced to `022`; a restrictive umask (e.g. `077` used to create password files) previously made pip create root-only files under `/usr/local`. |
| Redis / supervisor | The hand-started Redis daemons (ports 11000-13000) are shut down before supervisor starts its own, so `redis-cache` / `redis-queue` no longer end up `FATAL`. |
| nginx vhost patch | Path is discovered, not hard-coded to `python3.12`. |
| Cloudflare Tunnel | New `ERPNEXT_CLOUDFLARED=yes` mode and `scripts/cloudflared-setup.sh`. |

| OS | Status |
|---|---|
| Ubuntu 26.04 | Tested end-to-end (v16, production). |
| Ubuntu 24.04 | Supported by upstream; code path shared with 26.04. Re-test on your machine before relying on it. |
| Debian 11/12, Ubuntu 22.04 and older | Inherited from upstream, not re-tested here. v13/v14 only on Ubuntu <= 22.04. |

## Quick start

Run as a **non-root user with sudo**. Never run it as root.

```bash
sudo apt update && sudo apt -y upgrade && sudo reboot   # fresh machines
git clone https://github.com/autyfy/erpnext-quick-install.git
cd erpnext-quick-install
bash erpnext_install.sh          # interactive
```

### Unattended

```bash
umask 077
openssl rand -base64 18 | tr -d '/+=' > ~/.db-root.pw
openssl rand -base64 18 | tr -d '/+=' > ~/.admin.pw
umask 022

ERPNEXT_UNATTENDED=1 ERPNEXT_VERSION=16 ERPNEXT_SITE_NAME=erp.example.com \
ERPNEXT_DB_ROOT_PASSWORD_FILE=~/.db-root.pw ERPNEXT_ADMIN_PASSWORD_FILE=~/.admin.pw \
bash erpnext_install.sh
```

All variables are the same as upstream (`ERPNEXT_VERSION`, `ERPNEXT_SITE_NAME`, `ERPNEXT_PRODUCTION`, `ERPNEXT_SSL`, `ERPNEXT_SSL_EMAIL`, `ERPNEXT_UFW`, ...), plus:

| Variable | Default | Meaning |
|---|---|---|
| `ERPNEXT_CLOUDFLARED` | `no` | `yes` installs `cloudflared`, sets `host_name`, skips Let's Encrypt. |
| `ERPNEXT_CLOUDFLARE_TUNNEL_TOKEN_FILE` | - | File whose first line is the tunnel token (otherwise prompted, hidden). |

## Cloudflare Tunnel

Serve ERPNext on `https://erp.example.com` without opening ports 80/443 and without managing certificates. See the full walkthrough: **[docs/cloudflare-tunnel.md](docs/cloudflare-tunnel.md)**.

```bash
# after creating a tunnel in the Cloudflare Zero Trust dashboard and saving its token:
ERPNEXT_CLOUDFLARED=yes ERPNEXT_CLOUDFLARE_TUNNEL_TOKEN_FILE=~/.cf-tunnel.token bash erpnext_install.sh
# or on an existing install:
bash scripts/cloudflared-setup.sh --site erp.example.com --token-file ~/.cf-tunnel.token
```

## After install

```bash
sudo supervisorctl status          # all programs RUNNING
curl -s -H "Host: erp.example.com" http://127.0.0.1/api/method/ping   # {"message":"pong"}
```

Logs: `~/frappe-bench/logs/`. Credentials: the password files you supplied; site configs are `chmod 600`.

## Troubleshooting

* `redis-cache`/`redis-queue` FATAL "Address already in use": a stray `redis-server` holds 11000-13000. `redis-cli -p 13000 shutdown nosave` (and 11000, 12000), then `sudo supervisorctl restart all`.
* `Cannot uninstall click ... no RECORD file`: use this fork, or `sudo pip3 install --ignore-installed click frappe-bench`.
* `Permission denied` inside `/usr/local/lib/python3.*/dist-packages`: `sudo chmod -R go+rX` that directory.
* Site works by IP but not by name: the `Host` header must match the site name (see the tunnel guide).

## License

MIT, same as upstream. See [LICENSE](LICENSE).

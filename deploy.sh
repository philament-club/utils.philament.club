#!/usr/bin/env bash
# utils.philament.club on cmos: nginx + fcgiwrap in a container, behind the shared kamal-proxy
# (see janroudaut/hetzner-server, docs/http-tls.md).
#   ./deploy.sh          → HTTP-only route (before the DNS switch)
#   TLS=1 ./deploy.sh    → + Let's Encrypt (DNS must ALREADY point at the server,
#                          ACME runs over HTTP-01 and fails otherwise)
set -euo pipefail

SERVER="${SERVER:-root@philament.club}"
REMOTE=/opt/utils-web
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/"

ssh "$SERVER" "mkdir -p $REMOTE"
rsync -az --delete --exclude '.git' "$SRC" "$SERVER:$REMOTE/"

tls_flag=""
[[ "${TLS:-0}" == 1 ]] && tls_flag="--tls"

ssh "$SERVER" bash -s <<EOF
set -euo pipefail
docker build -q -t utils-web:latest -f $REMOTE/deploy/Dockerfile $REMOTE

# Separate --internal network: from the "kamal" bridge, a shell obtained here would see
# alta-db, the prod app, the host's SSH and a Postfix that relays to the whole world
# (mynetworks covers 172.18.0.0/16). Here it sees nothing, not even the outgoing internet.
# ⚠️ kamal-proxy is attached by hand: a Kamal deployment that recreates it loses the
# attachment and utils falls to 502 — rerun this script. Same trap as the "philament"
# route (hetzner-server, docs/http-tls.md).
docker network inspect utils >/dev/null 2>&1 || docker network create --internal utils
docker network connect utils kamal-proxy 2>/dev/null || true

docker rm -f utils-web >/dev/null 2>&1 || true
# CGI shell open to the world: no privileges or capabilities, read-only rootfs, /tmp as a
# non-executable tmpfs, the only writable space. The limits cap what a distributed burst
# — which the per-IP limit_req cannot see — could steal from prod.
docker run -d --name utils-web --restart unless-stopped --network utils \\
  --read-only --tmpfs /tmp:rw,nosuid,nodev,noexec,size=16m \\
  --cap-drop ALL --security-opt no-new-privileges \\
  --pids-limit 128 --memory 256m --memory-swap 256m --cpus 0.5 \\
  --log-driver journald --log-opt tag=utils \\
  utils-web:latest

# --health-check-path / : kamal-proxy's default is /up, which nginx answers with a 404,
# which would make the deployment fail.
docker exec kamal-proxy kamal-proxy deploy utils \\
  --target utils-web:8080 \\
  --host utils.philament.club \\
  --health-check-path / $tls_flag

docker exec kamal-proxy kamal-proxy list
EOF

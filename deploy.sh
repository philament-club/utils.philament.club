#!/usr/bin/env bash
# utils.philament.club on cmos: nginx + fcgiwrap container behind the shared kamal-proxy (hetzner-server, docs/http-tls.md).
#   ./deploy.sh          HTTP-only route (before the DNS switch)
#   TLS=1 ./deploy.sh    + Let's Encrypt (the DNS must already point here: ACME runs over HTTP-01)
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

# --internal network: a shell obtained here must not reach alta-db, the host SSH or Postfix (mynetworks covers 172.18.0.0/16).
# kamal-proxy is attached by hand: a Kamal deploy that recreates it drops utils to 502, rerun this script.
docker network inspect utils >/dev/null 2>&1 || docker network create --internal utils
docker network connect utils kamal-proxy 2>/dev/null || true

docker rm -f utils-web >/dev/null 2>&1 || true
# Open CGI shell: no privileges, read-only rootfs, /tmp as the only writable (noexec) tmpfs; the limits cap what a distributed burst can take from prod.
docker run -d --name utils-web --restart unless-stopped --network utils \\
  --read-only --tmpfs /tmp:rw,nosuid,nodev,noexec,size=16m \\
  --cap-drop ALL --security-opt no-new-privileges \\
  --pids-limit 128 --memory 256m --memory-swap 256m --cpus 0.5 \\
  --log-driver journald --log-opt tag=utils \\
  utils-web:latest

# kamal-proxy's default health path /up is a 404 here.
docker exec kamal-proxy kamal-proxy deploy utils \\
  --target utils-web:8080 \\
  --host utils.philament.club \\
  --health-check-path / $tls_flag --log-request-header Referer

docker exec kamal-proxy kamal-proxy list
EOF

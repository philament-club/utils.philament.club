#!/bin/sh
set -eu

# -p wants an exact path: the allowlist is built per script and neutralises a forged SCRIPT_FILENAME; _*.sh are includes, never entry points.
set --
for w in /var/www/utils/wrappers/*; do
    case "${w##*/}" in _*) continue ;; esac
    [ -x "$w" ] && set -- "$@" -p "$w"
done

# fcgiwrap has no supervisor: it opens its own socket and dies with the container.
fcgiwrap -f -c 4 "$@" -s unix:/tmp/fcgiwrap.sock &

# Wait for the socket: a client arriving in the first millisecond would get a 502.
i=0
while [ ! -S /tmp/fcgiwrap.sock ] && [ $i -lt 50 ]; do i=$((i + 1)); sleep 0.1; done

exec nginx -g 'daemon off;'

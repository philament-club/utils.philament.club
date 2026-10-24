#!/bin/sh
set -eu

# -p expects an exact path, not a directory prefix: the allowlist is built script by
# script. It neutralises a forged SCRIPT_FILENAME should the nginx conf ever loosen up.
# The _*.sh files are sourced includes, never entry points.
set --
for w in /var/www/utils/wrappers/*; do
    case "${w##*/}" in _*) continue ;; esac
    [ -x "$w" ] && set -- "$@" -p "$w"
done

# fcgiwrap has no process manager: it opens its own socket and dies with the container.
fcgiwrap -f -c 4 "$@" -s unix:/tmp/fcgiwrap.sock &

# nginx connects to the socket on the first request: without this wait, a client arriving
# within the first millisecond of startup would get a 502.
i=0
while [ ! -S /tmp/fcgiwrap.sock ] && [ $i -lt 50 ]; do i=$((i + 1)); sleep 0.1; done

exec nginx -g 'daemon off;'

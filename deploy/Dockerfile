FROM debian:trixie-slim

# nginx-light is only a meta-package: since bookworm all of Debian ships the same binary,
# realip and limit_req included. fortunes-off and fortunes-spam left main, so they are dropped.
RUN apt-get update && apt-get install -y --no-install-recommends \
      nginx fcgiwrap fortune-mod fortunes fortune-anarchism pwgen rig \
 && rm -rf /var/lib/apt/lists/*

COPY index.html /var/www/utils/
COPY wrappers/ /var/www/utils/wrappers/
COPY deploy/nginx.conf /etc/nginx/nginx.conf
COPY deploy/entrypoint.sh /usr/local/bin/entrypoint

RUN chmod 0755 /usr/local/bin/entrypoint /var/www/utils/wrappers/*

USER www-data
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/entrypoint"]

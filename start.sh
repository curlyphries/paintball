#!/bin/sh
# The first program of the all-in-one image (Dockerfile): starts the relay, then nginx.
# nginx.conf passes /ws on to "relay", which is the relay's name in docker-compose.yml. In
# here the relay is on this same machine, so the name is made to lead there.
grep -q " relay$" /etc/hosts || echo "127.0.0.1 relay" >> /etc/hosts
# If the relay ever stops, nginx is stopped too, so the whole container ends and Docker
# starts it again (--restart unless-stopped). Otherwise the page would open and nobody could play.
(cd /opt/relay && node index.js; kill 1) &
exec nginx -g 'daemon off;'

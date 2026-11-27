#!/bin/bash
# Situación actual: el 80 y el 443 los usa Nginx Proxy Manager (Docker), así que nginx nativo queda parado
# y Apache se publica a través de NPM. Ejecutar como root en el VPS.
set -e
# IP de la puerta de enlace y subred de la red de Docker "proxy" (es la IP del VPS vista desde los contenedores)
GW=$(docker network inspect proxy -f '{{range .IPAM.Config}}{{.Gateway}}{{end}}')
NET=$(docker network inspect proxy -f '{{range .IPAM.Config}}{{.Subnet}}{{end}}')
echo "IP para el Forward Hostname de NPM: $GW"

# 1. Apache escucha también en esa IP (además de 127.0.0.1)
grep -q "$GW:8888" /etc/apache2/ports.conf || printf "Listen $GW:8888\nListen $GW:8889\n" >> /etc/apache2/ports.conf
sed -i "s/<VirtualHost 127.0.0.1:8889>/<VirtualHost 127.0.0.1:8889 $GW:8889>/" /etc/apache2/sites-available/webdav-redes8asir.es.conf

# 2. Apache arranca después de Docker (la IP de la red proxy solo existe cuando Docker está en marcha)
mkdir -p /etc/systemd/system/apache2.service.d
printf '[Unit]\nAfter=docker.service\nWants=docker.service\n' > /etc/systemd/system/apache2.service.d/docker.conf
systemctl daemon-reload
apache2ctl configtest && systemctl enable --now apache2

# 3. Firewall: el 8888 y el 8889 solo para los contenedores de la red proxy
iptables -C INPUT -s $NET -p tcp -m multiport --dports 8888,8889 -j ACCEPT 2>/dev/null || \
  iptables -I INPUT -s $NET -p tcp -m multiport --dports 8888,8889 -j ACCEPT
netfilter-persistent save

# 4. Comprobación desde un contenedor de la red proxy
ss -tulpn | grep -E ':888[89]'
docker run --rm --network proxy curlimages/curl -sI http://$GW:8888 | head -2
# NPM: proxy host redes8asir.es -> http://$GW:8888 ; custom location /crypta -> http://$GW:8889
#      (engranaje: client_max_body_size 100M;) ; SSL Let's Encrypt, Force SSL, HTTP/2

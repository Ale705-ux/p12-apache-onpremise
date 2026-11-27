#!/bin/bash
# Ejercicio 4 - WebDAV de Apache publicado en https://redes8asir.es/crypta (usuario Frodo)
# Uso (root, desde la raíz del repositorio): bash scripts/02-webdav-crypta.sh
set -e
a2enmod dav dav_fs headers
mkdir -p /var/www/webdav
install -m 644 webdav/leeme.txt /var/www/webdav/leeme.txt
chown -R www-data:www-data /var/www/webdav
htpasswd -c /etc/apache2/webdav.passwd Frodo          # pide la contraseña
grep -q 'Listen 127.0.0.1:8889' /etc/apache2/ports.conf || echo 'Listen 127.0.0.1:8889' >> /etc/apache2/ports.conf
install -m 644 apache/webdav-redes8asir.es.conf /etc/apache2/sites-available/
a2ensite webdav-redes8asir.es && apache2ctl configtest && systemctl restart apache2
install -m 644 nginx/crypta.conf /etc/nginx/snippets/crypta.conf
grep -q 'snippets/crypta.conf' /etc/nginx/sites-available/redes8asir.es || \
  sed -i '0,/server_name redes8asir.es;/s//server_name redes8asir.es;\n    include snippets\/crypta.conf;/' /etc/nginx/sites-available/redes8asir.es
nginx -t && systemctl reload nginx

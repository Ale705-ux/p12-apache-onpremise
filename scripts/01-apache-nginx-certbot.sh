#!/bin/bash
# Ejercicio 3 - Apache on-premise (8888) detrás de nginx con Let's Encrypt en redes8asir.es
# Uso (root, en un Debian 13 con el registro A ya apuntando al servidor):
#   bash scripts/01-apache-nginx-certbot.sh correo@dominio   (desde la raíz del repositorio)
set -e
DOM=redes8asir.es
MAIL=${1:?Indica un correo para Let's Encrypt}
apt update && apt install -y apache2 nginx certbot python3-certbot-nginx netfilter-persistent iptables-persistent

# Apache solo en local, puerto 8888
sed -i 's/^Listen .*/Listen 127.0.0.1:8888/' /etc/apache2/ports.conf
sed -i '/^Listen 443/d' /etc/apache2/ports.conf
install -m 644 apache/redes8asir.es.conf /etc/apache2/sites-available/$DOM.conf
install -m 644 apache/servername.conf   /etc/apache2/conf-available/servername.conf
install -m 644 web/index.html        /var/www/html/index.html
a2dissite 000-default || true
a2ensite $DOM && a2enconf servername
apache2ctl configtest && systemctl restart apache2

# nginx como proxy inverso (versión inicial en el puerto 80)
cat > /etc/nginx/sites-available/$DOM <<NGX
server {
    listen 80;
    server_name $DOM;
    location / {
        proxy_pass http://127.0.0.1:8888;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
NGX
ln -sf /etc/nginx/sites-available/$DOM /etc/nginx/sites-enabled/$DOM
nginx -t && systemctl enable --now nginx && systemctl reload nginx

# Firewall: solo 22, 80 y 443 desde fuera (8888 cerrado)
iptables -C INPUT -p tcp --dport 80  -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 80  -j ACCEPT
iptables -C INPUT -p tcp --dport 443 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 443 -j ACCEPT
iptables -D INPUT -p tcp --dport 8888 -j ACCEPT 2>/dev/null || true
netfilter-persistent save

# Certificado y redirección a HTTPS
certbot --nginx -d $DOM --redirect -m "$MAIL" --agree-tos -n
certbot renew --dry-run

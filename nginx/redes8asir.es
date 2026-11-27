# /etc/nginx/sites-available/redes8asir.es  (enlace en sites-enabled)
# Estado final: Certbot añadió el bloque 443 y la redirección 301 de HTTP a HTTPS.
# El include del ejercicio 4 publica el WebDAV en /crypta.
server {
    server_name redes8asir.es;
    include snippets/crypta.conf;

    location / {
        proxy_pass http://127.0.0.1:8888;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    listen 443 ssl; # managed by Certbot
    ssl_certificate /etc/letsencrypt/live/redes8asir.es/fullchain.pem; # managed by Certbot
    ssl_certificate_key /etc/letsencrypt/live/redes8asir.es/privkey.pem; # managed by Certbot
    include /etc/letsencrypt/options-ssl-nginx.conf; # managed by Certbot
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem; # managed by Certbot
}

server {
    if ($host = redes8asir.es) {
        return 301 https://$host$request_uri;
    } # managed by Certbot

    listen 80;
    server_name redes8asir.es;
    return 404; # managed by Certbot
}

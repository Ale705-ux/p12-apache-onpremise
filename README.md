# p12-apache-onpremise · Apache tradicional con HTTPS y WebDAV

> **Dominios actualizados (noviembre de 2026).** Este despliegue se hizo con los dominios de la práctica, que son los que aparecen en los ficheros y en el manual. Ahora está publicado en el dominio de mi empresa, **ereborsystems.com** (Erebor Systems):
>
> - `redes8asir.es` (web) → https://apache.ereborsystems.com
> - `redes8asir.es/crypta` (WebDAV) → https://crypta.apache.ereborsystems.com


Despliegue **on-premise** (instalado directamente en el sistema, sin contenedores) de un servidor web **Apache** en un VPS Debian 13. Es la primera parte de la Práctica 12 de 2º ASIR (*SRI & SAD, qué bonita unión*), ejercicios 3, 4 y 5:

- **Ejercicio 3:** Apache sirve la web solo en local (`127.0.0.1:8888`), y **nginx** la publica hacia fuera como proxy inverso, con certificado de **Let's Encrypt** obtenido con **Certbot**.
- **Ejercicio 4:** una "cripta" **WebDAV** con usuario y contraseña (en la práctica, `https://redes8asir.es/crypta`; ahora, `https://crypta.apache.ereborsystems.com`).
- **Ejercicio 5:** comprobación de puertos y apagado ordenado de la parte on-premise para dejar sitio a Docker.

**Web:** https://apache.ereborsystems.com · **Cripta:** https://crypta.apache.ereborsystems.com · **Manual paso a paso:** [MANUAL.md](MANUAL.md)

## Estructura

```
p12-apache-onpremise/
├── apache/
│   ├── redes8asir.es.conf          VirtualHost de la web (127.0.0.1:8888)
│   ├── servername.conf             ServerName global de Apache
│   └── webdav-redes8asir.es.conf   VirtualHost del WebDAV (127.0.0.1:8889)
├── nginx/
│   ├── redes8asir.es               Sitio de nginx: proxy inverso + HTTPS de Certbot
│   └── crypta.conf                 Snippet que publica el WebDAV en /crypta
├── web/index.html                  Página de la web
├── webdav/leeme.txt                Fichero de ejemplo de la cripta
└── scripts/
    ├── 01-apache-nginx-certbot.sh  Ejercicio 3 completo
    ├── 02-webdav-crypta.sh         Ejercicio 4 completo
    ├── 03-apagar-onpremise.sh      Ejercicio 5
    └── 04-publicar-con-npm.sh      Situación actual: Apache publicado por Nginx Proxy Manager
```

## Arquitectura

```
                 ┌─────────────── VPS Debian 13 ────────────────┐
Navegador ─443─> │ nginx (TLS, Let's Encrypt) ─> Apache 127.0.0.1:8888  (web)
                 │                    └─/crypta─> Apache 127.0.0.1:8889  (WebDAV)
                 └───────────────────────────────────────────────┘
Firewall: solo 22, 80 y 443 abiertos desde fuera. Apache nunca se expone directamente.
```

Autor: **Alejandro Padilla Acedo** · 2º ASIR · IES Politécnico Jesús Marín · 2026/2027

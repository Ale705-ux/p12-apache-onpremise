# Manual de despliegue · Apache on-premise con nginx, HTTPS y WebDAV

> **Dominios actualizados (noviembre de 2026).** Este despliegue se hizo con los dominios de la práctica, que son los que aparecen en los ficheros y en el manual. Ahora está publicado en el dominio de mi empresa, **ereborsystems.com** (Erebor Systems):
>
> - `redes8asir.es` (web) → https://apache.ereborsystems.com
> - `redes8asir.es/crypta` (WebDAV) → https://crypta.apache.ereborsystems.com


Este manual explica cómo se ha desplegado Apache "a la manera tradicional" en un VPS: instalado en el propio sistema, sin Docker. Cada paso dice **qué** se hace y **por qué**, y cada fichero del repositorio se explica línea a línea. Se puede seguir desde cero con un servidor Debian recién instalado.

**Índice**

1. [La idea: por qué Apache detrás de nginx](#1-la-idea-por-qué-apache-detrás-de-nginx)
2. [Requisitos](#2-requisitos)
3. [Paso 1: DNS](#3-paso-1-dns)
4. [Paso 2: Apache solo en local](#4-paso-2-apache-solo-en-local)
5. [Paso 3: nginx como proxy inverso](#5-paso-3-nginx-como-proxy-inverso)
6. [Paso 4: firewall](#6-paso-4-firewall)
7. [Paso 5: certificado HTTPS con Certbot](#7-paso-5-certificado-https-con-certbot)
8. [Paso 6: la cripta WebDAV (ejercicio 4)](#8-paso-6-la-cripta-webdav-ejercicio-4)
9. [Paso 7: apagar la parte on-premise (ejercicio 5)](#9-paso-7-apagar-la-parte-on-premise-ejercicio-5)
10. [Situación actual: Apache publicado por Nginx Proxy Manager](#10-situación-actual-apache-publicado-por-nginx-proxy-manager)
11. [Aplicar cambios sin reiniciar: reload y restart](#11-aplicar-cambios-sin-reiniciar-reload-y-restart)
12. [Comprobaciones](#12-comprobaciones)
13. [⚠️ Avisos: errores habituales](#13-️-avisos-errores-habituales)

---

## 1. La idea: por qué Apache detrás de nginx

En vez de abrir Apache directamente a Internet, Apache escucha **solo en local** y delante se pone **nginx** como **proxy inverso**:

- **nginx** es la única puerta de entrada (puertos 80 y 443). Recibe las visitas, se encarga del **HTTPS** y le pasa cada petición a Apache.
- **Apache** solo atiende peticiones que vienen del propio servidor (`127.0.0.1`). Desde Internet no se puede llegar a él.

Ventajas: el certificado se gestiona en un único sitio, Apache queda protegido, y se pueden publicar varios servicios detrás del mismo nginx (como la cripta del ejercicio 4).

## 2. Requisitos

- Un VPS con **Debian 13** y acceso como root.
- Un **dominio** (aquí `redes8asir.es`) en un proveedor donde se pueda editar la zona DNS.
- Un correo para Let's Encrypt.

## 3. Paso 1: DNS

En el panel del proveedor del dominio, en la zona DNS, se crea un registro **A** para la raíz del dominio (`@`) que apunte a la **IP pública del VPS**. Se comprueba desde cualquier equipo:

```bash
nslookup redes8asir.es 8.8.8.8
```

Tiene que devolver la IP del VPS. Sin esto, Certbot no podrá validar el dominio en el paso 5.

## 4. Paso 2: Apache solo en local

```bash
apt update && apt install -y apache2
```

### `/etc/apache2/ports.conf`: en qué dirección y puerto escucha

Por defecto Apache escucha en `*:80`, en todas las interfaces. Se cambia para que escuche solo en local y en el 8888, y se quita el 443, porque el HTTPS lo hará nginx:

```bash
sed -i 's/^Listen .*/Listen 127.0.0.1:8888/' /etc/apache2/ports.conf
sed -i '/^Listen 443/d' /etc/apache2/ports.conf
```

`127.0.0.1` es la dirección "de dentro" del propio servidor: lo que escucha ahí no es accesible desde la red.

### `apache/redes8asir.es.conf`: el VirtualHost

Un **VirtualHost** es la configuración de un sitio web. Se copia a `/etc/apache2/sites-available/redes8asir.es.conf`:

| Línea | Qué hace |
|---|---|
| `<VirtualHost *:8888>` | El sitio atiende en el puerto 8888 (en la IP en la que escuche Apache según `ports.conf`). |
| `ServerName redes8asir.es` | El nombre del sitio. |
| `DocumentRoot /var/www/html` | La carpeta con los ficheros de la web. |
| `ErrorLog` / `CustomLog` | Registros propios de este sitio, separados de los demás. |

### `apache/servername.conf`

Solo contiene `ServerName redes8asir.es`. Sin él, Apache avisa al arrancar de que no sabe su propio nombre (*Could not reliably determine the server's fully qualified domain name*). Se copia a `/etc/apache2/conf-available/`.

### Activar el sitio

```bash
install -m 644 apache/redes8asir.es.conf /etc/apache2/sites-available/redes8asir.es.conf
install -m 644 apache/servername.conf   /etc/apache2/conf-available/servername.conf
install -m 644 web/index.html           /var/www/html/index.html
a2dissite 000-default          # desactiva el sitio de ejemplo de Debian
a2ensite redes8asir.es         # activa el nuestro (crea el enlace en sites-enabled)
a2enconf servername            # activa el ServerName global
apache2ctl configtest          # revisa la sintaxis: tiene que decir "Syntax OK"
systemctl restart apache2      # restart porque ha cambiado el puerto de Listen
curl -sI http://127.0.0.1:8888 | head -1     # HTTP/1.1 200 OK
```

`sites-available` guarda **todos** los sitios; `sites-enabled` contiene **enlaces** solo a los que están activos. `a2ensite` y `a2dissite` crean y borran esos enlaces.

## 5. Paso 3: nginx como proxy inverso

```bash
apt install -y nginx
```

Primero se crea un sitio sencillo en el puerto 80 (luego Certbot lo amplía con el HTTPS). La parte importante es el bloque `location /`:

| Directiva | Qué hace |
|---|---|
| `server_name redes8asir.es;` | Este bloque atiende las peticiones a este dominio. |
| `proxy_pass http://127.0.0.1:8888;` | Reenvía la petición a Apache. |
| `proxy_set_header Host $host;` | Le pasa a Apache el nombre que pidió el navegador. |
| `proxy_set_header X-Real-IP $remote_addr;` | La IP real del visitante (si no, Apache vería siempre `127.0.0.1`). |
| `proxy_set_header X-Forwarded-For ...;` | La cadena de IP por las que ha pasado la petición. |
| `proxy_set_header X-Forwarded-Proto $scheme;` | Si el visitante entró por `http` o por `https`. |

```bash
ln -sf /etc/nginx/sites-available/redes8asir.es /etc/nginx/sites-enabled/redes8asir.es
nginx -t                      # revisa la sintaxis
systemctl enable --now nginx && systemctl reload nginx
```

El fichero `nginx/redes8asir.es` del repositorio es el **estado final**, después de Certbot y del ejercicio 4: tiene el bloque del 443 con los certificados, el bloque del 80 que redirige a HTTPS y el `include` de la cripta.

## 6. Paso 4: firewall

Desde fuera solo deben estar abiertos SSH (22), HTTP (80) y HTTPS (443). El 8888 no, porque Apache no debe verse desde Internet:

```bash
apt install -y netfilter-persistent iptables-persistent
iptables -I INPUT -p tcp --dport 80  -j ACCEPT
iptables -I INPUT -p tcp --dport 443 -j ACCEPT
iptables -D INPUT -p tcp --dport 8888 -j ACCEPT 2>/dev/null || true
netfilter-persistent save      # guarda las reglas para que sobrevivan a un reinicio
```

## 7. Paso 5: certificado HTTPS con Certbot

```bash
apt install -y certbot python3-certbot-nginx
certbot --nginx -d redes8asir.es --redirect -m correo@ejemplo.com --agree-tos -n
certbot renew --dry-run        # simula la renovación automática
```

Qué hace Certbot:

1. Pide el certificado a **Let's Encrypt**, que comprueba que el dominio apunta a este servidor (reto HTTP-01 por el puerto 80).
2. Modifica el sitio de nginx: añade `listen 443 ssl` con las rutas del certificado (las líneas marcadas `# managed by Certbot`).
3. Con `--redirect`, añade un bloque en el puerto 80 que devuelve un **301** hacia `https://`.
4. Deja programada la **renovación automática** (los certificados duran 90 días).

## 8. Paso 6: la cripta WebDAV (ejercicio 4)

**WebDAV** permite usar una carpeta del servidor como si fuera una unidad de red: subir, bajar y borrar ficheros desde el explorador de archivos o desde un cliente como WinSCP.

```bash
bash scripts/02-webdav-crypta.sh     # desde la raíz del repositorio
```

Qué hace el script, paso a paso:

| Paso | Explicación |
|---|---|
| `a2enmod dav dav_fs headers` | Activa los módulos de WebDAV y el de cabeceras. |
| `mkdir /var/www/webdav` + `leeme.txt` | La carpeta de la cripta, con un fichero de bienvenida. |
| `chown -R www-data:www-data` | Apache necesita poder escribir en ella. |
| `htpasswd -c /etc/apache2/webdav.passwd Frodo` | Crea el usuario `Frodo`. La contraseña se pide por teclado y se guarda cifrada. |
| `Listen 127.0.0.1:8889` | Un segundo puerto local, solo para el WebDAV. |
| `a2ensite webdav-redes8asir.es` | Activa su VirtualHost. |
| `snippets/crypta.conf` + `include` | Publica el WebDAV en nginx bajo `/crypta`. |

### `apache/webdav-redes8asir.es.conf`

| Línea | Qué hace |
|---|---|
| `<VirtualHost 127.0.0.1:8889>` | El sitio solo escucha en local, en el 8889. |
| `Alias /crypta /var/www/webdav` | La dirección `/crypta` muestra la carpeta de la cripta. |
| `DAV On` | Activa WebDAV en esa carpeta. |
| `AuthType Basic` + `AuthUserFile` + `Require valid-user` | Pide usuario y contraseña, que se comprueban contra `webdav.passwd`. |
| `RequestHeader edit Destination ^https: http: early` | Al mover o copiar ficheros, el cliente manda el destino con `https://`, pero a Apache le llega por `http://` (nginx quita el TLS). Sin esta línea, Apache rechaza la operación con un error 502 *Bad Gateway*. |

### `nginx/crypta.conf`

Un `location /crypta` que reenvía a `http://127.0.0.1:8889` con las mismas cabeceras que la web, y `client_max_body_size 100M`, para poder subir ficheros de hasta 100 MB (por defecto nginx solo deja 1 MB).

> **Variante con subdominio:** en vez de `/crypta` se puede usar `crypta.redes8asir.es`. Se haría con un registro DNS A `crypta`, un `server` nuevo en nginx que reenvíe la raíz al 8889 y su propio certificado de Certbot. Está explicado en un comentario al final de `webdav-redes8asir.es.conf`.

## 9. Paso 7: apagar la parte on-premise (ejercicio 5)

La segunda parte de la práctica usa Docker con **Nginx Proxy Manager**, que también necesita el 80 y el 443. Dos programas no pueden escuchar en el mismo puerto, así que se apaga la parte tradicional:

```bash
ss -tulpn | grep -E ':80|:443|:8888'        # quién escucha en cada puerto
systemctl stop nginx apache2 && systemctl disable nginx apache2
ss -tulpn | grep -E ':80|:443|:8888'        # ya no sale nada
```

`stop` los para ahora y `disable` evita que arranquen solos al reiniciar el servidor.

## 10. Situación actual: Apache publicado por Nginx Proxy Manager

Para que la web y la cripta se vuelvan a ver desde fuera sin quitarle el 80 y el 443 a Docker, Apache se vuelve a encender, pero ahora quien lo publica es **Nginx Proxy Manager** en lugar del nginx nativo. Lo hace el script `scripts/04-publicar-con-npm.sh`:

1. **Apache escucha también en la puerta de enlace de la red de Docker `proxy`.** NPM vive dentro de un contenedor y no ve el `127.0.0.1` del VPS. La puerta de enlace de su red (por ejemplo `172.19.0.1`) es la IP del VPS vista desde los contenedores.
2. **Apache arranca después de Docker.** Un *drop-in* de systemd (`After=docker.service`) evita que Apache falle al arrancar el servidor porque esa IP aún no existe.
3. **Firewall:** el 8888 y el 8889 se abren **solo** para la subred de la red `proxy`; desde Internet siguen cerrados.
4. **En NPM:** se crea un proxy host `redes8asir.es` hacia `http://<puerta de enlace>:8888`, con una *custom location* `/crypta` hacia el 8889 y certificado de Let's Encrypt.

El nginx nativo se queda parado. Lo único que cambia es **quién hace de puerta de entrada**: cada dominio sigue teniendo su propio proxy host y su certificado.

## 11. Aplicar cambios sin reiniciar: reload y restart

Apache no carga cada `.conf` por separado: lee toda su configuración al arrancar. Para aplicar el cambio de un solo sitio no hace falta reiniciar el servidor entero; basta con activar o desactivar ese fichero y recargar:

```bash
a2ensite redes8asir.es      # o a2dissite, para desactivarlo
apache2ctl configtest       # primero, comprobar que no hay errores
systemctl reload apache2    # aplicar sin cortar
apache2ctl -S               # ver qué sitios hay cargados
```

| | `systemctl reload apache2` | `systemctl restart apache2` |
|---|---|---|
| Qué hace | Vuelve a leer la configuración con Apache en marcha (*graceful*) | Para Apache y lo arranca de nuevo |
| Proceso principal | El mismo (mismo PID); solo cambian los hijos | Nuevo |
| Visitas en curso | Terminan con la configuración anterior | Se cortan |
| Si hay un error en la configuración | Sigue funcionando con la anterior | No arranca y la web se cae |
| Cuándo usarlo | Cambios en sitios, VirtualHosts, `.conf` | Cambios de módulos (`a2enmod`) o de puertos (`Listen`) |

## 12. Comprobaciones

| Comprobación | Comando |
|---|---|
| Sintaxis de Apache | `apache2ctl configtest` |
| Sintaxis de nginx | `nginx -t` |
| Puertos en uso | `ss -tulpn` |
| La web por dentro | `curl -sI http://127.0.0.1:8888` |
| La web por fuera | `curl -sI https://redes8asir.es` |
| Estado del certificado | `certbot certificates` |

## 13. ⚠️ Avisos: errores habituales

Esta sección reúne, aparte del manual, los errores más habituales de este despliegue. Cada aviso dice qué se ve, por qué pasa y cómo se soluciona, para reconocerlo rápido si vuelve a salir.

> [!WARNING]
> **`502 Bad Gateway` en la web**
>
> **Causa y solución:** Apache está parado o no escucha donde dice `proxy_pass`. Comprobar con `systemctl status apache2` y `ss -tulpn`.

> [!WARNING]
> **`502` al mover ficheros en el WebDAV**
>
> **Causa y solución:** Falta la línea `RequestHeader edit Destination` del VirtualHost.

> [!WARNING]
> **`413 Request Entity Too Large` al subir a la cripta**
>
> **Causa y solución:** Falta `client_max_body_size` en `crypta.conf`.

> [!WARNING]
> **Certbot falla al validar**
>
> **Causa y solución:** El registro DNS no apunta al VPS, o el 80 está cerrado en el firewall.

> [!WARNING]
> **nginx no arranca: `Address already in use`**
>
> **Causa y solución:** Otro programa (por ejemplo NPM en Docker) ya usa el 80 o el 443.

---

Autor: **Alejandro Padilla Acedo** · 2º ASIR · IES Politécnico Jesús Marín · 2026/2027

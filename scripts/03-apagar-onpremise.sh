#!/bin/bash
# Ejercicio 5 - Comprobar puertos y apagar la parte on-premise
ss -tulpn | grep -E ':80|:443|:8888'
systemctl stop nginx apache2 && systemctl disable nginx apache2
ss -tulpn | grep -E ':80|:443|:8888'
# Libres el 80 y el 443, se vuelve a arrancar el proxy dockerizado (ejercicio 12)
cd ~/stacks/proxy && docker compose start

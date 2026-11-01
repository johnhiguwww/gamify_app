#!/usr/bin/env bash
## parar.sh — desliga o Gamify (API, site e túnel) sem apagar nada do HD
## ## uso:  bash /media/mint/hd/gamify-server/parar.sh

#v pasta do kit no HD
K=/media/mint/hd/gamify-server
#v arquivo de conexão do Tailscale
SOCK=/tmp/gamify-tailscaled.sock

echo "== desligando o túnel público =="
## tira a publicação da porta 8081 (a URL volta a funcionar no próximo iniciar.sh)
"$K/tailscale/tailscale" --socket="$SOCK" funnel reset 2>/dev/null
pkill -f "tailscaled --tun=userspace-networking" && echo "  [OK] túnel desligado"

echo "== desligando o site (Caddy) =="
pkill -f "caddy run --config $K" && echo "  [OK] Caddy desligado"

echo "== desligando a API =="
pkill -f "gamify.jar" && echo "  [OK] API desligada"

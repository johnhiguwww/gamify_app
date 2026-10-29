#!/usr/bin/env bash
## parar.sh — desliga o Gamify (API, site e túnel) sem apagar nada do HD
## ## uso:  bash /media/mint/hd/gamify-server/parar.sh

#v pasta do kit no HD
K=/media/mint/hd/gamify-server
#v arquivo de conexão do Tailscale
SOCK=/tmp/gamify-tailscaled.sock

#f esperar_sair — espera um programa terminar de fechar (até 20 segundos)
#p $1: texto que identifica o programa (o mesmo usado no pkill)
esperar_sair() {
  #wh (for) confere a cada meio segundo se ainda está aberto
  for i in $(seq 1 40); do
    #if já fechou: pode seguir
    pgrep -f "$1" >/dev/null || return 0
    sleep 0.5
  done
  ## #! não fechou sozinho: força o fechamento
  pkill -9 -f "$1"
}

echo "== desligando o túnel público =="
## tira a publicação da porta 8081 (a URL volta a funcionar no próximo iniciar.sh)
"$K/tailscale/tailscale" --socket="$SOCK" funnel reset 2>/dev/null
pkill -f "tailscaled --tun=userspace-networking" && esperar_sair "tailscaled --tun=userspace-networking" && echo "  [OK] túnel desligado"

echo "== desligando o site (Caddy) =="
pkill -f "caddy run --config $K" && esperar_sair "caddy run --config $K" && echo "  [OK] Caddy desligado"

echo "== desligando a API =="
pkill -f "gamify.jar" && esperar_sair "gamify.jar" && echo "  [OK] API desligada"

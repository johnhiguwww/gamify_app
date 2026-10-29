#!/usr/bin/env bash
## iniciar.sh — sobe o Gamify inteiro a partir do HD: API, site e túnel público
## #!! rodar depois de cada reinício do PC:  bash /media/mint/hd/gamify-server/iniciar.sh

#v pasta do kit no HD
K=/media/mint/hd/gamify-server
#v arquivo de conexão do Tailscale (fica na RAM, em /tmp)
SOCK=/tmp/gamify-tailscaled.sock
#v comando do Tailscale já apontando para esse arquivo
TS="$K/tailscale/tailscale --socket=$SOCK"

#if o HD ainda não foi montado (logo após ligar o PC): monta
if [ ! -d "$K" ]; then udisksctl mount -b /dev/sda1 >/dev/null 2>&1; sleep 3; fi
#if mesmo assim não achou: para com erro
[ -d "$K" ] || { echo "[FALHA] HD não encontrado em $K"; exit 1; }
mkdir -p "$K/logs"

echo "== 1/3 API Java (porta 8080) =="
#if a API já está rodando: não sobe outra
if pgrep -f "gamify.jar" >/dev/null; then
  echo "  [OK] já estava rodando"
else
  ## entra na pasta da API (para ela achar o .env) e liga em segundo plano
  ( cd "$K/api" && nohup "$K/java/bin/java" -Xmx512m -jar gamify.jar > "$K/logs/api.log" 2>&1 & )
  echo -n "  aguardando a API subir"
  #v código HTTP da última tentativa (000 = sem resposta)
  c=000
  #wh (for) tenta por até 2 minutos (60 tentativas de 2 segundos)
  for i in $(seq 1 60); do
    c=$(curl -s -o /dev/null -m 3 -w "%{http_code}" http://127.0.0.1:8080/profiles/by-user-email/teste)
    #if respondeu qualquer código (até 404): a API está de pé
    [ "$c" != "000" ] && break
    echo -n "."; sleep 2
  done; echo
  #if não respondeu: mostra onde ver o erro
  if [ "$c" = "000" ]; then echo "  [FALHA] API não respondeu — veja $K/logs/api.log"; else echo "  [OK] API no ar"; fi
fi

echo "== 2/3 Site + /api (Caddy, porta 8081) =="
#if o Caddy já está rodando: não sobe outro
if pgrep -f "caddy run --config $K" >/dev/null; then
  echo "  [OK] já estava rodando"
else
  nohup "$K/caddy/caddy" run --config "$K/caddy/Caddyfile" --adapter caddyfile > "$K/logs/caddy.log" 2>&1 &
  sleep 2
  c=$(curl -s -o /dev/null -m 3 -w "%{http_code}" http://127.0.0.1:8081/)
  #if respondeu 200: site no ar
  if [ "$c" = "200" ]; then echo "  [OK] site no ar"; else echo "  [FALHA] Caddy respondeu $c — veja $K/logs/caddy.log"; fi
fi

echo "== 3/3 Túnel público (Tailscale Funnel) =="
#if o tailscaled ainda não está rodando: liga (modo que não precisa de root)
if ! pgrep -f "tailscaled --tun=userspace-networking" >/dev/null; then
  nohup "$K/tailscale/tailscaled" --tun=userspace-networking --statedir="$K/tailscale/state" --socket="$SOCK" > "$K/logs/tailscaled.log" 2>&1 &
  sleep 4
fi
## #! na PRIMEIRA vez aparece um link de login: abra no navegador e entre
$TS up --hostname=gamify
## publica a porta 8081 na internet com HTTPS (continua valendo em segundo plano)
## #! na primeira vez pode aparecer um link para ativar o Funnel na sua conta
$TS funnel --bg 8081
echo
echo "== ENDEREÇO PÚBLICO =="
$TS funnel status

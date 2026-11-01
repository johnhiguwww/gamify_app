#!/usr/bin/env bash
## iniciar.sh — sobe o Gamify inteiro a partir do HD: API, site/proxy e túnel público
## #!! rodar depois de cada reinício do PC:  bash /media/mint/hd/gamify-server/iniciar.sh
## ## túnel: Cloudflare "rápido" (grátis). O endereço MUDA a cada início, por isso
##    este script publica o endereço novo num Gist do GitHub, que o app lê ao abrir.

#v pasta do kit no HD
K=/media/mint/hd/gamify-server
#v programa do túnel da Cloudflare (guardado no HD)
CF="$K/cloudflared/cloudflared"
#v log do túnel (é dele que sai o endereço público)
CFLOG="$K/logs/cloudflared.log"

#if o HD ainda não foi montado (logo após ligar o PC): monta
if [ ! -d "$K" ]; then udisksctl mount -b /dev/sda1 >/dev/null 2>&1; sleep 3; fi
#if mesmo assim não achou: para com erro
[ -d "$K" ] || { echo "[FALHA] HD não encontrado em $K"; exit 1; }
mkdir -p "$K/logs"

echo "== 1/4 API Java (porta 8080) =="
#if a API já está rodando: não sobe outra
if pgrep -f "gamify.jar" >/dev/null; then
  echo "  [OK] já estava rodando"
else
  ## entra na pasta da API (para ela achar o .env) e liga em segundo plano
  ## ## -Dspring.jpa.show-sql=false: não escreve cada SQL no log (fica mais leve)
  ( cd "$K/api" && nohup "$K/java/bin/java" -Xmx512m -Dspring.jpa.show-sql=false -jar gamify.jar > "$K/logs/api.log" 2>&1 & )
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

echo "== 2/4 Site + /api + CORS (Caddy, porta 8081) =="
#if o Caddy já está rodando: não sobe outro
if pgrep -f "caddy run --config $K" >/dev/null; then
  echo "  [OK] já estava rodando"
else
  nohup "$K/caddy/caddy" run --config "$K/caddy/Caddyfile" --adapter caddyfile > "$K/logs/caddy.log" 2>&1 &
  sleep 2
  c=$(curl -s -o /dev/null -m 3 -w "%{http_code}" http://127.0.0.1:8081/)
  #if respondeu 200: no ar
  if [ "$c" = "200" ]; then echo "  [OK] Caddy no ar"; else echo "  [FALHA] Caddy respondeu $c — veja $K/logs/caddy.log"; fi
fi

echo "== 3/4 Túnel público (Cloudflare) =="
#if o túnel do kit já está rodando: reaproveita o endereço do log
if pgrep -f "$CF tunnel" >/dev/null; then
  echo "  [OK] já estava rodando"
else
  ## começa um log novo (o endereço antigo não vale mais)
  : > "$CFLOG"
  nohup "$CF" tunnel --no-autoupdate --url http://127.0.0.1:8081 > "$CFLOG" 2>&1 &
fi
#v endereço público do túnel (ex.: https://palavras-aleatorias.trycloudflare.com)
URL=""
#wh (for) espera o endereço aparecer no log (até 60 segundos)
for i in $(seq 1 30); do
  URL=$(grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' "$CFLOG" | head -1)
  [ -n "$URL" ] && break
  sleep 2
done
#if não apareceu: para com erro
if [ -z "$URL" ]; then echo "  [FALHA] o túnel não informou o endereço — veja $CFLOG"; exit 1; fi
echo "  endereço: $URL"
echo -n "  aguardando o endereço responder na internet"
#wh (for) o endereço novo leva alguns segundos para funcionar (até 60 segundos)
for i in $(seq 1 30); do
  c=$(curl -s -o /dev/null -m 5 -w "%{http_code}" "$URL/")
  [ "$c" = "200" ] && break
  echo -n "."; sleep 2
done; echo
#if respondeu 200: túnel pronto
if [ "$c" = "200" ]; then echo "  [OK] túnel no ar"; else echo "  [AVISO] ainda não respondeu ($c); pode levar mais um pouco"; fi

echo "== 4/4 Publicar o endereço no Gist (o app lê daqui) =="
#v token do GitHub (só com permissão de Gist) e id do Gist, guardados no HD
TOKEN=$(tr -d ' \r\n' < "$K/github/token.txt" 2>/dev/null)
GIST=$(tr -d ' \r\n' < "$K/github/gist_id.txt" 2>/dev/null)
#if faltou algum dos dois: avisa e para
if [ -z "$TOKEN" ] || [ -z "$GIST" ]; then
  echo "  [FALHA] faltam $K/github/token.txt e/ou $K/github/gist_id.txt"; exit 1
fi
#v corpo do pedido ao GitHub, montado pelo python (evita erro de aspas)
BODY=$(python3 -c 'import json,sys; print(json.dumps({"files":{"gamify-api.json":{"content":json.dumps({"apiBaseUrl":sys.argv[1]+"/api","atualizadoEm":sys.argv[2]})}}}))' "$URL" "$(date -Iseconds)")
#v resposta do GitHub (200 = Gist atualizado)
c=$(curl -s -o "$K/logs/gist.log" -w "%{http_code}" -X PATCH \
  -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" \
  "https://api.github.com/gists/$GIST" -d "$BODY")
#if atualizou: tudo pronto
if [ "$c" = "200" ]; then
  echo "  [OK] Gist atualizado"
else
  echo "  [FALHA] GitHub respondeu $c — veja $K/logs/gist.log (token vencido ou id errado?)"
fi

echo
echo "== PRONTO =="
echo "  API pública: $URL/api"
echo "  Site:        https://gamify-app-ce12f.web.app  (recarregue a página se já estava aberto)"

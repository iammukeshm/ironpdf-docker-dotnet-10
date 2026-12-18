#!/usr/bin/env bash
# Measures cold start, first render, warm renders and memory for each image.
# Usage: IRONPDF_LICENSE_KEY=... ./benchmarks/bench.sh [runs] [warm]
# Each run starts a fresh container. Results are appended to benchmarks/results.csv.
set -euo pipefail

RUNS=${1:-5}
WARM=${2:-10}
KEY=${IRONPDF_LICENSE_KEY:?Set IRONPDF_LICENSE_KEY}
ENGINE_IMAGE=ironsoftwareofficial/ironpdfengine:2026.12.1
OUT=$(dirname "$0")/results.csv
PORT=18090
URL=http://localhost:$PORT

[ -f "$OUT" ] || echo "variant,run,startup_ms,first_pdf_total_ms,first_render_ms,warm_render_median_ms,warm_request_median_ms,mem_api_mib,mem_engine_mib,pdf_bytes" > "$OUT"

now_ms() { date +%s%3N; }
median() { sort -n | awk '{a[NR]=$1} END {print (NR%2 ? a[(NR+1)/2] : int((a[NR/2]+a[NR/2+1])/2))}'; }
mem_mib() { docker stats --no-stream --format '{{.MemUsage}}' "$1" | awk '{v=$1; if (v ~ /GiB/) {sub(/GiB/,"",v); v=v*1024} else {sub(/MiB/,"",v)}; printf "%.0f", v}'; }

cleanup() { docker rm -f bench-api bench-engine >/dev/null 2>&1 || true; }

run_one() {
  local variant=$1 image=$2 run=$3 remote=$4
  cleanup
  local t0; t0=$(now_ms)
  if [ "$remote" = "yes" ]; then
    docker network create bench-net >/dev/null 2>&1 || true
    docker run -d --name bench-engine --network bench-net -e IRONPDF_ENGINE_LICENSE_KEY="$KEY" "$ENGINE_IMAGE" >/dev/null
    # The API connects to the engine at startup, so wait until the engine listens (same as the Compose healthcheck).
    until docker exec bench-engine bash -c 'echo > /dev/tcp/127.0.0.1/33350' 2>/dev/null; do sleep 0.1; done
    docker run -d --name bench-api --network bench-net -p $PORT:8080 -e IronPdf__LicenseKey="$KEY" -e IronPdf__EngineHost=bench-engine "$image" >/dev/null
  else
    docker run -d --name bench-api -p $PORT:8080 -e IronPdf__LicenseKey="$KEY" "$image" >/dev/null
  fi

  until curl -sf -o /dev/null "$URL/health"; do sleep 0.05; done
  local t_ready; t_ready=$(now_ms)

  local hdr; hdr=$(mktemp)
  curl -sf -o /tmp/bench.pdf -D "$hdr" "$URL/invoices/INV-2026-0841/pdf" --max-time 300
  local t_pdf; t_pdf=$(now_ms)
  local first_render; first_render=$(grep -i '^x-render-ms' "$hdr" | tr -dc '0-9')
  local bytes; bytes=$(wc -c < /tmp/bench.pdf)
  if [ "$bytes" -lt 1000 ] || [ "$(head -c 4 /tmp/bench.pdf)" != "%PDF" ]; then
    echo "$variant run $run: no valid PDF returned" >&2; exit 1
  fi
  cp /tmp/bench.pdf "$(dirname "$0")/$variant.pdf"

  local renders=() requests=()
  for _ in $(seq "$WARM"); do
    local r; r=$(curl -sf -o /dev/null -D "$hdr" -w '%{time_total}' "$URL/invoices/INV-2026-0841/pdf" --max-time 120)
    renders+=("$(grep -i '^x-render-ms' "$hdr" | tr -dc '0-9')")
    requests+=("$(awk -v t="$r" 'BEGIN {printf "%.0f", t*1000}')")
  done
  rm -f "$hdr"

  local mem_api mem_engine=""
  mem_api=$(mem_mib bench-api)
  [ "$remote" = "yes" ] && mem_engine=$(mem_mib bench-engine)

  local warm_render warm_request
  warm_render=$(printf '%s\n' "${renders[@]}" | median)
  warm_request=$(printf '%s\n' "${requests[@]}" | median)

  echo "$variant,$run,$((t_ready - t0)),$((t_pdf - t0)),$first_render,$warm_render,$warm_request,$mem_api,$mem_engine,$bytes" | tee -a "$OUT"
}

for run in $(seq "$RUNS"); do
  run_one noble        invoicepdf:noble                 "$run" no
  run_one azurelinux   invoicepdf:azurelinux            "$run" no
  run_one sdk-publish  invoicepdf:sdk-publish           "$run" no
  run_one engine       invoicepdf:remote-chiseled-extra "$run" yes
done
cleanup

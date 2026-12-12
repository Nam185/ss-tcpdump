#!/usr/bin/env bash
# Người 3: chạy zzuf (fuzzer "mù", chỉ lật bit ngẫu nhiên) trên bản cấy lỗi.
# zzuf sinh file đột biến từ từng seed, rồi chạy bản ASan trên file đó; file nào lỗi thì giữ lại.
# Dùng: bash dynamic/zzuf/run.sh <số phút>      vd: bash dynamic/zzuf/run.sh 480
# Cần: bash targets/build.sh injected asan
source "$(dirname "$0")/../../scripts/common.sh"
MIN="${1:?Thiếu số phút chạy}"
RATIO="${ZZUF_RATIO:-0.004}"   # tỉ lệ bit bị lật
BIN="$BIN_DIR/tcpdump-injected-asan"
[ -x "$BIN" ] || { echo "Chưa có $BIN. Chạy: bash targets/build.sh injected asan" >&2; exit 1; }
[ -d "$ROOT/seeds/corpus-v1" ] || bash "$ROOT/seeds/collect_seeds.sh"
OUT="$ROOT/dynamic/zzuf/out"
rm -rf "$OUT"; mkdir -p "$OUT/crashes"
export ASAN_OPTIONS="detect_leaks=0"
seeds=("$ROOT"/seeds/corpus-v1/*)
end=$(( $(date +%s) + MIN * 60 ))
i=0; runs=0; t0=$(date +%s)
date -Iseconds > "$OUT/start.txt"
tmpf="$(mktemp --suffix=.pcap)"
while [ "$(date +%s)" -lt "$end" ]; do
  s="${seeds[$(( i % ${#seeds[@]} ))]}"
  zzuf -s "$i" -r "$RATIO" < "$s" > "$tmpf"
  if ! timeout "$PER_FILE_TIMEOUT" "$BIN" $TCPDUMP_FLAGS -r "$tmpf" >/dev/null 2>"$OUT/last.err"; then
    if grep -q 'AddressSanitizer' "$OUT/last.err"; then
      cp "$tmpf" "$OUT/crashes/zzuf-seed$i-$(( $(date +%s) - t0 ))s.pcap"
    fi
  fi
  i=$((i + 1)); runs=$((runs + 1))
done
rm -f "$tmpf"
date -Iseconds > "$OUT/end.txt"
echo "Số lần chạy: $runs ($(( runs / (MIN * 60) )) lần/giây), tỉ lệ lật bit $RATIO" | tee "$OUT/stats.txt"
echo "[zzuf] Gộp lỗi:"
bash "$ROOT/scripts/triage.sh" "$OUT/crashes"
echo "[zzuf] Số giây tới crash nằm trong tên file (…-<giây>s.pcap)"
mkdir -p "$ROOT/results/zzuf" && cp "$OUT/triage.txt" "$OUT/start.txt" "$OUT/end.txt" "$OUT/stats.txt" "$ROOT/results/zzuf/"
echo "[zzuf] Đã chép kết quả vào results/zzuf/ (commit thư mục này)"

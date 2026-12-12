#!/usr/bin/env bash
# Người 2: chạy HonggFuzz (fuzzer có dò theo độ phủ) trên bản cấy lỗi.
# Dùng: bash dynamic/honggfuzz/run.sh <số phút>      vd: bash dynamic/honggfuzz/run.sh 480
# Cần: bash targets/build.sh injected hfuzz  (hfuzz-clang và honggfuzz trong PATH)
source "$(dirname "$0")/../../scripts/common.sh"
MIN="${1:?Thiếu số phút chạy}"
BIN="$BIN_DIR/tcpdump-injected-hfuzz"
[ -x "$BIN" ] || { echo "Chưa có $BIN. Chạy: bash targets/build.sh injected hfuzz" >&2; exit 1; }
[ -d "$ROOT/seeds/corpus-v1" ] || bash "$ROOT/seeds/collect_seeds.sh"
OUT="$ROOT/dynamic/honggfuzz/out"
rm -rf "$OUT"; mkdir -p "$OUT/crashes" "$OUT/corpus"
date -Iseconds > "$OUT/start.txt"
( cd "$OUT" && honggfuzz -i "$ROOT/seeds/corpus-v1" --output "$OUT/corpus" --crashdir "$OUT/crashes" \
  -n 1 -t "$PER_FILE_TIMEOUT" --run_time $((MIN * 60)) -q \
  --logfile "$OUT/honggfuzz.log" \
  -- "$BIN" $TCPDUMP_FLAGS -r ___FILE___ )
date -Iseconds > "$OUT/end.txt"
echo "[honggfuzz] Xong. Gộp lỗi:"
bash "$ROOT/scripts/triage.sh" "$OUT/crashes"
echo "[honggfuzz] Thời điểm tìm ra từng crash: ls -l --time-style=+%H:%M $OUT/crashes"
mkdir -p "$ROOT/results/honggfuzz" && cp "$OUT/triage.txt" "$OUT/start.txt" "$OUT/end.txt" "$ROOT/results/honggfuzz/"
echo "[honggfuzz] Đã chép kết quả vào results/honggfuzz/ (commit thư mục này)"

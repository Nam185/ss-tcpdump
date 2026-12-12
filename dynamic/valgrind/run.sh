#!/usr/bin/env bash
# Người 3: so ASan với Valgrind trên CÙNG tập file crash (của HonggFuzz và zzuf).
# Valgrind chạy trên bản debug (-O0, không ASan); ASan chạy trên bản ASan. Đo cả thời gian.
# Dùng: bash dynamic/valgrind/run.sh <thư mục file>   vd: bash dynamic/valgrind/run.sh dynamic/zzuf/out/crashes
# Cần: bash targets/build.sh injected debug ; bash targets/build.sh injected asan
source "$(dirname "$0")/../../scripts/common.sh"
DIR="${1:?Thiếu thư mục file}"
PLAIN="$BIN_DIR/tcpdump-injected-debug"; ASAN="$BIN_DIR/tcpdump-injected-asan"
OUT="$ROOT/dynamic/valgrind/compare.txt"
export ASAN_OPTIONS="detect_leaks=0"
printf '%-40s %-28s %-28s\n' "file" "ASan" "Valgrind" | tee "$OUT"
ta=0; tv=0
for f in "$DIR"/*; do
  [ -f "$f" ] || continue
  s=$(date +%s%N); a="$(timeout 30 "$ASAN" $TCPDUMP_FLAGS -r "$f" 2>&1 >/dev/null || true)"; ta=$((ta + $(date +%s%N) - s))
  s=$(date +%s%N); v="$(timeout 120 valgrind -q --error-exitcode=99 "$PLAIN" $TCPDUMP_FLAGS -r "$f" 2>&1 >/dev/null || true)"; tv=$((tv + $(date +%s%N) - s))
  ak="$(grep -m1 -oE 'AddressSanitizer: [a-z-]+' <<<"$a" | cut -d' ' -f2 || true)"
  vk="$(grep -m1 -oE 'Invalid (read|write)|Use of uninitialised|Conditional jump[^\n]*uninitialised|Invalid free' <<<"$v" || true)"
  printf '%-40s %-28s %-28s\n' "$(basename "$f" | cut -c1-40)" "${ak:-không thấy}" "${vk:-không thấy}" | tee -a "$OUT"
done
echo "Tổng thời gian: ASan $((ta / 1000000)) ms, Valgrind $((tv / 1000000)) ms" | tee -a "$OUT"

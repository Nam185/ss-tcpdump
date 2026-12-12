#!/usr/bin/env bash
# Người 4: chạy cppcheck và Clang Static Analyzer (scan-build) trên bản cấy lỗi.
# Dùng: bash static/run.sh
# Kết quả: static/cppcheck/report.txt, static/scan-build/report.txt, static/summary.txt
source "$(dirname "$0")/../scripts/common.sh"
SRC="$ROOT/injected/tcpdump-4.99.7"
mkdir -p "$ROOT/static/cppcheck" "$ROOT/static/scan-build"

echo "[cppcheck] đang chạy..."
s=$(date +%s)
cppcheck --enable=warning,portability --max-configs=1 --inline-suppr -q -j"$(nproc)" \
  --template='{file}:{line}: {severity}: {id}: {message}' \
  "$SRC"/print-*.c 2> "$ROOT/static/cppcheck/report.txt" || true
tc=$(( $(date +%s) - s ))

echo "[scan-build] đang chạy (cần bin/ đã build libpcap: bash targets/build.sh injected plain)..."
B="$BUILD_DIR/injected-scan"
rm -rf "$B"; mkdir -p "$B"
cp -a "$BUILD_DIR/injected-plain/libpcap" "$B/libpcap"
cp -a "$SRC" "$B/tcpdump"
s=$(date +%s)
( cd "$B/tcpdump" && CC=clang ./configure --without-crypto --without-smi --without-cap-ng >/dev/null 2>&1 &&
  scan-build -o "$B/reports" --use-cc=clang make -j"$(nproc)" ) > "$ROOT/static/scan-build/build.log" 2>&1 || true
tsb=$(( $(date +%s) - s ))
grep -hoE '[a-z0-9_./-]+\.c:[0-9]+:[0-9]+: warning: .*\[[a-z]+\.[A-Za-z.]+\]' "$ROOT/static/scan-build/build.log" \
  | sort -u > "$ROOT/static/scan-build/report.txt" || true

{
  echo "cppcheck: $(wc -l < "$ROOT/static/cppcheck/report.txt") cảnh báo, ${tc}s"
  echo "scan-build: $(wc -l < "$ROOT/static/scan-build/report.txt") cảnh báo, ${tsb}s"
  echo "--- cảnh báo nằm trong 5 file có lỗi cấy (vrrp, tftp, syslog, rip, ntp):"
  grep -hE 'print-(vrrp|tftp|syslog|rip|ntp)\.c' "$ROOT/static/cppcheck/report.txt" "$ROOT/static/scan-build/report.txt" || echo "  (không có)"
} | tee "$ROOT/static/summary.txt"

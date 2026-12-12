#!/usr/bin/env bash
# Gộp crash: chạy lại từng file trong thư mục qua bản ASan, in mỗi lỗi khác nhau 1 dòng.
# Dùng: bash scripts/triage.sh <thư mục file crash> [binary ASan, mặc định bin/tcpdump-injected-asan]
# Kết quả in ra màn hình và lưu <thư mục>/../triage.txt
source "$(dirname "$0")/common.sh"
DIR="${1:?Thiếu thư mục chứa file crash}"
BIN="${2:-$BIN_DIR/tcpdump-injected-asan}"
OUT="$(dirname "$DIR")/triage.txt"
export ASAN_OPTIONS="detect_leaks=0:symbolize=1"
tmp="$(mktemp)"
n=0
for f in "$DIR"/*; do
  [ -f "$f" ] || continue
  n=$((n + 1))
  r="$(timeout "$PER_FILE_TIMEOUT" "$BIN" $TCPDUMP_FLAGS -r "$f" 2>&1 >/dev/null || true)"
  kind="$(grep -m1 -oE 'AddressSanitizer: [a-z-]+' <<<"$r" | cut -d' ' -f2)"
  loc="$(grep -m1 -oE 'print-[a-z0-9_-]+\.c:[0-9]+' <<<"$r")"
  [ -n "$kind" ] && echo "$kind $loc $(basename "$f")" >> "$tmp"
done
{
  echo "File crash đã kiểm: $n"
  echo "Lỗi khác nhau (loại lỗi | vị trí | số file | 1 file mẫu):"
  sort -k1,2 "$tmp" | awk '{k=$1" "$2; c[k]++; if(!(k in s)) s[k]=$3} END{for(k in c) print "  "k" | "c[k]" file | "s[k]}' | sort
} | tee "$OUT"
rm -f "$tmp"

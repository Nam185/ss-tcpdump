#!/usr/bin/env bash
# Đo độ phủ dòng/nhánh của tcpdump trên MỘT thư mục input bất kỳ, theo cùng một cách cho mọi công cụ.
# Dùng:   bash coverage/measure.sh <phiên bản> <thư mục input> <tên lần chạy>
# Ví dụ:  bash coverage/measure.sh 4.9.2 dynamic/aflpp/out/aflpp_4.9.2_asan_run1/default/queue aflpp_4.9.2_asan_run1
#         bash coverage/measure.sh 4.9.2 dynamic/radamsa/out/radamsa_4.9.2_default_run1/samples radamsa_4.9.2_default_run1
# Kết quả: results/coverage/<phiên bản>/<tên lần chạy>/summary.txt + MACHINE.md (commit 2 file này)
# Lưu ý: chạy lần lượt từng lệnh measure, KHÔNG chạy 2 lệnh cùng lúc trên cùng một phiên bản (dùng chung file .gcda).
source "$(dirname "$0")/../scripts/common.sh"

VER="${1:?Thiếu phiên bản: 4.9.2 | 4.9.3 | 4.99.7}"
IN="${2:?Thiếu thư mục input}"
NAME="${3:?Thiếu tên lần chạy, ví dụ aflpp_4.9.2_asan_run1}"
[ -d "$IN" ] || { echo "Không thấy thư mục input: $IN" >&2; exit 1; }

BIN="$BIN_DIR/tcpdump-$VER-cov"
[ -x "$BIN" ] || bash "$ROOT/targets/build.sh" "$VER" cov
TDIR="$BUILD_DIR/$VER-cov/tcpdump"
OUT="$ROOT/coverage/out/$VER-$NAME"
RES="$ROOT/results/coverage/$VER/$NAME"
rm -rf "$OUT"; mkdir -p "$OUT" "$RES"

if lcov --version | grep -qE 'version 1\.'; then
  RC=(--rc lcov_branch_coverage=1); IGN=()
else
  RC=(--rc branch_coverage=1); IGN=(--ignore-errors mismatch,negative,unused,inconsistent)
fi

find "$TDIR" -name '*.gcda' -delete
ok=0; bad=0
# Mọi file thường trong thư mục (kể cả thư mục con), bỏ file ẩn và README của AFL++.
while IFS= read -r -d '' f; do
  if timeout "$PER_FILE_TIMEOUT" "$BIN" $TCPDUMP_FLAGS -r "$f" >/dev/null 2>&1; then ok=$((ok + 1)); else bad=$((bad + 1)); fi
done < <(find "$IN" -type f ! -name '.*' ! -name 'README.txt' -print0)
[ $((ok + bad)) -gt 0 ] || { echo "Thư mục input không có file nào: $IN" >&2; exit 1; }

lcov -q --capture --directory "$TDIR" --output-file "$OUT/cov.info" "${RC[@]}" "${IGN[@]}" 2>"$OUT/lcov.log"
genhtml -q "$OUT/cov.info" --output-directory "$OUT/html" "${RC[@]}" "${IGN[@]}" >>"$OUT/lcov.log" 2>&1 || true

{
  echo "Coverage: tcpdump $VER (biến thể cov), lần chạy $NAME, $(date -Iseconds)"
  echo "Lệnh: tcpdump $TCPDUMP_FLAGS -r <file>, timeout ${PER_FILE_TIMEOUT}s/file"
  echo "Input: $IN ($((ok + bad)) file; $ok chạy xong, $bad thoát với mã lỗi hoặc timeout)"
  lcov --summary "$OUT/cov.info" "${RC[@]}" "${IGN[@]}" 2>&1 | grep -E '^\s+(lines|functions|branches)\.'
} | tee "$RES/summary.txt"
bash "$ROOT/scripts/machine_info.sh" > "$RES/MACHINE.md"
echo "[coverage] Báo cáo HTML: coverage/out/$VER-$NAME/html/index.html"

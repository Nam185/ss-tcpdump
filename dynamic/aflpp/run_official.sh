#!/usr/bin/env bash
# Chạy MỘT lần fuzz chính thức bằng AFL++ (vai 2), theo quy tắc trong results/README.md.
# Dùng (từ thư mục gốc repo):
#   [CPU_ID=1] bash dynamic/aflpp/run_official.sh <phiên bản> <cấu hình> <lần>
# Ví dụ:
#   CPU_ID=1 bash dynamic/aflpp/run_official.sh 4.9.2 asan 1
#
# Cấu hình:
#   asan     bin/tcpdump-<ver>-afl (AFL++ + ASan), seed corpus-v1 đầy đủ, 6 giờ
#   asan24h  như asan nhưng 24 giờ (lần chạy dài trên bản cũ)
#   noasan   bin/tcpdump-<ver>-$NOASAN_VARIANT (mặc định "aflplain", CHỜ vai 1 chốt tên), seed đầy đủ
#   inj      bản cấy lỗi: bin/tcpdump-4.99.7-injected-afl (build bằng dynamic/aflpp/build_injected.sh), seed đầy đủ
#   cmin     như asan, seed = corpus-v1 rút gọn bằng afl-cmin
#   empty    như asan, seed = 1 file 1 byte (AFL++ 4.09c từ chối file 0 byte)
#
# Biến môi trường:
#   RUNNER          tên người chạy, ghi vào summary.txt (mặc định: ChuAn)
#   CPU_ID          nhân CPU để ghim afl-fuzz (mặc định 1; nhân 0 để dành cho hệ thống)
#   HOURS           ghi đè số giờ (mặc định 6; asan24h là 24)
#   NOASAN_VARIANT  tên biến thể AFL++ không ASan (mặc định aflplain)
#   DURATION_SEC    CHỈ để chạy thử, đặt số giây; lần chính thức KHÔNG được dùng
#
# Script làm: kiểm tra điều kiện -> new_run.sh -> afl-fuzz (-V, -b) -> ghi số liệu từ fuzzer_stats
# vào results/aflpp/<ver>/<tên lần chạy>/ (summary.txt, fuzzer_stats, plot_data, seed_skipped.txt).
# Lần chạy bị ngắt: số liệu vẫn được ghi vào summary.txt (trạng thái BỊ NGẮT, không dùng làm lần chính thức). Muốn chạy lại thì xoá results/aflpp/<ver>/<tên> và dynamic/aflpp/out/<tên> rồi chạy lại.
source "$(dirname "$0")/../../scripts/common.sh"
cd "$ROOT"

VER="${1:?Thiếu phiên bản: 4.9.2 | 4.9.3 | 4.99.7}"
CFG="${2:?Thiếu cấu hình: asan | asan24h | noasan | cmin | empty}"
K="${3:?Thiếu số thứ tự lần chạy: 1, 2, 3...}"
RUNNER="${RUNNER:-ChuAn}"
export RUNNER
libpcap_for "$VER" >/dev/null

CPU_ID="${CPU_ID:-1}"
case "$CFG" in asan24h) HOURS="${HOURS:-24}" ;; *) HOURS="${HOURS:-6}" ;; esac
DURATION="${DURATION_SEC:-$((HOURS * 3600))}"

NAME="aflpp_${VER}_${CFG}_run${K}"
OUTROOT="dynamic/aflpp/out"            # đã bị .gitignore chặn (dynamic/**/out*/)
OUT="$OUTROOT/$NAME"
RDIR="results/aflpp/$VER/$NAME"
CONSOLE="$OUTROOT/$NAME.console.log"

# Mã thoát 3 = điều kiện chưa đủ, chưa tạo gì (queue.sh dựa vào mã này để bỏ qua job).
die() { echo "[aflpp] LỖI: $*" >&2; exit 3; }

# ---- 1. Kiểm tra điều kiện ----
command -v afl-fuzz >/dev/null || die "Không thấy afl-fuzz. Chạy env/install_deps.sh."
[ "$CPU_ID" -lt "$(nproc)" ] || die "CPU_ID=$CPU_ID vượt số nhân hiện có ($(nproc))."
core_pattern="$(cat /proc/sys/kernel/core_pattern)"
if [[ "$core_pattern" == \|* && -z "${ALLOW_BAD_CORE_PATTERN:-}" ]]; then
  die "core_pattern đang chuyển core dump cho chương trình khác (apport...), AFL++ có thể bỏ sót crash.
       Chạy:  echo core | sudo tee /proc/sys/kernel/core_pattern   (mất hiệu lực sau khi khởi động lại)"
fi
[ ! -e "$OUT" ] && [ ! -e "$RDIR" ] || die "Đã có $OUT hoặc $RDIR. Chọn số lần khác, hoặc xoá nếu là lần chạy hỏng."

AFLBIN="$BIN_DIR/tcpdump-$VER-afl"
case "$CFG" in
  asan|asan24h) BIN="$AFLBIN";                                       SEEDS="seeds/corpus-v1" ;;
  noasan)       BIN="$BIN_DIR/tcpdump-$VER-${NOASAN_VARIANT:-aflplain}"; SEEDS="seeds/corpus-v1" ;;
  inj)          BIN="$BIN_DIR/tcpdump-$VER-injected-afl";           SEEDS="seeds/corpus-v1" ;;
  cmin)         BIN="$AFLBIN";                                       SEEDS="$OUTROOT/_seeds/cmin-$VER" ;;
  empty)        BIN="$AFLBIN";                                       SEEDS="$OUTROOT/_seeds/empty" ;;
  *) die "Cấu hình không hỗ trợ: $CFG (asan | asan24h | noasan | cmin | empty)" ;;
esac
[ -x "$BIN" ] || die "Chưa có ${BIN#$ROOT/}. Build: bash targets/build.sh $VER afl (cấu hình noasan: hỏi vai 1 tên biến thể rồi đặt NOASAN_VARIANT; cấu hình inj: bash dynamic/aflpp/build_injected.sh)."

# Corpus gốc phải khớp manifest của nhóm (cùng cách tính với seeds/collect_seeds.sh).
CORPUS_NOTE="không dùng corpus-v1 trực tiếp"
if [ "$CFG" != "empty" ]; then
  [ -d seeds/corpus-v1 ] || die "Chưa có seeds/corpus-v1. Chạy: bash seeds/collect_seeds.sh"
  if (cd seeds/corpus-v1 && find . -type f -printf '%P\n' | LC_ALL=C sort | xargs -d '\n' sha256sum) | cmp -s - seeds/corpus-v1.sha256; then
    CORPUS_NOTE="khớp seeds/corpus-v1.sha256"
  elif [ -n "${ALLOW_CORPUS_MISMATCH:-}" ]; then
    CORPUS_NOTE="KHÔNG khớp seeds/corpus-v1.sha256 (ALLOW_CORPUS_MISMATCH=1)"
  else
    die "seeds/corpus-v1 không khớp seeds/corpus-v1.sha256. Chạy lại seeds/collect_seeds.sh, nếu vẫn lệch thì báo vai 1."
  fi
fi

# Seed dẫn xuất (tạo một lần, nằm trong out/ nên không bị commit).
mkdir -p "$OUTROOT/_seeds"
case "$CFG" in
  cmin)
    if [ ! -d "$SEEDS" ]; then
      echo "[aflpp] afl-cmin: rút gọn seeds/corpus-v1 bằng ${BIN#$ROOT/}"
      AFL_SKIP_CPUFREQ=1 afl-cmin -i seeds/corpus-v1 -o "$SEEDS" -m none -- "$BIN" $TCPDUMP_FLAGS -r @@ \
        >"$OUTROOT/_seeds/cmin-$VER.log" 2>&1 || die "afl-cmin lỗi, xem $OUTROOT/_seeds/cmin-$VER.log"
    fi ;;
  empty)
    mkdir -p "$SEEDS"; printf '\0' > "$SEEDS/seed-1byte.bin" ;;
esac
N_SEEDS="$(find "$SEEDS" -type f | wc -l)"

# ---- 2. Tạo thư mục kết quả chuẩn ----
bash scripts/new_run.sh aflpp "$VER" "$CFG" "$K"

# ---- 3. Chạy ----
# AFL_IGNORE_SEED_PROBLEMS: bỏ qua seed làm crash/treo bản cũ ở bước dry run (nếu không afl-fuzz thoát ngay).
# AFL_SKIP_CPUFREQ: VM không có điều chỉnh xung nhịp. AFL_NO_UI: chạy được dưới nohup/tmux.
ENVV=(AFL_IGNORE_SEED_PROBLEMS=1 AFL_SKIP_CPUFREQ=1 AFL_NO_UI=1)
CMD=(afl-fuzz -i "$SEEDS" -o "$OUT" -m none -V "$DURATION" -b "$CPU_ID" -- "${BIN#$ROOT/}" $TCPDUMP_FLAGS -r @@)
{
  echo
  echo "# --- ghi tự động bởi dynamic/aflpp/run_official.sh, $(date -Iseconds) ---"
  echo "cd ss-tcpdump   # thư mục gốc repo"
  echo "${ENVV[*]} ${CMD[*]}"
  echo "# Seed: $SEEDS ($N_SEEDS file); corpus-v1 $CORPUS_NOTE; nhân CPU $CPU_ID; thời lượng $DURATION giây"
  [ -z "${DURATION_SEC:-}" ] || echo "# CẢNH BÁO: DURATION_SEC được đặt -> KHÔNG phải lần chạy chính thức"
} >> "$RDIR/command.txt"

echo "[aflpp] $NAME: bắt đầu $(date -Iseconds), $DURATION giây, nhân $CPU_ID, binary ${BIN#$ROOT/}"
START="$(date -Iseconds)"
STATS="$OUT/default/fuzzer_stats"
stat() { awk -F' *: *' -v k="$1" '$1==k {print $2; exit}' "$STATS"; }

# Ghi số liệu vào summary.txt: điền các dòng <...> ở đầu file và ghi một khối chi tiết ở cuối file.
# Được gọi định kỳ lúc đang chạy (mỗi INTERIM_SEC giây, mặc định 300), khi bị dừng và khi kết thúc.
# Mỗi lần ghi đè khối cũ nên file không bị trùng. $1 = trạng thái, $2 = mốc kết thúc (rỗng nếu đang chạy).
write_summary() {
  local status="$1" end_ts="${2:-}"
  [ -f "$STATS" ] || return 0
  local now run_time execs avg dur_h first_ms first_h sk_crash sk_tmo start_fmt end_fmt f
  now="$(date '+%F %H:%M:%S')"
  run_time="$(stat run_time)"; execs="$(stat execs_done)"
  avg="$(awk -v e="$execs" -v t="$run_time" 'BEGIN{ if (t > 0) printf "%.1f", e / t; else print "n/a" }')"
  dur_h="$(awk -v t="$run_time" 'BEGIN{printf "%.2f", t / 3600}')"
  first_ms="$(ls "$OUT/default/crashes" 2>/dev/null | grep -o 'time:[0-9]*' | cut -d: -f2 | sort -n | head -1 || true)"
  if [ -n "$first_ms" ]; then
    first_h="$(awk -v ms="$first_ms" 'BEGIN{printf "%.3f giờ (tính từ lúc afl-fuzz khởi động)", ms / 3600000}')"
  else
    first_h="chưa có crash"
  fi
  sed -E 's/\x1b\[[0-9;]*m//g' "$CONSOLE" | grep -a -E 'results in a (crash|timeout), skipping' \
    | sed -E "s/.*orig:([^']*)'.*results in a (crash|timeout).*/\2 \1/" > "$RDIR/seed_skipped.txt" || true
  sk_crash="$(grep -c '^crash' "$RDIR/seed_skipped.txt" || true)"
  sk_tmo="$(grep -c '^timeout' "$RDIR/seed_skipped.txt" || true)"
  start_fmt="$(date -d "$START" '+%F %H:%M')"
  if [ -n "$end_ts" ]; then end_fmt="$(date -d "$end_ts" '+%F %H:%M')"; else end_fmt="đang chạy (cập nhật lúc $now)"; fi

  f="$RDIR/summary.txt"
  # Xoá khối cũ, rồi điền các dòng <...> ở phần mẫu (dòng nào không khớp thì giữ nguyên).
  sed -i '/^=== KHỐI TỰ ĐỘNG BẮT ĐẦU/,/^=== KHỐI TỰ ĐỘNG KẾT THÚC/d' "$f"
  sed -i -E \
    -e "s|^Bắt đầu: .*|Bắt đầu: $start_fmt (giờ của VM)|" \
    -e "s|^Kết thúc: .*|Kết thúc: $end_fmt|" \
    -e "s|^Thời lượng: .*|Thời lượng: $dur_h giờ (run_time $run_time giây; yêu cầu $DURATION giây) - $status|" \
    -e "s|^Số nhân CPU dùng: .*|Số nhân CPU dùng: 1 (nhân $CPU_ID)|" \
    -e "s|^Seed corpus: .*|Seed corpus: $SEEDS ($N_SEEDS file); corpus-v1 $CORPUS_NOTE|" \
    -e "s|^Tốc độ trung bình: .*|Tốc độ trung bình: $avg exec/s|" \
    -e "s|^Crash thô: .*|Crash thô: $(stat saved_crashes) (hang thô: $(stat saved_hangs))|" \
    -e "s|^Thời gian tới crash đầu tiên: .*|Thời gian tới crash đầu tiên: $first_h|" \
    "$f"
  {
    echo "=== KHỐI TỰ ĐỘNG BẮT ĐẦU (run_official.sh, số liệu lấy từ fuzzer_stats) ==="
    echo "Trạng thái: $status (ghi lúc $now)"
    echo "Bắt đầu thực tế: $START"
    if [ -n "$end_ts" ]; then echo "Kết thúc thực tế: $end_ts"; fi
    echo "Phiên bản AFL++: $(stat afl_version)"
    echo "Thời lượng chạy (run_time): $run_time giây (yêu cầu: $DURATION giây)"
    echo "Số lần thực thi (execs_done): $execs"
    echo "Tốc độ trung bình (execs_done / run_time): $avg exec/s"
    echo "Corpus hiện tại (corpus_count): $(stat corpus_count)"
    echo "Số vòng đã xong (cycles_done): $(stat cycles_done)"
    echo "Độ phủ bitmap theo AFL++ (bitmap_cvg, KHÔNG phải gcov): $(stat bitmap_cvg)"
    echo "Crash thô (saved_crashes): $(stat saved_crashes)"
    echo "Hang thô (saved_hangs): $(stat saved_hangs)"
    echo "Thời gian tới crash đầu tiên: $first_h"
    echo "Seed bị AFL++ bỏ qua ở dry run: $sk_crash crash, $sk_tmo timeout (danh sách: seed_skipped.txt)"
    echo "Binary: ${BIN#$ROOT/}; seed: $SEEDS ($N_SEEDS file); corpus-v1 $CORPUS_NOTE; nhân CPU: $CPU_ID"
    if [ -n "${DURATION_SEC:-}" ]; then echo "CẢNH BÁO: chạy thử với DURATION_SEC, KHÔNG phải lần chạy chính thức"; fi
    echo "=== KHỐI TỰ ĐỘNG KẾT THÚC ==="
  } >> "$f"
  cp "$STATS" "$RDIR/fuzzer_stats"
  if [ -f "$OUT/default/plot_data" ]; then cp "$OUT/default/plot_data" "$RDIR/plot_data"; fi
}

# afl-fuzz chạy nền để script nhận được tín hiệu dừng ngay (kill, pkill, queue.sh bị ngắt);
# khi đó script chuyển tín hiệu cho afl-fuzz, chờ nó thoát rồi vẫn ghi số liệu vào summary.txt.
INTERRUPTED=0
env "${ENVV[@]}" "${CMD[@]}" >"$CONSOLE" 2>&1 &
AFLPID=$!
trap 'INTERRUPTED=1; echo "[aflpp] nhận tín hiệu dừng, chuyển cho afl-fuzz" >&2; kill -TERM "$AFLPID" 2>/dev/null || true' TERM INT
( while sleep "${INTERIM_SEC:-300}"; do write_summary "ĐANG CHẠY" || true; done ) &
UPDPID=$!
rc=0
wait "$AFLPID" || rc=$?
while kill -0 "$AFLPID" 2>/dev/null; do wait "$AFLPID" || rc=$?; done
pkill -P "$UPDPID" 2>/dev/null || true   # dừng cả lệnh sleep con, nếu không nó giữ ống dẫn và làm lệnh | tail bị treo
kill "$UPDPID" 2>/dev/null || true
wait "$UPDPID" 2>/dev/null || true
trap - TERM INT
END="$(date -Iseconds)"
echo "[aflpp] $NAME: kết thúc $END, afl-fuzz thoát với mã $rc"

[ -f "$STATS" ] || { echo "[aflpp] Không có $STATS, xem $CONSOLE" >&2; exit "${rc:-1}"; }
RUN_TIME="$(stat run_time)"
COMPLETE=0
if [ "$INTERRUPTED" = 1 ]; then
  STATUS="BỊ NGẮT (script nhận tín hiệu dừng), KHÔNG phải lần chạy chính thức"
elif awk -v t="$RUN_TIME" -v d="$DURATION" 'BEGIN{exit !(t >= d * 0.99)}'; then
  STATUS="HOÀN CHỈNH"; COMPLETE=1
else
  STATUS="BỊ NGẮT (afl-fuzz dừng sớm, run_time $RUN_TIME giây < $DURATION giây), KHÔNG phải lần chạy chính thức"
fi
if [ -n "${DURATION_SEC:-}" ]; then STATUS="$STATUS; CHẠY THỬ (DURATION_SEC)"; fi
write_summary "$STATUS" "$END"
du -k "$RDIR/plot_data" 2>/dev/null | awk '$1 > 2048 {print "[aflpp] Cảnh báo: plot_data > 2 MB, cân nhắc nén trước khi commit"}'

if [ "$COMPLETE" = 1 ]; then
  echo "[aflpp] Xong $NAME. Số liệu đã được ghi vào $RDIR/summary.txt. Việc còn lại:"
  echo "  1. Điền tay dòng 'Lỗi duy nhất sau khi gộp' và 'Ghi chú' trong summary.txt"
  echo "  2. bash coverage/measure.sh $VER $OUT/default/queue $NAME     (chạy lần lượt, không chạy 2 lệnh measure cùng lúc)"
  echo "  3. tar czf $NAME.tar.gz -C $OUTROOT $NAME   -> Drive 02_runs/ ; file trong $OUT/default/crashes -> Drive 03_crashes/"
  echo "  4. Có crash: gộp theo quy tắc 5, ghi triage/bugs.csv, báo vai 3"
  echo "  5. git add results/ triage/ && git commit && git push   (KHÔNG commit crashes/, queue/, out/)"
  exit "$rc"
fi
echo "[aflpp] $NAME: $STATUS. Số liệu giữa chừng đã được ghi vào $RDIR/summary.txt." >&2
exit 4

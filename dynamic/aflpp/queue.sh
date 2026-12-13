#!/usr/bin/env bash
# Chạy hàng đợi các lần fuzz chính thức song song, mỗi lần 1 nhân CPU (gọi run_official.sh).
# Dùng (từ thư mục gốc repo), nên chạy dưới nohup hoặc tmux vì mất nhiều giờ:
#   CPUS="1 2 3" nohup bash dynamic/aflpp/queue.sh > dynamic/aflpp/out/queue.out 2>&1 &
# Biến môi trường:
#   RUNNER tên người chạy (mặc định: ChuAn)
#   CPUS   danh sách nhân dùng, mỗi nhân một worker (mặc định "1 2 3"; để nhân 0 cho hệ thống và measure.sh)
#   JOBS   file danh sách (mặc định dynamic/aflpp/jobs.txt)
# Các biến NOASAN_VARIANT, DURATION_SEC, HOURS... được truyền xuống run_official.sh.
# Dừng cả hàng đợi: Ctrl-C (hoặc kill) tiến trình queue.sh; lần chạy đang dở phải xoá rồi chạy lại.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
cd "$ROOT"
RUNNER="${RUNNER:-ChuAn}"
export RUNNER

CPUS="${CPUS:-1 2 3}"
JOBS="${JOBS:-dynamic/aflpp/jobs.txt}"
OUTROOT="dynamic/aflpp/out"; LOGDIR="$OUTROOT/_logs"
mkdir -p "$LOGDIR"
Q="$OUTROOT/_queue.txt"; LOG="$OUTROOT/queue.log"
grep -v -E '^\s*(#|$)' "$JOBS" > "$Q"
[ -s "$Q" ] || { echo "Danh sách job rỗng: $JOBS" >&2; exit 1; }
echo "[$(date -Iseconds)] queue bắt đầu: $(wc -l < "$Q") job, nhân: $CPUS, RUNNER=$RUNNER" | tee -a "$LOG"

# Lấy một dòng đầu của hàng đợi (có khoá để các worker không lấy trùng).
pop() { ( flock 9; line="$(head -n1 "$Q")"; [ -n "$line" ] || exit 1; sed -i '1d' "$Q"; echo "$line" ) 9>"$Q.lock"; }

worker() {
  local cpu="$1" job ver cfg k name rc
  while job="$(pop)"; do
    read -r ver cfg k <<<"$job"
    name="aflpp_${ver}_${cfg}_run${k}"
    if [ -e "results/aflpp/$ver/$name" ]; then
      echo "[$(date +%T)] nhân $cpu BỎ QUA $job: đã có results/aflpp/$ver/$name (nếu là lần chạy dở thì xoá rồi chạy lại)" | tee -a "$LOG"
      continue
    fi
    echo "[$(date +%T)] nhân $cpu BẮT ĐẦU $job" | tee -a "$LOG"
    CPU_ID="$cpu" bash "$HERE/run_official.sh" "$ver" "$cfg" "$k" >"$LOGDIR/$name.runner.log" 2>&1
    rc=$?
    case "$rc" in
      0) echo "[$(date +%T)] nhân $cpu XONG $job" | tee -a "$LOG" ;;
      3) echo "[$(date +%T)] nhân $cpu BỎ QUA $job: điều kiện chưa đủ, xem $LOGDIR/$name.runner.log" | tee -a "$LOG" ;;
      *) echo "[$(date +%T)] nhân $cpu LỖI $job (mã $rc), xem $LOGDIR/$name.runner.log" | tee -a "$LOG" ;;
    esac
  done
}

trap 'echo "[queue] bị ngắt, dừng các worker"; kill 0' INT TERM
for c in $CPUS; do worker "$c" & done
wait
echo "[$(date -Iseconds)] queue kết thúc. Tổng hợp trạng thái:" | tee -a "$LOG"
grep -E 'BỎ QUA|LỖI' "$LOG" | tail -n 30

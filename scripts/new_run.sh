#!/usr/bin/env bash
# Tạo thư mục kết quả chuẩn cho MỘT lần chạy chính thức, trước khi bắt đầu chạy.
# Dùng:   RUNNER="<tên>" bash scripts/new_run.sh <tool> <phiên bản> <cấu hình> <số lần>
# Ví dụ:  RUNNER="Minh" bash scripts/new_run.sh aflpp 4.9.2 asan 1
# Tạo:    results/<tool>/<phiên bản>/<tool>_<phiên bản>_<cấu hình>_run<k>/ gồm MACHINE.md, command.txt, summary.txt
source "$(dirname "$0")/common.sh"

TOOL="${1:?Thiếu tool: aflpp | radamsa | valgrind | msan | honggfuzz | cppcheck | scan-build | esbmc}"
VER="${2:?Thiếu phiên bản: 4.9.2 | 4.9.3 | 4.99.7}"
CFG="${3:?Thiếu cấu hình, ví dụ asan, plain, cmin, empty}"
K="${4:?Thiếu số thứ tự lần chạy: 1, 2, 3...}"
libpcap_for "$VER" >/dev/null

NAME="${TOOL}_${VER}_${CFG}_run${K}"
DIR="$ROOT/results/$TOOL/$VER/$NAME"
[ -e "$DIR" ] && { echo "Đã có $DIR, chọn số lần chạy khác." >&2; exit 1; }
mkdir -p "$DIR"

bash "$ROOT/scripts/machine_info.sh" > "$DIR/MACHINE.md"

cat > "$DIR/command.txt" <<EOF
# Dán NGUYÊN VĂN lệnh đã chạy vào đây.
# Binary dùng: bin/tcpdump-$VER-<biến thể>; lệnh tcpdump: tcpdump $TCPDUMP_FLAGS -r <file>
EOF

cat > "$DIR/summary.txt" <<EOF
Lần chạy: $NAME
Người chạy: ${RUNNER:-<điền tên>}
Bắt đầu: <YYYY-MM-DD HH:MM>
Kết thúc: <YYYY-MM-DD HH:MM>
Thời lượng: <giờ> (chuẩn: 6 giờ; lần 24 giờ ghi rõ)
Số nhân CPU dùng: 1
Seed corpus: seeds/corpus-v1 (collect_seeds.sh báo khớp: có/không) | hoặc ghi rõ corpus khác
Tốc độ trung bình: <exec/s>
Crash thô: <số file crash>
Lỗi duy nhất sau khi gộp: <số> (bug_id trong triage/bugs.csv: ...)
Thời gian tới crash đầu tiên: <giờ>
Coverage: xem results/coverage/$VER/$NAME/summary.txt (chạy coverage/measure.sh)
Output đầy đủ trên Drive: 02_runs/$NAME.tar.gz
Ghi chú:
EOF

echo "[run] Đã tạo results/$TOOL/$VER/$NAME/"
echo "[run] Sau khi chạy xong:"
echo "      1. Dán lệnh vào command.txt, điền summary.txt"
echo "      2. bash coverage/measure.sh $VER <thư mục input cuối> $NAME"
echo "      3. Nén output: tar czf $NAME.tar.gz <thư mục output>, đưa lên Drive 02_runs/"
echo "      4. git add results/ && git commit && git push"

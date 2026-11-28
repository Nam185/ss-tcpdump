# results/ — quy ước chạy chính thức

## Quy trình cho MỘT lần chạy chính thức (fuzzer)

1. Tạo thư mục kết quả **trước khi chạy**:
   `RUNNER="<tên>" bash scripts/new_run.sh <tool> <phiên bản> <cấu hình> <k>`
   → `results/<tool>/<phiên bản>/<tool>_<phiên bản>_<cấu hình>_run<k>/` có sẵn `MACHINE.md`, `command.txt`, `summary.txt`.
2. Chạy trên **máy chuẩn**, **1 nhân CPU**, **6 giờ** (lần 24 giờ ghi rõ trong summary), seed `seeds/corpus-v1`
   (chạy `bash seeds/collect_seeds.sh` phải báo "Khớp"), binary `bin/tcpdump-<phiên bản>-<biến thể>`,
   lệnh tcpdump đúng `TCPDUMP_FLAGS` trong `scripts/common.sh`.
3. Chạy xong:
   - dán nguyên văn lệnh vào `command.txt`, điền `summary.txt`;
   - đo coverage: `bash coverage/measure.sh <phiên bản> <thư mục input cuối> <tên lần chạy>`
     (AFL++: thư mục `queue/` của output; Radamsa: thư mục mẫu đã lưu). Chạy lần lượt, không chạy 2 lệnh measure cùng lúc;
   - lỗi mới ghi vào `triage/bugs.csv`;
   - nén output đầy đủ `tar czf <tên lần chạy>.tar.gz <thư mục output>`, đưa lên Drive `02_runs/`, file crash lên `03_crashes/`;
   - `git add results/ triage/ && git commit && git push`.

## Cấu trúc

```
results/<tool>/<version>/<tool>_<version>_<config>_run<k>/
├── MACHINE.md     # tự tạo
├── command.txt    # lệnh đã chạy, nguyên văn
└── summary.txt    # số liệu chính
results/coverage/<version>/<tên lần chạy>/summary.txt   # do coverage/measure.sh tạo
```

Công cụ tĩnh (cppcheck, scan-build, ESBMC) cũng dùng `new_run.sh` để có `MACHINE.md`; bỏ qua bước coverage.

Chỉ commit file nhỏ dạng text hoặc ảnh. Mọi con số đưa vào slide hay báo cáo phải có nguồn trong thư mục này.

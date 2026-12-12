# Bài cuối kỳ — lệnh cho từng người

Đề tài: **Comparing Fuzzing and Static Analysis Tools on the Latest tcpdump (4.99.7)**
Target: tcpdump 4.99.7, chấm công cụ bằng bản cấy 5 lỗi (`injected/tcpdump-4.99.7`).

Chuẩn bị (mọi người): `git pull && bash env/install_deps.sh && bash seeds/collect_seeds.sh`

| Người | Công cụ | Build | Chạy |
|---|---|---|---|
| 2 | HonggFuzz + ASan | `bash targets/build.sh injected hfuzz` | `bash dynamic/honggfuzz/run.sh 480` (8 giờ, qua đêm) |
| 3 | zzuf + ASan, Valgrind | `bash targets/build.sh injected asan` và `bash targets/build.sh injected debug` | `bash dynamic/zzuf/run.sh 480` (qua đêm), sáng: `bash dynamic/valgrind/run.sh dynamic/zzuf/out/crashes` |
| 4 | cppcheck, scan-build | `bash targets/build.sh injected plain` | `bash static/run.sh` (khoảng 3 phút) |

Xong thì: `git add results/ static/ dynamic/valgrind/compare.txt && git commit -m "kết quả <tên công cụ>" && git push`
File crash KHÔNG commit (đã bị .gitignore chặn).

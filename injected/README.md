# injected/ — bản cấy lỗi (vai 1)

`injected/tcpdump-4.99.7/` là cây mã nguồn tcpdump 4.99.7 đã được **cấy 5 lỗi** so với bản gốc.
Không kèm diff. Nhiệm vụ của vai 2, 3, 4 là chạy lại công cụ của mình trên bản này và xem bắt được mấy lỗi.

## 5 lỗi (vai 1 giữ đáp án riêng, chưa công bố đến hết 29/11)

- Đều là lỗi an toàn bộ nhớ, mỗi lỗi ở một parser khác nhau.
- 4 lỗi ASan bắt được, 1 lỗi chỉ MSan bắt (đọc biến chưa khởi tạo).
- Bản gốc 4.99.7 chạy toàn bộ seed corpus và 2 input kích hoạt đều **không** crash, nên mọi crash tìm thấy ở bản này là do lỗi cấy, không phải CVE có sẵn.

## Cách build và chạy

Trỏ `targets/build.sh` vào cây này, hoặc build tay giống biến thể asan/msan trong `scripts/common.sh`:

```bash
# ASan + UBSan
cp -a injected/tcpdump-4.99.7 /tmp/inj && cp -a build/4.99.7-asan/libpcap /tmp/inj-libpcap
# (hoặc build libpcap 1.10.7 tĩnh như targets/build.sh làm, đặt cạnh thư mục tcpdump)
cd /tmp/inj && CC=clang \
  CFLAGS="-g -O1 -fno-omit-frame-pointer -fsanitize=address,undefined -fno-sanitize=alignment" \
  LDFLAGS="-g -O1 -fno-omit-frame-pointer -fsanitize=address,undefined -fno-sanitize=alignment" \
  ./configure --without-crypto --without-smi --without-cap-ng && make -j"$(nproc)"
```

Sau đó fuzz hoặc chạy lại corpus/mẫu của mình qua binary này, dùng đúng `TCPDUMP_FLAGS`.
Ghi mỗi lỗi tìm được vào `triage/bugs.csv` (cột `location` ghi `print-*.c:dòng` theo ASan).

## Gợi ý để đủ độ phủ

- Chạy ở cả chế độ không `-v` và có `-v`/`-vv`: vài lỗi chỉ xuất hiện khi bật verbose.
- Một vài lỗi kích hoạt ngay với seed corpus; vài lỗi cần input đặc biệt (gói dài hơn, nhiều bản ghi hơn) nên phải fuzz mới tới.
- Lỗi đọc biến chưa khởi tạo: ASan không thấy, phải build thêm biến thể MSan.

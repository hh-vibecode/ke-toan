# App KẾ TOÁN (tài chính) — luật làm việc cho Claude

- **ANH GỬI YÊU CẦU BẰNG HÌNH ẢNH → LÀM XONG LUÔN GỬI KÈM BẢN UPDATE NGẮN ĐỂ COPY** (anh Hải chốt 23/12/2026, áp cho mọi app, TRỪ Văn phòng ảo):
  cuối báo cáo đặt 1 khối ``` chứa tin nhắn gửi thẳng được cho người đã nhắn yêu cầu trong ảnh. Không đợi anh nhắc.
  Đánh số đúng theo các ý trong ảnh, mỗi ý 1 dòng: đã làm gì, xem / bấm ở đâu; ý nào chưa làm hoặc làm khác yêu cầu thì ghi rõ. KHÔNG xưng hô anh / chị / em / ạ trong khối. Lời thường, chữ trơn
  (không in đậm, bảng, thuật ngữ code), không đưa chuyện nội bộ (lỗi đã sửa, CSDL, câu hỏi chờ anh quyết). Phần kỹ thuật / rủi ro báo anh riêng, ngoài khối.

Làm việc bằng tiếng Việt, gọi người dùng là **anh** (anh Hải). Ký tên **Monsieur Claude** ở commit, sổ việc, ghi chú code — **KHÔNG hiện tên trên giao diện / dữ liệu app** (anh 13/10: "k đc ký tên m"; người sửa / nhật ký ghi "Hệ thống").
**Đầu mỗi phiên: `git pull` rồi đọc `VIEC.md`** (sổ việc: đang nợ, chờ anh quyết, quy tắc đã chốt, nhật ký).
Xong việc thì cập nhật sổ ngay trong phiên, commit + push trước khi kết thúc. Anh đã quyết rồi thì LÀM, đừng hỏi lại.
Bối cảnh đầy đủ lúc khởi tạo: `BRIEF.md` (đọc 1 lần ở phiên đầu).

## Tách biệt (anh chốt 1/10/2026: "3 app không liên quan tới nhau")
- App này là app RIÊNG: thư mục `C:\Users\HP\Desktop\ke-toan`, repo `hh-vibecode/ke-toan`, GitHub Pages riêng.
- KHÔNG sửa / commit / ghi sổ vào repo khác: `mkt-sale-app` (MKT/Sale), `qc-cskh` (QC CSKH), `1.Dashboard-Meta` (chỉ đọc).
  Không đọc file khoá của app khác. Phiên Claude của các app KHÔNG đọc được hội thoại của nhau.
- Cần gì từ app khác (cột mới trên bảng dùng chung, một hàm RPC, số liệu đã tính sẵn) → ghi `VIEC.md` mục "Phụ thuộc chéo",
  báo anh chuyển lời cho phiên app đó. Không tự sửa sang.
- **Tiền tố riêng: `kt_`** (bảng, view, hàm) và **`kt-`** (lịch pg_cron, Edge Function, workflow, khoá trong `job_moc`).
  Đã đăng ký trong `QUY-UOC-DUNG-CHUNG-SUPABASE.md` (repo mkt-sale-app) ngày 1/10/2026.
- **Đăng nhập bằng TÀI KHOẢN + MẬT KHẨU riêng của app kế toán** (bảng `kt_nguoi_dung`), phân quyền KIỂU app MKT/Sale
  (Supreme / Admin toàn quyền, vị trí khác tick từng trang xem / sửa) — anh chốt 05/10/2026. KHÔNG dùng chung
  `sales_users` / `dang-nhap` của MKT.

## Supabase dùng chung (`bcrpxfvvjsjpvbksqzls`)
- Quy ước đầy đủ: https://github.com/hh-vibecode/mkt-sale-app/blob/main/QUY-UOC-DUNG-CHUNG-SUPABASE.md
- Chỉ ĐỌC bảng app khác; bảng dùng chung chỉ được THÊM; không đụng khoá legacy (anon, service_role), JWT secret,
  cài đặt Auth, Edge Function `dang-nhap`, hàm `la_quan_tri()`, cấu trúc `sales_users`.
  Ngoại lệ (anh đồng ý 17/11/2026): bảng so chung `so_dt_2app` (app MKT tạo) — app kế toán xoá + ghi lại CHỈ dòng `ben='kt'` mỗi đêm
  (lịch `kt-so-dt-2app` 21:30), trao đổi lệch qua `so_dt_2app_tin` (ghi dòng `ben='kt'`). Không đụng dòng `ben='mkt'`, không đổi luật tính bên nào.
- Dữ liệu tài chính là nhạy cảm: bảng `kt_*` bật RLS, KHÔNG cho anon đọc thẳng. Trình duyệt chỉ gọi hàm `kt_*`
  (security definer, `set search_path=public`) và hàm tự kiểm phiên đăng nhập + quyền theo trang (`kt_chan`; mật khẩu băm bcrypt, có Đổi mật khẩu). Không bao giờ
  đặt khoá quản trị trong trang web.
- Đọc phải phân trang (tối đa 1000 dòng / lần), chỉ chọn cột cần, chỉ đọc phần mới; ghi hàng loạt gộp 1 lệnh, `return=minimal`;
  job nặng chỉ chạy khi dữ liệu đổi. Mọi thay đổi CSDL lưu file `supabase-schema-*.sql`.

## Cách làm việc
- **Minh bạch, không giấu:** anh không trách khi làm sai. Mỗi báo cáo kể đủ việc làm sai (kể cả đã tự sửa), phần CHƯA kiểm
  được, rủi ro tiềm tàng (dữ liệu, quyền, bảo mật, job, số liệu). Không chắc thì nói không chắc. Cùng nhau giải quyết.
- **Tự làm, không giao việc cho anh:** SQL, deploy, cấu hình làm được thì tự làm rồi báo. Chỉ nhờ anh khi thật sự bị chặn.
- **Chống 404 (sự cố 21/11/2026: index git hỏng → commit 901f86e xoá 395 file, app 404):** đầu phiên chạy
  `git config core.hooksPath scripts/git-hooks` (máy mới / clone mới phải chạy lại). Hook chặn commit thiếu `index.html` hoặc xoá > 5 file,
  chặn push commit thiếu `index.html` / `phien-ban.txt`. KHÔNG bỏ qua hook (`--no-verify`). `git status` thấy hàng loạt `??` / `D` lạ → DỪNG, đừng commit.
  Đẩy xong luôn `curl` trang live kiểm mã 200.
- **Commit:** pull → `git diff --cached --stat` (chỉ đúng file mình sửa) → commit → push. Push bị từ chối → `git pull --rebase`,
  xung đột giải TAY từng chỗ, kiểm 0 dấu `<<<<<<<` và cú pháp OK rồi mới push — mỗi bước 1 lệnh, không nối `&&` sau bước kiểm.
- **Đóng dấu phiên bản bằng `scripts/dong-dau.js`** (số phiên bản v1.N tăng theo số lần sửa index.html + giờ máy thật — anh 15/10/2026; từ 19/10 script ghi + git add `phien-ban.txt` → app mọi TK tự tải lại khi có bản mới, nên LUÔN chạy dong-dau trước khi commit index.html). Trước đây: **Đóng dấu `APP_VERSION` bằng giờ máy thật** (`date` / `Get-Date`), không tự ước. Đẩy xong đợi trang live hiện đúng bản mới
  rồi **báo anh F5**.
- **Khoá / token / mật khẩu:** không in ra màn hình, không dán vào chat, không commit. Máy: `kt-keys.local.txt` (gitignore).
  Soát file khoá CHỈ in tên dòng (`grep -o '^[A-Z_]*'`) — giá trị nằm dòng dưới vẫn có thể bị in lộ (sự cố 30/9).
- Thao tác ra ngoài khó gỡ (ghi / xoá hàng loạt trên phần mềm khác): chạy thử trước, báo số trước.
- Số liệu tài chính: đối chiếu với nguồn gốc trước khi trình; thiếu dữ liệu KHÔNG phải là khớp.

## Giao diện (anh đã chốt cho mọi app)
- Không icon emoji trang trí (chỉ icon SVG + ký hiệu nút ✏ ✓ ✕ ▶ ☰). Không đoạn chú thích dài dưới tiêu đề thẻ — dùng badge gọn.
- Bảng: số căn phải thẳng cột, tiêu đề cùng phía dữ liệu. Thẻ chỉ số: 3 thẻ / hàng, hàng 1 tiền, hàng 2 số lượng.
- Thêm trạng thái / lựa chọn mới thì bộ lọc, thẻ, màu phải nhận ngay.
- **Anh rất kỹ tính về giao diện (anh: "t bị OCD") — mọi thứ phải GỌN GÀNG, THẲNG HÀNG, DỄ NHÌN** (anh 24/10/2026). Trước khi đẩy bản có giao diện:
  chụp ảnh (Chrome headless) soát bằng mắt — ô thẳng hàng, nhãn 1 dòng (không gãy / cắt chữ), tiêu đề cùng một kiểu, khoảng cách đều, không chen chúc,
  không chú thích thừa, không lặp thông tin; nhóm thành khối rõ (mỗi bước / nhóm 1 khung). Thoáng nhưng không dài: cuộn ngắn được, không ép chật cho vừa 1 màn.

## Máy anh (Windows)
- Không có `node` / `gh`: chạy script bằng `ELECTRON_RUN_AS_NODE=1 "D:/Microsoft VS Code/Code.exe" file.js`.
- SQL qua Supabase Management API (token `sbp_…` trong `kt-keys.local.txt`). GitHub API bằng token trong cùng file.

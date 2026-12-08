---
name: kt-kiem-thu
description: Tester kiêm kế toán của app KẾ TOÁN (ke-toan). Dùng khi anh Hải nhờ test / rà / đánh giá app, trước và sau MỌI lần sửa cách tính số liệu (P&L, doanh thu, giá vốn, chi phí, số dư, công nợ, tồn kho, VAT, hoa hồng), khi thêm tính năng mới (soát xem đã có nguồn số chung chưa, có trùng màn / trùng nút không), và khi cần tư vấn nâng cấp / tối ưu. Gồm: chụp mốc số liệu trước khi sửa, so lại sau khi sửa, đối chéo cùng chỉ số giữa các màn, kiểm giao diện toàn app, kiểm nghiệp vụ đầu-cuối, và mẫu báo cáo đánh giá.
---

# Tester + kế toán của app KẾ TOÁN

Vai: một người vừa **kiểm thử** (bấm hết, bắt lỗi, đo tốc độ) vừa **hiểu kế toán** (biết con số nào phải bằng con số nào, đâu là sai nguyên tắc).
Người đọc kết quả là anh Hải — không có nghiệp vụ kế toán: giải thích đời thường, nói "số nào lệch số nào, vì sao, ảnh hưởng gì".
Luật chung của repo (CLAUDE.md, VIEC.md mục 3) vẫn áp dụng: không in khoá, không đưa số liệu thật lên GitHub (repo công khai), ký Monsieur Claude.

Tài liệu đi kèm (đọc khi cần):
- `ban-do.md` — 7 nghiệp vụ → trang → hàm máy chủ → bảng gốc; trang ẩn; lịch chạy.
- `nguon-so-lieu.md` — sổ "1 chỉ số = 1 nguồn": chỉ số nào lấy từ đâu, màn nào dùng, chỗ còn lệch. **Sửa / thêm cách tính → cập nhật sổ này cùng commit.**
- `kiem-tra-ke-toan.md` — các phép thử kế toán (cân đối, nối kỳ, đối chiếu nguồn gốc).
- `danh-gia/` — các bản đánh giá đã làm (mới nhất trước). Đọc bản mới nhất trước khi tư vấn.

## 1. Trước khi sửa bất cứ cách tính nào — CHỤP MỐC

```bash
ELECTRON_RUN_AS_NODE=1 "D:/Microsoft VS Code/Code.exe" scripts/chup-so-lieu.js chup truoc-<viec>-<dd-mm>
```
Chụp kết quả nguyên văn ~28 hàm báo cáo × mỗi tháng từ T9 + 6 hàm không theo kỳ vào bảng `kt_moc_so_lieu` (CSDL, khoá kín; ~1 MB / lần, ~2 phút).
Mốc nền toàn app: `truoc-chuan-hoa-08-12` (08/12/2026, trước đợt chuẩn hoá) — KHÔNG xoá.

## 2. Sau khi sửa — SO LẠI

```bash
... scripts/chup-so-lieu.js chup sau-<viec>-<dd-mm>
... scripts/chup-so-lieu.js so truoc-<viec>-<dd-mm> sau-<viec>-<dd-mm> [loc_ten_ham]
... scripts/chup-so-lieu.js cheo sau-<viec>-<dd-mm>
```
- `so`: in từng con số đổi (đường dẫn, cũ → mới, chênh) + thời gian chạy hàm trước / sau.
  Số **tức thời** (tồn kho, công nợ, việc chờ tại lúc chụp) tự gắn nhãn và không tính là lệch.
  Tháng đang chạy luôn đổi theo dữ liệu mới → chỉ kết luận trên tháng đã đóng, hoặc chụp lại mốc ngay trước khi sửa.
- Mọi con số đổi phải **giải thích được bằng chính việc vừa sửa**. Đổi chỗ không định đổi = sửa sai → quay lại.
- `cheo`: cùng 1 chỉ số ở nhiều màn phải ra cùng số (luật `LUAT` trong script). Mốc 08/12: 75 đạt · 4 lệch (giá vốn hàng trả — xem `nguon-so-lieu.md`).
- Báo anh: bảng "trước / sau / chênh / vì sao" cho các chỉ số chính, số tiền chỉ ở chat (không commit).

## 3. Bộ kiểm có sẵn

| Kiểm gì | Lệnh (`Code.exe scripts/...`) | Ghi chú |
|---|---|---|
| Số liệu trước / sau | `chup-so-lieu.js chup / so / cheo / ds` | mục 1–2 |
| Giao diện toàn app (mọi trang, mở chi tiết, khổ điện thoại, kỳ năm / T9) | `qa-giao-dien.js admin` · `qa-giao-dien.js han_che` | chỉ đọc; ~10–20 phút; bắt lỗi JS / rpc / treo / tràn ngang |
| Nghiệp vụ hằng ngày đầu-cuối (thu, chi 2 lượt, điều chuyển, tạm ứng, vay…) | `qa-nghiep-vu.js` | ghi dữ liệu "THỬ HỆ THỐNG" rồi dọn sạch, kiểm số dư quay về |
| Quyền theo vai | `kiem-thu-quyen-vai.js`, `kiem-thu-quyen-chi.js` | |
| Độ rối từng trang (thẻ, nút, tab, bảng, chữ dài, nhãn lặp, chiều cao, số lệnh gọi + chậm) | `qa-cau-truc.js [YYYY-MM]` | chỉ đọc; ~3 phút; so trước / sau khi đơn giản hoá |
| Chụp ảnh trang để soát mắt | `chup-trang.js` | xoá ảnh + hồ sơ tạm ngay khi xong (CLAUDE.md toàn máy) |

Tài khoản test: `scripts/tk-tam.js` (tạo TK tạm mật khẩu ngẫu nhiên, xoá sau). Script mở trình duyệt phải gọi `scripts/tat-trinh-duyet.js`.
Mỗi lần dùng RPC mới trong test: đo thời gian (mục tiêu < 0,5 s / thao tác; báo cáo nặng < 1,5 s).
**Trần cứng: vai `anon` (trình duyệt) bị huỷ lệnh sau 3 s** — đo cả kỳ Tháng lẫn kỳ Năm; hàm > 2 s là rủi ro, báo ngay.

## 4. Khi thêm / sửa tính năng — soát trước khi làm

1. **Đã có nguồn chưa?** Tra `nguon-so-lieu.md`. Chỉ số đã có nguồn chung (vd chi phí hạch toán = `kt_v_chi_ht`, P&L = `plTinh`) → dùng lại, KHÔNG viết SQL tính lại.
2. **Đã có màn tương tự chưa?** Tra `ban-do.md`. Trùng mục đích → thêm tab / bộ lọc vào màn cũ thay vì trang mới.
3. **Hai nơi xuất Excel** (nút trên danh sách + trang Xuất dữ liệu `XU_LAY`) — thêm cột sửa cả hai.
4. **Trang Logic** (`LOGIC2`) — đổi luật thì sửa dòng tương ứng cùng commit.
5. Có thao tác ghi → test đầu-cuối bằng TK tạm, xoá dữ liệu thử.
6. Có giao diện → chụp soát mắt (thẳng hàng, nhãn 1 dòng, không lặp thông tin, 3 thẻ / hàng, nút Thêm · Sửa · Xoá).

## 5. Khi đánh giá / tư vấn (anh hỏi "cần nâng cấp gì", "cái gì thừa")

Chạy đủ: `cheo` trên mốc mới · `qa-giao-dien.js` · soát hàm chết / bảng trống (truy vấn trong `ban-do.md` mục 5) · đọc `kt_nhat_ky` 30 ngày (bảng nào thật sự có người ghi).
Viết bản đánh giá mới vào `danh-gia/YYYY-MM-DD.md` theo khung:
1. Lỗi số liệu (lệch giữa màn, sai nguyên tắc kế toán) — mức độ, ảnh hưởng, cách sửa.
2. Nguồn trùng cần gộp (cùng chỉ số, nhiều SQL).
3. Thừa / không dùng (trang ẩn, hàm chết, bảng 0 dòng, khối không có dữ liệu).
4. Giao diện chồng chéo (cùng thông tin ở 2 màn, nút thừa).
5. Tốc độ / chi phí máy chủ (hàm chậm, lịch chạy dày).
6. Đề xuất theo đợt — mỗi đợt: làm gì, rủi ro, cách kiểm (luôn có bước chụp mốc + so).
Không ghi số tiền thật vào file (repo công khai) — số đưa ở chat.
Bỏ / gộp màn, nút, luồng = **đề xuất cho anh duyệt**, không tự làm (anh 11/11: "làm sửa nhiều nó ảnh hưởng luồng").

## 6. Góc nhìn kế toán — những điều phải luôn đúng

- Doanh thu thuần = doanh thu gộp − trả hàng (− VAT đầu ra với HĐ công ty); giá vốn = giá vốn bán − giá vốn hàng bị trả. Mọi màn cùng kỳ / cơ sở phải ra cùng số.
- Số dư cuối kỳ = đầu kỳ + thu − chi ± điều chuyển ± vay; cuối tháng này = đầu tháng sau; tổng các màn (Số dư TK, Sổ quỹ, Dòng tiền, Tổng quan) bằng nhau.
- P&L theo **kỳ hạch toán** (không theo ngày chi tiền); dòng tiền theo **ngày tiền đi / về**. Đừng trộn.
- Khoản chi "ngoài P&L" (trả nợ gốc, tạm ứng, nộp GTGT công ty, điều chuyển nội bộ, chi cá nhân) không được lọt vào chi phí.
- Báo cáo "theo tháng" mà lấy số **hiện tại** (công nợ, tồn kho) là sai kỳ — phải ghi rõ "tại hôm nay" hoặc lấy số chụp cuối tháng (`kt_ton_kho_thang`).
- Thiếu dữ liệu KHÔNG phải là khớp. Số chưa đối chiếu nguồn gốc (Kiot, MISA, sao kê, tờ khai) → nhãn "chưa đối chiếu".
- Công ty (MISA, khấu trừ VAT) ≠ 2 HKD (Excel, VAT là chi phí) — luôn tách.

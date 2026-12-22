# Bản đồ app KẾ TOÁN (soát 08/12/2026 — Monsieur Claude)

Quy mô: `index.html` 1 file ~1,9 MB / 11.000 dòng · 70 khoá trang (`PAGES`) · 452 hàm `kt_` · 116 bảng · 4 view · 37 lịch pg_cron `kt-` · 10 Edge Function · 347 file `supabase-schema-*.sql` (3,6 MB) ở thư mục gốc · 22 script `kiem-thu-*.js`.
Cập nhật bản đồ khi thêm / bỏ trang. Số liệu đếm lại bằng truy vấn ở mục 5.

## 1. Menu (7 nghiệp vụ → trang)  ·  `PAGES` dòng ~1885 index.html

| Nghiệp vụ | Trang (khoá) | Nguồn chính |
|---|---|---|
| Tổng quan | Tổng quan (`tong_quan`) | `plTinh` (KQKD) + `kt_bao_cao` ×3 + `kt_bc_ban_hang` ×2 + `kt_chi_phi_ht` ×2 + `kt_bc_hang` + `kt_tq_bo_sung` + `kt_tq_don` + `kt_cong_no_dt` + `kt_ds_vay` (≈14 lệnh gọi / lần mở) |
| | Đối soát lỗi (`doi_soat`) | `kt_doi_soat` |
| Thu chi & Ngân quỹ | Phiếu chi & duyệt (`chi`) · Phiếu thu (`thu`) · Điều chuyển (`dieu_chuyen`) · Sổ quỹ & số dư (`dong_tien`) · Tạm ứng (`tam_ung`) · Vay (`vay`) · Lịch thanh toán (`sap_tra`, 2 tab) | `kt_ds`, `kt_luu_*`, `kt_dong_tien`, `kt_so_du_tk`, `kt_ds_vay`, `kt_lich_tt_*` |
| Khách hàng & NCC | Công nợ KH (`no_kh`) · Đơn đặt hàng (`dx_kd`) · NCC nội địa / nước ngoài (`ncc_noi`, `ncc_ngoai`) · PO nội địa / NK (`po_nd`, `po_nk`) · Báo giá NCC ×2 (`bg_nd`, `bg_nn`) · Hồ sơ nhập khẩu (`lo_nk`) · Vận chuyển & Logistics (`vc_lg`) · Thanh toán trung gian (`tt_nn`) · Đối chiếu giá nhập (`gia_nd`) · Định giá bán (`dinh_gia`) | `kt_cong_no_dt`, `kt_po_*`, `kt_bg_*`, `kt_lo_nk_*`, `kt_vc_*`, `kt_tt_nn_*`, `kt_gia_*` |
| Kinh doanh & Kho nội bộ | (đã bỏ khỏi menu 14/10 — 4 trang ẩn, xem mục 2) | |
| Hoá đơn & Thuế | Tổng quan thuế · HĐ đầu vào · HĐ đầu ra · Xử lý HĐ · Kho sổ thuế · Tồn kho và lập HĐ · Sổ VAT công ty · Đối chiếu sao kê · Đối chiếu vận chuyển · Đối chiếu & công việc thuế | `kt_thue_*`, `kt_hkd_*`, `kt_so_vat`, `kt_sao_ke_*`, `kt_dc_vc`, `kt_bc_thue` |
| Báo cáo quản trị & Chốt kỳ | 1 P&L · 2 Dòng tiền · 3 Hiệu suất đơn · 4 Dòng tiền dự kiến · 5 Chi phí & ngân sách · 6 Hàng tồn · 7 Vay · 8 Hiệu quả cơ sở · 9 Hoa hồng · Khoá kỳ | `plTinh` (1, 8, Tổng quan) · `kt_bc_lctt` · `kt_bc_qt(p_loai)` · `kt_bc_hoa_hong_dl` + `hhTinh` (JS) |
| Danh mục & Hệ thống | Tài khoản · Cơ sở / bộ phận · Loại thu / chi · Hạn dịch vụ · Xuất dữ liệu · Phân quyền · Log hệ thống (5 tab) · Log so khớp · Cần giải đáp · Logic | `kt_danh_muc`, `kt_luu_danh_muc`, `XU_LAY` (Xuất) |

Ngoài menu: form công khai `#de-nghi` (đề nghị thanh toán / đề xuất mua, không cần TK) — luôn đồng bộ với form phiếu chi.

## 2. Trang ẩn (nv:null) — vẫn mở được qua link cũ

| Khoá | Tên | Tình trạng |
|---|---|---|
| `cong_no` | Công nợ (sheet cũ) | ẩn từ 08/10; bảng `kt_cong_no` 121 dòng cũ; mã trang đã bỏ 22/12 |
| `ban_hang`, `khach_hang`, `ncc`, `hang_hoa` | Kinh doanh (Kiot) | ẩn từ 14/10; hàm `kt_bc_ban_hang`, `kt_bc_hang` vẫn dùng ở Tổng quan |
| `pl_thuc_thu` | P&L thực thu / thực chi (cũ) | thay bằng P&L mới; mã trang đã bỏ 22/12, hàm `kt_bc_pl` chỉ script dùng |
| `tai_san` | Tài sản & khấu hao | `kt_tai_san` 0 dòng; mã trang đã bỏ 22/12 |
| `dx_bs` | Bổ sung cửa hàng | 0 đề xuất |
| `no_ncc` | Phải trả NCC | mở qua tab công nợ |
| `vc_nd`, `po`, `bao_gia`, `lich_tt`, `ho_so_ncc` | chuyển hướng link cũ | giữ (rẻ) |
| `cd_doi_mk` | Đổi mật khẩu | ở menu tài khoản |

## 3. Lịch chạy pg_cron (37) — giờ UTC

Kéo Kiot 15 phút (`kt-kiot`) · nộp két 15 phút · cảnh báo Kiot hằng giờ · NCC tự gắn hằng giờ · nguồn đơn hằng giờ · soát lịch 30 phút ·
phân loại mục con 4 giờ · sao kê mới 2 giờ · thu HĐ: 6 lượt đêm (`kt-kiot-thu-hd-1..6`) + 15 lượt sáng (`-ngay`) · sổ quỹ tháng 8 lượt ·
đêm: đối chiếu Kiot ×2, tồn kho, hàng đêm, lưu lượng, meInvoice ×2 (+ trưa ×2), HĐ PDF ×2 (+ chiều), hoa hồng chốt đặt, khách nguồn, phân bổ, so DT 2 app, so HH, hạn dịch vụ, nhắc việc, nhắc lịch TT · kiểm hệ thống ngày 15 + cuối tháng.
Lệnh soát (KHÔNG in cột `command` — có khoá): `select jobname, schedule, active from cron.job where jobname like 'kt-%'`.

## 4. Edge Function (10)
`kt-kiot` (kéo Kiot) · `kt-meinvoice`, `kt-meinvoice-bot`, `kt-meinvoice-nhap` (MISA) · `kt-chung-tu` (ảnh chứng từ) · `kt-sao-ke` · `kt-hoa-hong-ma`, `kt-so-hh` (hoa hồng — dùng lại code `hhTinh` của trang) · `kt-luu-luong` · `kt-mst`.

## 5. Truy vấn soát nhanh (chạy bằng `scripts/sql.js -e`)

```sql
-- bảng ít / không dùng: số dòng + lần ghi cuối của người dùng (không tính "Hệ thống")
select bang, count(*) filter (where luc > now() - interval '30 days') n30, max(luc)::date moi
from kt_nhat_ky where nguoi <> 'Hệ thống' and hanh_dong not in ('dang_nhap','dang_xuat') group by 1 order by 2 desc;
-- hàm theo dung lượng (hàm lớn = nhiều logic chép)
select proname, length(prosrc) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where nspname = 'public' and proname like 'kt\_%' order by 2 desc limit 30;
```
Hàm không nơi nào gọi (web / Edge / cron / trigger / hàm khác / view): tải định nghĩa hàm + quét index.html, supabase/functions, cron, trigger
(cách làm: phiên 08/12 — tải `pg_get_functiondef` ra thư mục tạm, so tên bằng regex `(^|[^a-z0-9_])ten(?![a-z0-9_])`).
08/12 có 16 hàm: kt_ung_vien_hd_vao, kt_loai_no, kt_luu_loai_no, kt_hd_pdf_bu, kt_nap_dcf, kt_ds_nap_thue, kt_chat_xoa, kt_ds_chung_tu_ky,
kt_hkd_chi_nhanh, kt_chua_kiot, kt_luu_thu_muc, kt_luu_nhan_su, kt_hh_doi_chieu, kt_kiem_sao_luu, kt_dm_de_xuat, kt_kd_kiot.
22/12: bỏ 70 khối JS không ai gọi trong index.html (dò bằng cây cú pháp: `scripts/tim-ma-chet.js`). Hàm máy chủ mất nơi gọi theo: kt_sb_an, kt_chi_tu_tru,
kt_danh_dau_tu_tru, kt_xac_nhan_loai, kt_ghep_chi_kiot, kt_tao_chi_tu_kiot, kt_po_chi_tim, kt_ds_tai_san — còn để trên máy chủ, chưa xoá.

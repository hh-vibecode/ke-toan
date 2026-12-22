# Sổ "1 chỉ số = 1 nguồn" (lập 08/12/2026 — Monsieur Claude)

Mỗi chỉ số: nguồn CHUẨN (nơi duy nhất được tính), màn nào đang dùng, chỗ còn tính riêng (cần gộp).
Kiểm bằng `scripts/chup-so-lieu.js cheo <mốc>`. Sửa cách tính một chỉ số → sửa ở nguồn chuẩn + cập nhật dòng ở đây cùng commit.

| Chỉ số | Nguồn chuẩn | Dùng ở | Còn tính riêng (nợ gộp) | Đối chéo 08/12 |
|---|---|---|---|---|
| P&L (DT thuần, giá vốn, chi phí, lợi nhuận) theo tháng / cơ sở | JS `plTinh()` ← `kt_bc_pl2` + `kt_pl_dinh_ky_thang` + `kt_vat_599` + `kt_pnl_t18` (T1–T8) | P&L, Tổng quan (mọi khối KQKD + ô "Doanh thu thực tế" từ 08/12), Hiệu quả cơ sở | `kt_bc_pl` (trang P&L cũ đã chuyển hướng 08/12, hàm còn) | khớp |
| Doanh thu gộp / trả hàng theo cơ sở | SQL đọc `kt_kiot_hoa_don` (trạng thái 1, 3) + `kt_kiot_tra_hang` theo ngày VN | — | **~50 hàm tự viết lại câu lọc này** (kt_bc_pl2, kt_bc_ban_hang, kt_bc_qt, kt_dt_thang_cs, kt_pl_dt_nhom, kt_tq_*, kt_drill, kt_bc_hoa_hong_dl…) — chưa có view chung | khớp ở 5 hàm đã đối chéo |
| Giá vốn hàng bị trả | `kt_tra_gv(tu, den)` (08/12): HĐ gốc có tiền → tỷ lệ giá vốn HĐ gốc · không có → SL × giá vốn SP tại chi nhánh · vẫn không → tỷ lệ bình quân THÁNG của phiếu trả | P&L, Bán hàng, Hiệu quả cơ sở, Tổng quan | — | khớp (79 / 79) |
| Doanh thu thuần chia lương | `kt_dt_thang_cs` | Chia lương | đọc lại hoá đơn riêng | khớp |
| Chi phí hạch toán (theo kỳ hạch toán, đã tách VAT công ty từ T9, ads từ T9: số chốt app MKT, tháng chưa chốt lấy thẳng `mkt_spend` — 22/12) | view `kt_v_chi_ht` | P&L, Tổng quan, Hiệu quả cơ sở, ngân sách, drill, Sổ VAT, khoản định kỳ | `kt_bc_pl` (chỉ script dùng), `kt_ds_dcp_pnl` (so khớp T1–T8) đọc thẳng `kt_chi`. `kt_bao_cao` đã bỏ phần chi phí 22/12 | khớp (3 hàm) |
| Số dư tài khoản / dòng tiền / thu – chi trong kỳ (kieu 'thu' / 'chi', vay + điều chuyển tách riêng) | view `kt_v_bien_dong` | Số dư TK, Sổ quỹ, Dòng tiền, Tổng quan (ô Dòng tiền từ 22/12), Đối soát, sao kê | `kt_so_quy_ngay`, `kt_doi_soat_gd` đọc thẳng thu / chi / điều chuyển | khớp (4 hàm + nối kỳ) |
| Công nợ khách / NCC | `kt_cong_no_dt` (số Kiot + tuổi nợ FIFO) | Công nợ, Tổng quan | `kt_bc_khach`, `kt_bc_ncc`, `kt_bc_qt:du_kien` cộng thẳng cột số nợ Kiot (cùng cột gốc với `kt_cong_no_dt`) | chưa có luật |
| Tồn kho | Kiot hiện tại `kt_kiot_hang`; chụp cuối ngày / tháng `kt_ton_kho_ngay` / `kt_ton_kho_thang` | Tổng quan, Hàng tồn | báo cáo theo tháng đang lấy tồn **hôm nay**, không lấy bản chụp cuối tháng | — |
| VAT đầu ra / đầu vào công ty | `kt_so_vat` (HĐ bị thay thế: `kt_thue_hd_bi_thay` — XML HĐ thay thế; tờ khai đã nộp: `kt_gtgt_to_khai`) (+ VAT nhập tay: `kt_chi.tien_vat`, `kt_thu.tien_vat` khi phiếu thu chưa gắn HĐ — 22/12) | Sổ VAT (bảng quý + tab Tờ khai đã nộp), khung Tách VAT trên phiếu | `kt_vat_599` (trừ VAT trong P&L, cùng luật HĐ bị thay thế; HĐ chưa gắn phiếu thu → BP Sales Sỉ, 22/12), `kt_chi_vat_tl` | đầu ra Q1–Q3 đối chiếu tờ khai 16/12: khớp (trừ nhà hàng Q1, HĐ khai lệch kỳ); đầu vào thiếu VAT nhập khẩu Q1–Q3 |
| Hoa hồng | `kt_bc_hoa_hong_dl` (dữ liệu) + JS `hhTinh` (tính) — Edge `kt-so-hh`, `kt-hoa-hong-ma` dùng lại `hhTinh` | Hoa hồng, tra cứu mã, so 2 app | `kt_bc_hoa_hong_quy`, `kt_bc_hoa_hong` (bọc) | — |
| Doanh thu so 2 app | `kt_so_dt_2app_gui` (ghi `so_dt_2app`, ben='kt') | lịch `kt-so-dt-2app` | đọc hoá đơn riêng | chưa có luật |

## Việc gộp đề xuất (thứ tự)
1. View `kt_v_doanh_thu` (từng HĐ / phiếu trả: ngày VN, chi nhánh, tiền, giá vốn, giá vốn trả theo 1 luật) → các hàm báo cáo đọc view này.
2. Luật giá vốn hàng trả thống nhất (kế toán chọn) → sửa 1 chỗ trong view.
3. XONG 22/12 (VIEC 515): `kt_bao_cao` chỉ còn số dư, thu / chi trong kỳ, đếm việc, phải trả; luật `cheo` mới Thu / Chi trong kỳ.
4. Công nợ: các báo cáo đọc `kt_cong_no_dt` thay vì tự cộng.

-- 21/12/2026 — Monsieur Claude. Kế toán: "Yi Hang đã trả hết qua trung gian, PO sửa tăng thêm hàng, bấm thanh toán trung gian
-- bổ sung thì hệ thống không thấy ghi nhận khoản thêm, công nợ NCC khó hiểu".
-- Gốc: PO nhập khẩu lưu tiền tệ VND nhưng đơn giá là CNY → phải trả tính bằng đồng, phần trả CNY quy ra đồng → PO "còn 0", NCC "trả thừa" ảo.
-- Sửa 3 PO nhập khẩu cùng lỗi (đơn giá CNY, đã / sẽ trả bằng CNY; không gắn lô hàng nào, không có khoản kt_tt_khoan):
--   85 PO-1126-TBDT  (Yi Hang)   VND → CNY, tỷ giá 4.000 (tỷ giá lần chuyển PCTG000013)
--   33 PO-1126-TBDC01 (Mr Chen)  VND → CNY, tỷ giá 4.000 (như PO-1126-TBDC02 / 03 cùng đợt) — đã báo kế toán 12/12 (VIEC 490), chưa sửa
--   94 PO-1026-TSF  (Tượng cổ)   VND → CNY, tỷ giá 4.000 (như PO-1026-TBDC cùng ngày); 2 dòng chi phí vận chuyển vẫn là đồng (te mặc định VND)
-- Giá trị cũ: cả 3 tien_te='VND', ty_gia null.
update kt_po set tien_te='CNY', ty_gia=4000, sua_boi='Hệ thống', sua_luc=now()
 where id in (85,33,94) and tien_te='VND' and loai='nhap_khau';

-- 08/12/2026 kế toán: "các phiếu chi đang ở trạng thái chờ chi tiền từ tháng 8 trở về đầu năm 2026, cho clear hết đi, vì tất cả là chi rồi,
-- nhưng vì hệ thống không nhận diện được tk chi nên vẫn đang treo". 15 phiếu (ngày đề nghị ≤ 31/08) → Đã chi.
-- Thiếu tài khoản → TK "Chi trước 01/09 — chưa rõ tài khoản" (ngừng dùng, mốc tồn đầu 01/09 → không đổi số dư nào); thiếu loại → OPEX - Khác.
-- Ngày chi = ngày sử dụng / đề nghị (đều trước 01/09). P&L T1–T8 theo file nên không đổi. Nhật ký "Hệ thống". — Monsieur Claude
with tk as (insert into kt_tai_khoan (ten, loai, ton_dau, ngay_ton_dau, hoat_dong, thu_tu)
            select 'Chi trước 01/09 — chưa rõ tài khoản', 'khac', 0, '2026-09-01', false, 99
             where not exists (select 1 from kt_tai_khoan where ten = 'Chi trước 01/09 — chưa rõ tài khoản') returning id),
     tkid as (select id from tk union all select id from kt_tai_khoan where ten = 'Chi trước 01/09 — chưa rõ tài khoản'),
     x as (update kt_chi c set trang_thai = 'da_tt', ngay_tt = coalesce(c.ngay_tt, c.ngay_su_dung, c.ngay_de_nghi),
                  tai_khoan_id = coalesce(c.tai_khoan_id, (select id from tkid limit 1)), loai_id = coalesce(c.loai_id, 11),
                  sua_boi = 'Hệ thống', sua_luc = now()
            where not c.da_xoa and c.trang_thai = 'cho_tt' and c.ngay_de_nghi <= '2026-08-31'
        returning c.id, c.so_tien, c.ngay_tt, c.tai_khoan_id, c.loai_id),
     n as (insert into kt_nhat_ky (luc, nguoi, bang, dong_id, hanh_dong, du_lieu)
           select now(), 'Hệ thống', 'kt_chi', id, 'sua', jsonb_build_object('ly_do', 'Kế toán 08/12: phiếu T1–T8 chờ chi tiền đã chi thật → Đã chi', 'trang_thai', 'cho_tt → da_tt', 'tai_khoan_id', tai_khoan_id, 'loai_id', loai_id) from x returning 1)
select count(*) n, round(sum(so_tien)) tien, max(ngay_tt) ngay_cuoi, (select count(*) from n) nhat_ky from x;

-- 02/12/2026 kế toán: "thanh toán trung gian ko chọn được đơn vị trung gian đang có sẵn".
-- Nguyên nhân: 2 bên trung gian đang dùng chỉ là chữ gõ tay (kt_tt_nn.ben_nhan), chưa có hồ sơ kt_ncc loai 'trung_gian' (0 hồ sơ) → ô chọn trống.
-- Làm: tạo hồ sơ trung gian cho mỗi tên bên nhận chưa liên kết + nối các lần chuyển cũ (tg_ncc_id). Chạy lại không tạo trùng. — Monsieur Claude
with ten as (select distinct trim(ben_nhan) t from kt_tt_nn where tg_ncc_id is null and nullif(trim(ben_nhan),'') is not null),
moi as (insert into kt_ncc (ten, loai, them, stk, tao_boi)
  select t, 'trung_gian', '{}', '{}', 'Hệ thống' from ten
  where not exists (select 1 from kt_ncc n where n.loai='trung_gian' and not n.da_xoa and lower(trim(n.ten))=lower(t)) returning id)
select count(*) from moi;
update kt_ncc set ma = 'NCCA' || lpad(id::text, 4, '0') where ma is null and loai='trung_gian';
update kt_tt_nn t set tg_ncc_id = n.id from kt_ncc n
 where t.tg_ncc_id is null and n.loai='trung_gian' and not n.da_xoa and lower(trim(n.ten))=lower(trim(t.ben_nhan));

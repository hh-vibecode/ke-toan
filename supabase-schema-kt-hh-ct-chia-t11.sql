-- 02/12/2026 anh: "hoa hồng Chánh Tâm chia lại 45% quản lý - 45% cho Ngọc Diệp và 10% cho Vân Ngọc, áp dụng luôn từ tháng 11".
-- Quỹ cửa hàng Chánh Tâm từ 2026-11: Quản lý 45% · phần nhân viên 55% chia cố định Đinh Thị Ngọc Diệp 45% · Trịnh Lê Vân Ngọc 10% (không theo ngày công).
-- Tháng trước 11 giữ 40% quản lý · 60% nhân viên theo ngày công. Chỉ đổi khoá cua_hang.CT.tl / nv_tl, các khoá khác giữ nguyên. Monsieur Claude
update kt_cai_dat set gia_tri = (
  jsonb_set(jsonb_set(gia_tri::jsonb,
    '{cua_hang,CT,tl}', '{"tu":"2026-11","ql":0.45,"gs":0,"nv":0.55}'::jsonb),
    '{cua_hang,CT,nv_tl}', '{"tu":"2026-11","ds":{"Đinh Thị Ngọc Diệp":0.45,"Trịnh Lê Vân Ngọc":0.1},"nguon":"tỷ lệ cố định từ T11/2026"}'::jsonb)
)::text
where khoa = 'hh_cau_hinh';

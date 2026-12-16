-- 16/12/2026 đối chiếu tờ khai GTGT Q1–Q3 (3 file anh để Desktop): đầu ra app Q1 / Q2 lớn hơn tờ khai vì vẫn cộng HĐ GỐC đã bị THAY THẾ.
-- HĐ kéo trước 26/11 (tháng 1–7) không có trường MISA OrgInvNo và chưa từng tải XML → kt_thue_hd_bi_thay() (VIEC 499) không thấy.
-- Đọc XML 44 HĐ (ghi chú 'Điều chỉnh / thay thế HĐ …' từ 01–09/2026): 6 HĐ thay thế (TCHDon = 1) · 34 HĐ điều chỉnh (TCHDon = 2).
-- Lưu tc_hd + HĐ gốc theo XML (goc_kh, goc_so) vào kt_thue_hd_xml; kt_thue_hd_bi_thay() lấy HĐ gốc theo XML khi không có trường MISA.
-- Ảnh hưởng: chỉ Sổ VAT (HĐ gốc đều trước 09/2026: kt_vat_599 tính từ 09/2026, trừ tồn sổ thuế sau ngày chốt 31/10 → không đổi). — Monsieur Claude

alter table public.kt_thue_hd_xml add column if not exists goc_kh text, add column if not exists goc_so text;   -- HĐ liên quan trong XML (TTHDLQuan)

insert into kt_thue_hd_xml (hd_ma, luc, tc_hd, goc_kh, goc_so)
select r.ma_ngoai, now(), v.tc, v.goc_kh, v.goc_so
  from (values
  ('1C26THT', '00000009', 2, '1C26THT', '00000006'),
  ('1C26THT', '00000010', 1, '1C26THT', '00000008'),
  ('1C26THT', '00000028', 1, '1C26THT', '00000015'),
  ('1C26THT', '00000029', 2, '1C25THT', '00000005'),
  ('1C26THT', '00000032', 1, '1C26THT', '00000027'),
  ('1C26THT', '00000037', 2, '1C26THT', '00000002'),
  ('1C26THT', '00000064', 1, '1C26THT', '00000028'),
  ('1C26THT', '00000085', 2, '1C26THT', '00000051'),
  ('1C26THT', '00000098', 1, '1C26THT', '00000094'),
  ('1C26TTV', '00000007', 2, '1C26TTV', '00000001'),
  ('1C26TTV', '00000016', 2, '1C26TTV', '00000013'),
  ('1C26TCK', '00000001', 1, '1C26THT', '00000151'),
  ('1C26TTV', '00000029', 2, '1C26TTV', '00000012'),
  ('1C26THT', '00000161', 2, '1C25THT', '00000005'),
  ('1C26THT', '00000162', 2, '1C26THT', '00000014'),
  ('1C26THT', '00000163', 2, '1C26THT', '00000020'),
  ('1C26THT', '00000164', 2, '1C26THT', '00000033'),
  ('1C26THT', '00000165', 2, '1C26THT', '00000042'),
  ('1C26THT', '00000166', 2, '1C26THT', '00000056'),
  ('1C26THT', '00000167', 2, '1C26THT', '00000101'),
  ('1C26TTV', '00000030', 2, '1C26TTV', '00000001'),
  ('1C26THT', '00000179', 2, '1C26THT', '00000102'),
  ('1C26THT', '00000180', 2, '1C26THT', '00000104'),
  ('1C26THT', '00000181', 2, '1C26THT', '00000113'),
  ('1C26THT', '00000182', 2, '1C26THT', '00000124'),
  ('1C26THT', '00000183', 2, '1C26THT', '00000128'),
  ('1C26THT', '00000184', 2, '1C26THT', '00000139'),
  ('1C26THT', '00000185', 2, '1C26THT', '00000003'),
  ('1C26THT', '00000186', 2, '1C26THT', '00000004'),
  ('1C26THT', '00000187', 2, '1C26THT', '00000012'),
  ('1C26THT', '00000188', 2, '1C26THT', '00000019'),
  ('1C26THT', '00000189', 2, '1C26THT', '00000020'),
  ('1C26THT', '00000190', 2, '1C26THT', '00000022'),
  ('1C26THT', '00000191', 2, '1C26THT', '00000051'),
  ('1C26THT', '00000192', 2, '1C26THT', '00000066'),
  ('1C26THT', '00000193', 2, '1C26THT', '00000068'),
  ('1C26THT', '00000194', 2, '1C26THT', '00000070'),
  ('1C26THT', '00000195', 2, '1C26THT', '00000058'),
  ('1C26THT', '00000196', 2, '1C26THT', '00000075'),
  ('1C26TYY', '00000001', 2, '1C26TTV', '00000024')
  ) v(kh, so, tc, goc_kh, goc_so)
  join kt_thue_hd r on r.hkd = 'CTY' and r.chieu = 'ra' and r.ky_hieu = v.kh and r.so_hd = v.so and coalesce(r.ma_ngoai, '') <> ''
on conflict (hd_ma) do update set tc_hd = excluded.tc_hd, goc_kh = excluded.goc_kh, goc_so = excluded.goc_so;

create or replace function public.kt_thue_hd_bi_thay() returns table (kh text, so text)
language sql stable security definer set search_path = public as $$
  select coalesce(x.goc_kh, coalesce(r.mau, '1') || (r.misa->>'OrgInvSeries')), coalesce(x.goc_so, lpad(r.misa->>'OrgInvNo', 8, '0'))
    from kt_thue_hd r join kt_thue_hd_xml x on x.hd_ma = r.ma_ngoai and x.tc_hd = 1
   where r.hkd = 'CTY' and r.chieu = 'ra' and (r.misa ? 'OrgInvNo' or x.goc_so is not null)
$$;
revoke execute on function public.kt_thue_hd_bi_thay() from public, anon, authenticated;

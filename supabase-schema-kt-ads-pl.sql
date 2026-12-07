-- 07/12/2026 — Chi phí quảng cáo: P&L theo số chốt tháng app MKT + VAT Meta vào Sổ VAT công ty (anh 07/12). VIEC 473. Monsieur Claude
-- ĐÃ CHẠY trên CSDL 07/12/2026 theo thứ tự: (1) kt_so_vat thêm 'ads'; (2) view + dừng khoản định kỳ ads + tách phiếu PC002329; (3) kt_pl_ct; (4) kt_drill.
-- Repo công khai: số tiền của phiếu thay bằng <SO_…>; bản đầy đủ đã chạy ở supabase-schema-kt-ads-pl.local.sql (máy anh, không commit).

CREATE OR REPLACE FUNCTION public.kt_so_vat(p_phien text, p_nam integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d0 date := make_date(p_nam, 1, 1); d1 date := make_date(p_nam, 12, 31);
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  return jsonb_build_object(
    -- đầu ra: HĐ công ty meInvoice (bỏ HĐ huỷ, HĐ đã bị thay thế — cùng luật P&L kt_vat_599)
    'ra', (select coalesce(jsonb_agg(jsonb_build_object('so', x.so_hd, 'kh', x.ky_hieu, 'ngay', x.ngay, 'mst', x.mst, 'ten', x.nguoi_mua,
              'tien', x.thanh_tien, 'vat', x.tien_thue) order by x.ngay, x.so_hd), '[]')
             from kt_thue_hd x where x.hkd = 'CTY' and x.chieu = 'ra' and x.nguon like 'meinvoice:%' and x.so_hd is not null and x.ngay between d0 and d1
              and coalesce((x.misa->>'EInvoiceStatus')::int, 1) <> 2
              and not (coalesce((x.misa->>'RefInvoiceStatus')::int, 0) = 3 and coalesce((x.misa->>'EInvoiceStatus')::int, 1) = 1)),
    -- đầu vào: HĐ MISA "Xử lý hoá đơn" theo NGÀY HOÁ ĐƠN + phiếu chi đã gắn
    'vao', (select coalesce(jsonb_agg(jsonb_build_object('ma', x.ma_ngoai, 'so', x.so_hd, 'kh', x.ky_hieu, 'ngay', x.ngay, 'mst', x.mst, 'ten', x.nguoi_mua,
              'tien', x.thanh_tien, 'vat', x.tien_thue, 'tong', x.tong,
              'pc', (select jsonb_agg(g.chi_id order by g.chi_id) from kt_chi_hd g join kt_chi c on c.id = g.chi_id and not c.da_xoa where g.hd_ma = x.ma_ngoai)) order by x.ngay, x.so_hd), '[]')
             from kt_thue_hd x where x.nguon like 'misabot:%' and x.ngay between d0 and d1),
    -- VAT nhập tay trên phiếu chi không gắn HĐ MISA (vd VAT hàng nhập khẩu theo tờ khai) — tính theo ngày phiếu
    'khac', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'nd', c.noi_dung, 'so_tien', c.so_tien, 'vat', c.tien_vat)
              order by coalesce(c.ngay_tt, c.ngay_de_nghi)), '[]')
             from kt_chi c where not c.da_xoa and c.trang_thai in ('cho_tt', 'da_tt') and coalesce(c.tien_vat, 0) > 0
              and not exists (select 1 from kt_chi_hd g where g.chi_id = c.id) and coalesce(c.ngay_tt, c.ngay_de_nghi) between d0 and d1),
    -- 07/12/2026 anh: "đẩy VAT vào sổ VAT" — VAT quảng cáo Meta theo biên lai (số chốt tháng app MKT, bảng mkt_ads_chot_thang — CHỈ ĐỌC, chỉ tháng trang_thai 'du'), theo tháng chi tiêu. — Monsieur Claude
    'ads', (select coalesce(jsonb_agg(jsonb_build_object('thang', a.thang, 'th', a.thuong_hieu, 'tk', a.ten_tai_khoan, 'nt', a.nen_tang, 'chi', a.chi_truoc_vat, 'vat', a.vat, 'tong', a.tong)
              order by a.thang, a.thuong_hieu), '[]')
             from mkt_ads_chot_thang a where a.trang_thai = 'du' and coalesce(a.vat, 0) <> 0 and a.thang like p_nam || '-%'),
    -- đã nộp: phiếu nộp thuế GTGT công ty (cả năm sau, để nộp quý 4 năm nay vào tháng 1 năm sau)
    'nop', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'nd', c.noi_dung, 'so_tien', c.so_tien, 'thang_ht', c.thang_ht, 'tt', c.trang_thai)
              order by coalesce(c.ngay_tt, c.ngay_de_nghi)), '[]')
             from kt_chi c where not c.da_xoa and c.trang_thai in ('cho_tt', 'da_tt') and kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id)
              and coalesce(c.ngay_tt, c.ngay_de_nghi) between d0 and d1 + 120),
    -- VAT đã tách khỏi chi phí P&L theo tháng hạch toán (để đối chiếu)
    'pl', (select coalesce(jsonb_agg(jsonb_build_object('thang', thang, 'vat', vat) order by thang), '[]') from (
             select h.thang, round(sum(h.vat)) vat from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id
              where l.nhom_bc = 'Chi vận hành & quản lí' and h.thang like p_nam || '-%' and h.vat <> 0 group by 1) y));
end $function$
;

-- 07/12/2026 — P&L chi phí quảng cáo theo số chốt tháng app MKT (anh: "đẩy ads chuẩn lên, gỡ ads ra khỏi khoản định kỳ, nó đè lên nhau"). VIEC 473. Monsieur Claude
-- ĐÃ CHẠY trên CSDL 07/12/2026.
-- 1) kt_v_chi_ht thêm nhánh ads (chi_id NULL) từ T11/2026 (T10 chờ app MKT ghi bù rồi mới chuyển, tránh trùng khoản định kỳ T10).
create or replace view kt_v_chi_ht as
SELECT chi_id,
    loai_id,
    thang,
    don_vi_id,
    tien * (1::numeric - tl) AS tien,
    tien * tl AS vat
   FROM ( SELECT c.id AS chi_id,
            COALESCE(c.loai_con_id, c.loai_id) AS loai_id,
            m.thang,
            (pb.value ->> 'don_vi_id'::text)::integer AS don_vi_id,
            COALESCE((pt.value ->> 'so_tien'::text)::numeric, c.so_tien) * COALESCE(((pb.value ->> 'so_tien'::text)::numeric) / NULLIF(c.so_tien, 0::numeric), 1::numeric) AS tien,
                CASE
                    WHEN m.thang >= '2026-09'::text THEN kt_chi_vat_tl(c.id, c.so_tien, c.tien_vat)
                    ELSE 0::numeric
                END AS tl
           FROM kt_chi c
             LEFT JOIN LATERAL jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(c.phan_bo_thang) = 'array'::text AND jsonb_array_length(c.phan_bo_thang) > 0 THEN c.phan_bo_thang
                    ELSE NULL::jsonb
                END) pt(value) ON true
             LEFT JOIN LATERAL jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(c.phan_bo) = 'array'::text AND jsonb_array_length(c.phan_bo) > 0 THEN c.phan_bo
                    ELSE NULL::jsonb
                END) pb(value) ON true
             CROSS JOIN LATERAL ( SELECT COALESCE(pt.value ->> 'thang'::text, c.thang_ht, to_char(COALESCE(c.ngay_su_dung, c.ngay_de_nghi, c.ngay_tt)::timestamp with time zone, 'YYYY-MM'::text)) AS thang) m
          WHERE NOT c.da_xoa AND (c.trang_thai = ANY (ARRAY['cho_tt'::text, 'da_tt'::text])) AND NOT c.la_tam_ung AND NOT c.khong_hach_toan AND c.loai_dn = 'thanh_toan'::text AND NOT kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id) AND NOT (c.chia_cp IS NOT NULL AND (( SELECT COALESCE(sum((g.value ->> 'so_tien'::text)::numeric), 0::numeric) AS "coalesce"
                   FROM jsonb_array_elements(c.chia_cp -> 'nhom'::text) g(value))) = c.so_tien)
        UNION ALL
         SELECT c.id,
            (g.value ->> 'loai_id'::text)::integer AS int4,
            m.thang,
            (x.value ->> 'don_vi_id'::text)::integer AS int4,
            (x.value ->> 'so_tien'::text)::numeric AS "numeric",
                CASE
                    WHEN m.thang >= '2026-09'::text THEN kt_chi_vat_tl(c.id, c.so_tien, c.tien_vat)
                    ELSE 0::numeric
                END AS "case"
           FROM kt_chi c
             CROSS JOIN LATERAL jsonb_array_elements(c.chia_cp -> 'nhom'::text) g(value)
             CROSS JOIN LATERAL jsonb_array_elements(g.value -> 'phan_bo'::text) x(value)
             CROSS JOIN LATERAL ( SELECT COALESCE(c.chia_cp ->> 'thang'::text, c.thang_ht) AS thang) m
          WHERE NOT c.da_xoa AND (c.trang_thai = ANY (ARRAY['cho_tt'::text, 'da_tt'::text])) AND NOT c.la_tam_ung AND NOT c.khong_hach_toan AND c.loai_dn = 'thanh_toan'::text AND NOT kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id) AND c.chia_cp IS NOT NULL AND (( SELECT COALESCE(sum((g2.value ->> 'so_tien'::text)::numeric), 0::numeric) AS "coalesce"
                   FROM jsonb_array_elements(c.chia_cp -> 'nhom'::text) g2(value))) = c.so_tien
        UNION ALL
         -- 07/12/2026 anh: "đẩy ads chuẩn lên, gỡ ads ra khỏi khoản định kỳ" — chi phí quảng cáo theo SỐ CHỐT THÁNG app MKT (mkt_ads_chot_thang, CHỈ ĐỌC, chỉ tháng đủ VAT),
         -- theo tháng chi tiêu, loại "Chi phí chạy ads" (92); thương hiệu → đơn vị: HT Hiền Thuỷ (2) · CT Chánh Tâm (3) · Shidai BP Sales Sỉ (4, như khoản định kỳ cũ) · Tuyển dụng BP HCNS (12) · khác không phân bổ.
         -- tien = tổng gồm VAT, tl = VAT / tổng → cột tien của view = chưa VAT, cột vat = VAT (đã đưa Sổ VAT). chi_id NULL (không phải phiếu chi). — Monsieur Claude
         SELECT NULL::bigint AS chi_id, 92 AS loai_id, a.thang,
            CASE a.thuong_hieu WHEN 'HT' THEN 2 WHEN 'CT' THEN 3 WHEN 'Shidai' THEN 4 WHEN 'Tuyển dụng' THEN 12 ELSE NULL::integer END AS don_vi_id,
            a.tong AS tien, COALESCE(a.vat / NULLIF(a.tong, 0::numeric), 0::numeric) AS tl
           FROM mkt_ads_chot_thang a
          WHERE a.trang_thai = 'du'::text AND a.tong IS NOT NULL AND a.thang >= '2026-11'::text) z;

-- 2) Khoản định kỳ ads (9 Hiền Thuỷ, 17 Chánh Tâm, 18 Shidai): dừng sau T10 (T11 trở đi lấy số chốt MKT).
update kt_pl_dinh_ky set den_thang = '2026-10', sua_boi = 'Hệ thống', sua_luc = now(),
       ghi_chu = trim(coalesce(ghi_chu, '') || ' [07/12/2026: dừng từ T11 — chi phí ads lấy theo số chốt tháng app MKT]')
 where id in (9, 17, 18) and not da_xoa;

-- 3) Phiếu PC002329 "Thanh toán thẻ Visa Công ty kỳ 11/2026" (thẻ Đặng Thị Minh Oanh): tách 4 lần trừ FACEBK tháng 11 (số ở file .local.sql,
--    đã tính qua số chốt MKT) sang loại "Trả nợ thẻ visa trả sau" (128, ngoài P&L); phần còn lại giữ "Chi phí marketing", không phân bổ, hạch toán T11 (anh: chi phí T11).
update kt_chi set chia_cp = jsonb_build_object('khoan', 'Thẻ Visa', 'thang', '2026-11', 'boi', 'Hệ thống', 'luc', now(), 'nhom', jsonb_build_array(
         jsonb_build_object('nhom', 'Quảng cáo Meta — đã tính theo số chốt app MKT', 'chia', '1', 'loai_id', 128, 'so_tien', <SO_META>,
                            'phan_bo', jsonb_build_array(jsonb_build_object('don_vi_id', 1, 'so_tien', <SO_META>))),
         jsonb_build_object('nhom', 'Khoản khác trên thẻ', 'chia', '', 'loai_id', 85, 'so_tien', so_tien - <SO_META>,
                            'phan_bo', jsonb_build_array(jsonb_build_object('don_vi_id', null, 'so_tien', so_tien - <SO_META>))))),
       sua_boi = 'Hệ thống', sua_luc = now()
 where id = 2329 and round(so_tien) = <SO_TIEN_PHIEU>;
select kt_ghi_nhat_ky('Hệ thống', 'kt_chi', 2329, 'chia_cp', jsonb_build_object('ly_do', 'Tách phần Meta ra khỏi P&L (đã tính theo số chốt app MKT); phần còn lại hạch toán T11'));

CREATE OR REPLACE FUNCTION public.kt_pl_ct(p_phien text, p_loai integer[], p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_t0 text := to_char(p_tu, 'YYYY-MM'); v_t1 text := to_char(p_den, 'YYYY-MM');
begin
  perform kt_chan(p_phien, 'pl');
  return (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'ngay', ngay, 'so', so, 'nd', noi_dung, 'th', thu_huong_ten, 'loai', loai_id,
           'dv', dv, 'tien', tien, 'thang', thang, 'tt', trang_thai, 'ads', ads) order by ngay desc nulls last, id desc), '[]') from (select * from (
    select c.id, coalesce(c.ngay_tt, c.ngay_de_nghi) ngay, coalesce(c.kiot_ma, 'PC' || lpad(c.id::text, 6, '0')) so, c.noi_dung, c.thu_huong_ten, h.loai_id,
           h.don_vi_id dv, h.thang, c.trang_thai, round(sum(h.tien)) tien, null::boolean ads
      from kt_v_chi_ht h join kt_chi c on c.id = h.chi_id
     where h.loai_id = any(p_loai) and h.thang between v_t0 and v_t1
     group by 1, 2, 3, 4, 5, 6, 7, 8, 9 limit 3000) x0
    union all
    -- 07/12/2026: chi phí quảng cáo theo số chốt tháng app MKT (kt_v_chi_ht chi_id NULL) — Monsieur Claude
    select null::bigint, ((h.thang || '-01')::date + interval '1 month - 1 day')::date, 'Số chốt MKT', 'Quảng cáo Meta T' || ltrim(substr(h.thang, 6), '0') || ' — ' || coalesce(d.ten, 'không phân bổ') || ' (số chốt app MKT, chưa VAT)',
           'Meta', h.loai_id, h.don_vi_id, h.thang, 'da_tt', round(sum(h.tien)), true
      from kt_v_chi_ht h left join kt_don_vi d on d.id = h.don_vi_id
     where h.chi_id is null and h.loai_id = any(p_loai) and h.thang between v_t0 and v_t1
     group by h.thang, h.loai_id, h.don_vi_id, d.ten) x);
end $function$
;

CREATE OR REPLACE FUNCTION public.kt_drill(p_phien text, p_loai text, p_khoa text, p_tu date, p_den date, p_cn text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb; hom date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  -- quyền theo trang tương ứng: chi phí → Chi · khách / hoá đơn → Khách hàng · tồn → Hàng hoá · nhóm / mặt hàng → Bán hàng
  perform kt_chan(p_phien, case p_loai when 'cp' then 'chi' when 'kh' then 'khach_hang' when 'hd' then 'khach_hang' when 'ton_lau' then 'hang_hoa' else 'ban_hang' end);
  if p_loai = 'nhom' then
    with ct as (select h.chi_nhanh, d from kt_kiot_hoa_don h cross join lateral jsonb_array_elements(h.chi_tiet) d
                 where h.trang_thai in (1, 3) and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den
                   and (coalesce(d->>'nhom', '(không nhóm)') = p_khoa or kt_nhom_cha(coalesce(d->>'nhom', '(không nhóm)')) = p_khoa) and (p_cn is null or h.chi_nhanh = p_cn))
    select coalesce(jsonb_agg(jsonb_build_object('ma', g.ma, 'ten', g.ten, 'sl', g.sl, 'dt', g.dt, 'ton', (select tong_ton from kt_kiot_hang p where p.ma = g.ma limit 1)) order by g.dt desc), '[]') into r
      from (select ct.d->>'ma' ma, max(ct.d->>'ten') ten, sum((ct.d->>'sl')::numeric) sl, sum((ct.d->>'tien')::numeric) dt from ct group by 1 order by 4 desc limit 200) g;
  elsif p_loai = 'sp' then
    select jsonb_build_object(
      'sp', (select jsonb_build_object('ma', ma, 'ten', ten, 'nhom', nhom, 'dvt', don_vi, 'gia_ban', gia_ban, 'tong_ton', tong_ton, 'gia_tri_ton', gia_tri_ton, 'ton', ton) from kt_kiot_hang where ma = p_khoa limit 1),
      'ban_cs', (select coalesce(jsonb_agg(jsonb_build_object('cn', cn, 'sl', sl, 'dt', dt) order by dt desc), '[]') from (
          select h.chi_nhanh cn, sum((d->>'sl')::numeric) sl, sum((d->>'tien')::numeric) dt from kt_kiot_hoa_don h cross join lateral jsonb_array_elements(h.chi_tiet) d
           where h.trang_thai in (1, 3) and d->>'ma' = p_khoa and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den group by 1) x),
      'hd', (select coalesce(jsonb_agg(x order by x->>'ngay' desc), '[]') from (
          select jsonb_build_object('ma', h.ma, 'ngay', (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'cn', h.chi_nhanh, 'khach', h.khach_ten, 'sl', (d->>'sl')::numeric, 'tien', (d->>'tien')::numeric) x
            from kt_kiot_hoa_don h cross join lateral jsonb_array_elements(h.chi_tiet) d where h.trang_thai in (1, 3) and d->>'ma' = p_khoa order by h.ngay desc limit 15) t)) into r;
  elsif p_loai = 'kh' then
    select jsonb_build_object(
      'kh', (select jsonb_build_object('id', id, 'ma', ma, 'ten', ten, 'sdt', sdt, 'cong_no', cong_no, 'tong_mua', tong_mua) from kt_kiot_khach where id = p_khoa::bigint),
      'hd', (select coalesce(jsonb_agg(jsonb_build_object('ma', ma, 'ngay', (ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'cn', chi_nhanh, 'tong', tong, 'da_tra', da_tra, 'nv', nv_ban,
          'so_mh', jsonb_array_length(chi_tiet)) order by ngay desc), '[]') from kt_kiot_hoa_don
         where khach_id = p_khoa::bigint and trang_thai in (1, 3) and (ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den)) into r;
  elsif p_loai = 'hd' then
    select jsonb_build_object('ma', ma, 'ngay', (ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'cn', chi_nhanh, 'khach', khach_ten, 'khach_id', khach_id, 'nv', nv_ban,
      'tong', tong, 'da_tra', da_tra, 'gia_von', gia_von, 'trang_thai', trang_thai_ten, 'dong', chi_tiet) into r from kt_kiot_hoa_don where ma = p_khoa limit 1;
  elsif p_loai = 'ton_lau' then
    with ban as (select distinct d->>'ma' ma from kt_kiot_hoa_don h cross join lateral jsonb_array_elements(h.chi_tiet) d
                  where h.trang_thai in (1, 3) and h.chi_nhanh = p_cn and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_den - 180 and p_den),
    ton as (select p.ma, p.ten, p.nhom, (t->>'ton')::numeric sl, (t->>'ton')::numeric * coalesce((t->>'gia_von')::numeric, 0) gt
              from kt_kiot_hang p cross join lateral jsonb_array_elements(p.ton) t where p.dv_goc_id is null and t->>'cn' = p_cn and (t->>'ton')::numeric > 0)
    select coalesce(jsonb_agg(jsonb_build_object('ma', ma, 'ten', ten, 'nhom', nhom, 'sl', sl, 'gt', gt,
        'ban_cuoi', (select max((h.ngay at time zone 'Asia/Ho_Chi_Minh')::date) from kt_kiot_hoa_don h cross join lateral jsonb_array_elements(h.chi_tiet) d
                      where h.trang_thai in (1, 3) and h.chi_nhanh = p_cn and d->>'ma' = ton.ma)) order by gt desc), '[]') into r
      from (select * from ton where ma not in (select ma from ban where ma is not null) order by gt desc limit 100) ton;
  elsif p_loai = 'cp' then
    -- 07/12/2026: chỉ cộng phần phiếu thuộc chi phí vận hành (phiếu chia nhiều loại — vd phần Meta trên phiếu thẻ Visa đã chuyển ngoài P&L) + dòng quảng cáo theo số chốt app MKT. — Monsieur Claude
    select coalesce(jsonb_agg(to_jsonb(u) order by u.tien desc), '[]') into r from (
      select c.id, coalesce(c.ngay_su_dung, c.ngay_de_nghi) ngay, pb.thang, c.trang_thai tt, c.noi_dung nd, c.thu_huong_ten th, l.ten loai, coalesce(pb.tien, c.so_tien) tien, dv.ten dv, null::boolean ads
      from kt_chi c join kt_loai l on l.id = c.loai_id
      join lateral (select h.don_vi_id dv_id, sum(h.tien) tien, min(h.thang) thang from kt_v_chi_ht h join kt_loai lh on lh.id = h.loai_id and lh.nhom_bc = 'Chi vận hành & quản lí'
                    where h.chi_id = c.id and h.thang between to_char(p_tu, 'YYYY-MM') and to_char(p_den, 'YYYY-MM') group by 1) pb on true
      left join kt_don_vi dv on dv.id = pb.dv_id
     where l.nhom_bc = 'Chi vận hành & quản lí'
       and (coalesce(p_khoa, '') = '' or l.ten = p_khoa)
       and (p_cn is null or (p_cn = '_chung' and coalesce(array_length(dv.kiot_chi_nhanh, 1), 0) = 0) or p_cn = any(dv.kiot_chi_nhanh))
     union all
      select null::bigint, ((h.thang || '-01')::date + interval '1 month - 1 day')::date, h.thang, 'da_tt', 'Quảng cáo Meta T' || ltrim(substr(h.thang, 6), '0') || ' (số chốt app MKT, chưa VAT)', 'Meta', l.ten, sum(h.tien), dv.ten, true
      from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id left join kt_don_vi dv on dv.id = h.don_vi_id
     where h.chi_id is null and h.thang between to_char(p_tu, 'YYYY-MM') and to_char(p_den, 'YYYY-MM')
       and (coalesce(p_khoa, '') = '' or p_khoa in (l.ten, 'Chi phí marketing'))
       and (p_cn is null or (p_cn = '_chung' and coalesce(array_length(dv.kiot_chi_nhanh, 1), 0) = 0) or p_cn = any(dv.kiot_chi_nhanh))
     group by h.thang, l.ten, dv.ten) u;
  end if;
  return coalesce(r, 'null'::jsonb);
end $function$
;

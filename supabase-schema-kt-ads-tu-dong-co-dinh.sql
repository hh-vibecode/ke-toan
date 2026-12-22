-- 22/12/2026 — (1) kt_v_chi_ht: tháng app MKT chưa chốt ads → lấy thẳng Ads Manager (mkt_spend); (2) khoản định kỳ kiểu 'co_dinh' (P&L luôn bằng đúng số khoản). VIEC 515. Monsieur Claude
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
         SELECT NULL::bigint AS chi_id,
            92 AS loai_id,
            a.thang,
                CASE a.thuong_hieu
                    WHEN 'HT'::text THEN 2
                    WHEN 'CT'::text THEN 3
                    WHEN 'Shidai'::text THEN 4
                    WHEN 'TTV'::text THEN 4
                    WHEN 'Tuyển dụng'::text THEN 12
                    ELSE NULL::integer
                END AS don_vi_id,
            a.tong AS tien,
            COALESCE(a.vat / NULLIF(a.tong, 0::numeric), 0::numeric) AS tl
           FROM mkt_ads_chot_thang a
          WHERE a.trang_thai = 'du'::text AND a.tong IS NOT NULL AND a.thang >= '2026-09'::text
        UNION ALL
         -- 22/12/2026 anh: tháng app MKT chưa chốt (T9, tháng đang chạy) → lấy thẳng chi tiêu Ads Manager (mkt_spend, chưa VAT). Monsieur Claude
         SELECT NULL::bigint, 92, s.thang, s.dv, s.tien, 0::numeric
           FROM ( SELECT to_char(m.ad_date::timestamp, 'YYYY-MM') AS thang,
                         CASE WHEN m.campaign_name ~* 'tuyển dụng' THEN 12 WHEN m.brand = 'HT' THEN 2 WHEN m.brand = 'CT' THEN 3
                              WHEN m.brand IN ('Shidai', 'TTV') THEN 4 END AS dv,
                         sum(m.spend)::numeric AS tien
                    FROM mkt_spend m WHERE m.ad_date >= '2026-09-01'::date GROUP BY 1, 2) s
          WHERE s.tien <> 0 AND NOT EXISTS (SELECT 1 FROM mkt_ads_chot_thang c WHERE c.thang = s.thang AND c.trang_thai = 'du' AND c.tong IS NOT NULL)) z;

alter table kt_pl_dinh_ky drop constraint if exists kt_pl_dinh_ky_kieu_check;
alter table kt_pl_dinh_ky add constraint kt_pl_dinh_ky_kieu_check check (kieu in ('luon', 'uoc_tinh', 'co_dinh'));
CREATE OR REPLACE FUNCTION public.kt_pl_dinh_ky_thang(p_phien text, p_tu text, p_den text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_nay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  perform kt_chan(p_phien, 'pl');
  return (select coalesce(jsonb_agg(z), '[]') from (
    with th as (select to_char(g, 'YYYY-MM') thang, g::date d1, (g + interval '1 month - 1 day')::date d2,
                       case when g::date + interval '1 month' <= date_trunc('month', v_nay) then 1.0
                            when g::date = date_trunc('month', v_nay)::date then extract(day from v_nay) / extract(day from (g + interval '1 month - 1 day'))
                            else 0 end hs
                  from generate_series((greatest(p_tu, '2026-09') || '-01')::date, (p_den || '-01')::date, interval '1 month') g),
    -- 22/12: gom chi phí 1 lần (trước đọc lại kt_v_chi_ht theo từng khoản × tháng → cả năm quá 3 giây). Monsieur Claude
    ht as materialized (select h.thang, h.loai_id, h.don_vi_id, sum(h.tien) tien from kt_v_chi_ht h where h.thang between greatest(p_tu, '2026-09') and p_den group by 1, 2, 3),
    cay as materialized (select m.muc, c.id from (select distinct coalesce(loai_con_id, loai_id) muc from kt_pl_dinh_ky where not da_xoa) m cross join lateral (select kt_loai_cay(m.muc) id) c),
    cs as (select id dv, kiot_chi_nhanh cn from kt_don_vi where id in (2, 3, 4)),
    dsm as (select th.thang, cs.dv,
                   greatest(coalesce((select sum(h.tong) from kt_kiot_hoa_don h where h.trang_thai in (1, 3) and h.chi_nhanh = any(cs.cn)
                                       and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between th.d1 and least(th.d2, v_nay)), 0)
                         - coalesce((select sum(t.tong_tra) from kt_kiot_tra_hang t where coalesce(t.trang_thai, 1) = 1 and t.chi_nhanh = any(cs.cn)
                                       and (t.ngay at time zone 'Asia/Ho_Chi_Minh')::date between th.d1 and least(th.d2, v_nay)), 0), 0) dt
              from th cross join cs),
    dsw as (select thang, dv, dt / nullif(sum(dt) over (partition by thang), 0) w from dsm),
    k as (select d.*, th.thang, th.hs, coalesce(d.loai_con_id, d.loai_id) muc,
                 exists (select 1 from kt_pl_dinh_ky_chot c where c.dinh_ky_id = d.id and c.thang = th.thang) chot
            from kt_pl_dinh_ky d join th on th.thang >= d.tu_thang and (d.den_thang is null or th.thang <= d.den_thang) where not d.da_xoa),
    t as (select k.*, k.so_tien * k.hs so_tien_ky, case when k.kieu in ('uoc_tinh', 'co_dinh') then coalesce((select sum(h.tien) from ht h
                   where h.thang = k.thang and h.loai_id in (select c.id from cay c where c.muc = k.muc)
                     -- 05/12 kế toán: phiếu thật chỉ tính phần đã phân bổ cho ĐÚNG đơn vị của khoản (khoản chia % doanh số / không phân bổ → mọi đơn vị)
                     and (k.phan_bo_ds or k.kieu = 'co_dinh' or jsonb_typeof(k.phan_bo) is distinct from 'array' or jsonb_array_length(k.phan_bo) = 0
                          or h.don_vi_id in (select (p->>'don_vi_id')::int from jsonb_array_elements(k.phan_bo) p))), 0) end thuc from k),
    s as (select t.*, case when kieu = 'luon' then so_tien_ky
                  -- 22/12 kế toán (lương BGĐ): khoản cố định — P&L luôn bằng đúng số khoản, phiếu chi thật cùng mục không cộng thêm (trừ ra ở r0). Monsieur Claude
                  when kieu = 'co_dinh' then so_tien_ky when chot or thuc > 0 then 0 else so_tien_ky end them /* 05/12: có phiếu thật thì dùng phiếu thật, không bù cho đủ ước tính */ from t),
    -- chia cố định (phan_bo) / không chia
    r0 as (select s.id, s.ten, s.kieu, s.thang, s.muc loai, s.so_tien, s.so_tien_ky, s.hs, s.thuc, s.chot, s.them,
                 (pb->>'don_vi_id')::int dv, case when pb is null then s.them else s.them * (pb->>'so_tien')::numeric / s.so_tien end raw, false theo_ds
            from s left join lateral jsonb_array_elements(case when jsonb_array_length(s.phan_bo) > 0 then s.phan_bo end) pb on true
           where not s.phan_bo_ds or not exists (select 1 from dsw where dsw.thang = s.thang and dsw.w > 0)
          union all
          -- chia % doanh số tháng đó
          select s.id, s.ten, s.kieu, s.thang, s.muc, s.so_tien, s.so_tien_ky, s.hs, s.thuc, s.chot, s.them, w.dv, s.them * w.w, true
            from s join dsw w on w.thang = s.thang and w.w > 0 where s.phan_bo_ds
          union all
          -- khoản cố định: trừ phiếu thật cùng mục theo từng đơn vị
          select s.id, s.ten, s.kieu, s.thang, s.muc, s.so_tien, s.so_tien_ky, s.hs, s.thuc, s.chot, s.them, h.don_vi_id, -sum(h.tien), s.phan_bo_ds
            from s join ht h on h.thang = s.thang and h.loai_id in (select c.id from cay c where c.muc = s.muc) where s.kieu = 'co_dinh' group by 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14),
    r as (select id, ten, kieu, thang, loai, so_tien, so_tien_ky, hs, thuc, chot, case when kieu = 'co_dinh' then them - thuc else them end them, dv, sum(raw) raw, bool_or(theo_ds) theo_ds
            from r0 group by 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12),
    -- làm tròn từng phần, phần lẻ dồn vào dòng cuối → tổng các phần = đúng số khoản (09/11 anh: số và chi tiết phải khớp tuyệt đối)
    rr as (select r.*, row_number() over (partition by id, thang order by dv nulls first) rn, count(*) over (partition by id, thang) cnt,
                  sum(round(raw)) over (partition by id, thang) tong_tron from r)
    select id, ten, kieu, thang, loai, so_tien, round(so_tien_ky) so_tien_ky, round(hs, 4) he_so, round(thuc) thuc, chot, round(them) them, dv,
           case when rn = cnt then round(raw) + round(them) - tong_tron else round(raw) end tien, theo_ds
      from rr) z);
end $function$;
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
    select null::bigint, ((h.thang || '-01')::date + interval '1 month - 1 day')::date, case when exists (select 1 from mkt_ads_chot_thang a where a.thang = h.thang and a.trang_thai = 'du' and a.tong is not null) then 'Số chốt MKT' else 'Ads Manager' end, 'Quảng cáo Meta T' || ltrim(substr(h.thang, 6), '0') || ' — ' || coalesce(d.ten, 'không phân bổ') || case when exists (select 1 from mkt_ads_chot_thang a where a.thang = h.thang and a.trang_thai = 'du' and a.tong is not null) then ' (số chốt app MKT, chưa VAT)' else ' (Ads Manager, chưa VAT)' end,
           'Meta', h.loai_id, h.don_vi_id, h.thang, 'da_tt', round(sum(h.tien)), true
      from kt_v_chi_ht h left join kt_don_vi d on d.id = h.don_vi_id
     where h.chi_id is null and h.loai_id = any(p_loai) and h.thang between v_t0 and v_t1
     group by h.thang, h.loai_id, h.don_vi_id, d.ten) x);
end $function$;

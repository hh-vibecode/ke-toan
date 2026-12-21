-- 21/12/2026 — P&L: bấm dòng DOANH THU / GIÁ VỐN / LỢI NHUẬN GỘP xem chi tiết (kế toán: "hiện chỉ có ở phần chi phí").
-- Nguồn chi tiết PHẢI ra đúng số dòng P&L → không viết lại cách tính, tách phần dùng chung ra hàm phụ:
--   kt_pl_nhom_hd  : kênh của 1 hoá đơn (buôn / lẻ offline / lẻ online / nến bơ) — kt_pl_dt_nhom và chi tiết cùng dùng
--   kt_vat_599_hd  : từng HĐ công ty (meInvoice) bị trừ VAT + cơ sở — kt_vat_599 và chi tiết cùng dùng (kt_vat_599 ra y như cũ, đã so mốc)
--   kt_pl_dt_ct    : chi tiết cho popup — hoá đơn Kiot (hoàn thành), phiếu trả (giá vốn trả theo kt_tra_gv), HĐ VAT trừ + số VAT theo cơ sở (kt_vat_599)
-- Monsieur Claude

create or replace function public.kt_pl_nhom_hd(p_khach_ten text, p_kenh text, p_cn text, p_khach_id bigint)
returns text language sql stable set search_path = public as $$
  select case when p_khach_ten ~* '^(KB|NPP|ĐL|DL|CTV)[ .-]' then 'buon' when kt_bo_dau(coalesce(p_kenh, '')) ~ 'nen bo' then 'ttv'
              when not kt_dh_online(p_kenh, p_cn, p_khach_ten, p_khach_id) then 'off' else 'on' end
$$;
revoke all on function public.kt_pl_nhom_hd(text, text, text, bigint) from public, anon, authenticated;

create or replace function public.kt_pl_dt_nhom(p_phien text, p_tu date, p_den date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform kt_chan(p_phien, 'pl');
  return coalesce((select jsonb_agg(jsonb_build_object('thang', thang, 'cn', chi_nhanh, 'nhom', nhom, 'dt', dt)) from (
    select to_char((h.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM') thang, h.chi_nhanh,
           kt_pl_nhom_hd(h.khach_ten, k.ten, h.chi_nhanh, h.khach_id) nhom, sum(h.tong) dt
      from kt_kiot_hoa_don h left join kt_kiot_kenh k on k.id = h.kenh_id
     where h.trang_thai in (1, 3) and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between greatest(p_tu, '2026-09-01') and p_den
     group by 1, 2, 3) x), '[]');
end $$;

-- từng HĐ ra công ty (meInvoice) trong kỳ bị trừ VAT ở P&L; cn null = chưa biết cơ sở (kt_vat_599 chia theo tỷ lệ doanh thu tháng)
create or replace function public.kt_vat_599_hd(p_tu date, p_den date)
returns table (k text, ngay date, cn text, nguoi_mua text, thanh_tien numeric, tien_thue numeric)
language sql stable set search_path = public as $$
  with h as materialized (
         select x.id, x.ky_hieu || '-' || x.so_hd k, x.ngay, x.mst, x.nguoi_mua, x.thanh_tien, x.tien_thue, x.misa,
                -- HĐ gốc của HĐ điều chỉnh / thay thế: ưu tiên trường MISA, không có thì đọc ghi chú "Điều chỉnh / thay thế HĐ C26TTV 00000027"
                coalesce(case when x.misa ? 'OrgInvNo' then coalesce(x.mau, '1') || coalesce(x.misa->>'OrgInvSeries', '') || '-' || lpad(x.misa->>'OrgInvNo', 8, '0') end,
                         (select coalesce(x.mau, '1') || m[1] || '-' || m[2] from regexp_match(coalesce(x.ghi_chu, ''), 'HĐ\s+(\S+)\s+(\d+)') m)) goc
           from kt_thue_hd x where x.hkd = 'CTY' and x.chieu = 'ra' and x.nguon like 'meinvoice:%' and x.so_hd is not null),
       -- (1) cơ sở theo phiếu thu đã gắn
       c1 as (select distinct on (th.hd_ma) th.hd_ma k, dv.kiot_chi_nhanh[1] cn
                from kt_thu_hd th join kt_thu t on t.id = th.thu_id join kt_don_vi dv on dv.id = t.don_vi_id
               where cardinality(dv.kiot_chi_nhanh) > 0
               group by th.hd_ma, dv.kiot_chi_nhanh[1] order by th.hd_ma, sum(t.so_tien) desc),
       h1 as (select h.*, c1.cn cn1 from h left join c1 on c1.k = h.k),
       -- (2) theo HĐ gốc, (3) theo MST
       h2 as (select h1.*, coalesce(h1.cn1, g.cn1,
                (select z.cn1 from h1 z where z.mst = h1.mst and h1.mst is not null and z.cn1 is not null order by abs(z.ngay - h1.ngay) limit 1)) cn
                from h1 left join h1 g on g.k = h1.goc)
  select h2.k, h2.ngay, h2.cn, h2.nguoi_mua, h2.thanh_tien, h2.tien_thue from h2
   where h2.ngay between greatest(p_tu, '2026-09-01') and p_den
     and coalesce((h2.misa->>'EInvoiceStatus')::int, 1) <> 2
     and not (coalesce((h2.misa->>'RefInvoiceStatus')::int, 0) = 3 and coalesce((h2.misa->>'EInvoiceStatus')::int, 1) = 1)
     -- 16/12 bỏ HĐ đã bị THAY THẾ (TCHDon = 1 trong XML HĐ thay thế, kt_thue_hd_bi_thay)
     and not exists (select 1 from kt_thue_hd_bi_thay() b where b.kh || '-' || b.so = h2.k)
$$;
revoke all on function public.kt_vat_599_hd(date, date) from public, anon, authenticated;

create or replace function public.kt_vat_599(p_phien text, p_tu date, p_den date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform kt_chan(p_phien, 'pl');
  return coalesce((select jsonb_agg(jsonb_build_object('thang', thang, 'cn', cn, 'tien', round(tien), 'vat', round(vat), 'so', so) order by thang, cn) from (
    with h3 as (select to_char(ngay, 'YYYY-MM') thang, cn, thanh_tien, tien_thue from kt_vat_599_hd(p_tu, p_den)),
         -- (4) HĐ chưa biết cơ sở: chia theo tỷ lệ doanh thu hoá đơn Kiot của tháng (như lãi vay) → tổng VAT giữ đúng số meInvoice, Tổng quan = P&L
         dtk as (select to_char((k.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM') thang, k.chi_nhanh cn, sum(k.tong) dt from kt_kiot_hoa_don k
                  where k.trang_thai in (1, 3) and k.tong > 0 and (k.ngay at time zone 'Asia/Ho_Chi_Minh')::date between greatest(p_tu, '2026-09-01') and p_den group by 1, 2),
         tl as (select thang, cn, dt / nullif(sum(dt) over (partition by thang), 0) p from dtk),
         u as (select thang, sum(thanh_tien) tien, sum(tien_thue) vat, count(*) so from h3 where cn is null group by 1),
         z as (select thang, cn, thanh_tien tien, tien_thue vat, 1 so from h3 where cn is not null
               union all select u.thang, tl.cn, u.tien * tl.p, u.vat * tl.p, 0 from u join tl on tl.thang = u.thang
               union all select u.thang, null, u.tien, u.vat, u.so from u where not exists (select 1 from tl where tl.thang = u.thang and tl.p is not null))
    select thang, cn, sum(tien) tien, sum(vat) vat, sum(so) so from z group by 1, 2 having round(sum(vat)) <> 0) y), '[]');
end $$;

-- chi tiết cho popup P&L (mảng gọn để nhẹ):
--   hd : [mã, ngày, chi nhánh, khách, kênh, tổng, giá vốn, kênh bán Kiot]   (hoá đơn hoàn thành, như kt_bc_pl2)
--   tra: [mã, ngày, chi nhánh, khách, HĐ gốc, tiền trả, giá vốn trả]        (kt_tra_gv — 1 nguồn với P&L; giá vốn chưa làm tròn: trang làm tròn theo tháng × chi nhánh như kt_bc_pl2)
--   vat_hd: [ký hiệu-số, ngày, chi nhánh|null, người mua, tiền chưa thuế, VAT] · vat: số VAT theo tháng × cơ sở (kt_vat_599, đã chia HĐ chưa rõ cơ sở)
create or replace function public.kt_pl_dt_ct(p_phien text, p_tu date, p_den date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform kt_chan(p_phien, 'pl');
  return jsonb_build_object(
    'hd', (select coalesce(jsonb_agg(jsonb_build_array(h.ma, d, h.chi_nhanh, h.khach_ten,
                   case when d >= '2026-09-01' then kt_pl_nhom_hd(h.khach_ten, k.ten, h.chi_nhanh, h.khach_id) end,
                   h.tong, coalesce(h.gia_von, 0), k.ten) order by h.ngay desc), '[]')
             from kt_kiot_hoa_don h left join kt_kiot_kenh k on k.id = h.kenh_id
             cross join lateral (select (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date d) n
            where h.trang_thai in (1, 3) and n.d between p_tu and p_den),
    'tra', (select coalesce(jsonb_agg(jsonb_build_array(t.ma, (t.ngay at time zone 'Asia/Ho_Chi_Minh')::date, g.cn, t.goc_khach, t.goc_ma, g.tra, round(g.gv, 4)) order by t.ngay desc), '[]')
              from kt_tra_gv(p_tu, p_den) g join kt_kiot_tra_hang t on t.id = g.id),
    'vat_hd', (select coalesce(jsonb_agg(jsonb_build_array(v.k, v.ngay, v.cn, v.nguoi_mua, v.thanh_tien, v.tien_thue) order by v.ngay desc, v.k), '[]')
                 from kt_vat_599_hd(p_tu, p_den) v),
    'vat', kt_vat_599(p_phien, p_tu, p_den));
end $$;
grant execute on function public.kt_pl_dt_ct(text, date, date) to anon, authenticated;

-- 22/12/2026 — kế toán (P&L, cửa sổ chi tiết doanh thu):
-- (1) "đơn trả hàng rõ ràng có tên khách mà cứ ghi khách lẻ": kt_pl_dt_ct chỉ đọc goc_khach / goc_ma (chỉ điền khi app KHÔNG có hoá đơn gốc) → lấy khách + mã từ hoá đơn gốc trước.
-- (2) "sao CT + HT cũng thấy trừ VAT, ấn bộ lọc không khớp tiền": HĐ công ty chưa rõ cơ sở bị chia theo tỷ lệ doanh thu cả 3 cơ sở → nay tính trọn cho BP Sales Sỉ
--     (tổng VAT từng tháng không đổi). Gắn phiếu thu cho HĐ → tự về đúng cơ sở của phiếu.
-- Monsieur Claude
begin;
drop function public.kt_vat_599_hd(date, date);   -- thêm cột mac_dinh nên phải tạo lại
create or replace function public.kt_vat_599_hd(p_tu date, p_den date)
returns table (k text, ngay date, cn text, nguoi_mua text, thanh_tien numeric, tien_thue numeric, mac_dinh boolean)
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
  -- (4) 22/12: chưa biết cơ sở → BP Sales Sỉ (HĐ của công ty; Chánh Tâm / Hiền Thủy là hộ riêng), không chia theo doanh thu nữa
  select h2.k, h2.ngay, coalesce(h2.cn, 'Tổng kho sỉ Shidai'), h2.nguoi_mua, h2.thanh_tien, h2.tien_thue, h2.cn is null from h2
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
    select to_char(ngay, 'YYYY-MM') thang, cn, sum(thanh_tien) tien, sum(tien_thue) vat, count(*) so
      from kt_vat_599_hd(p_tu, p_den) group by 1, 2 having round(sum(tien_thue)) <> 0) y), '[]');
end $$;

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
    'tra', (select coalesce(jsonb_agg(jsonb_build_array(t.ma, (t.ngay at time zone 'Asia/Ho_Chi_Minh')::date, g.cn, coalesce(nullif(trim(h.khach_ten), ''), t.goc_khach), coalesce(h.ma, t.goc_ma), g.tra, round(g.gv, 4)) order by t.ngay desc), '[]')
              from kt_tra_gv(p_tu, p_den) g join kt_kiot_tra_hang t on t.id = g.id left join kt_kiot_hoa_don h on h.id = t.hoa_don_id),
    'vat_hd', (select coalesce(jsonb_agg(jsonb_build_array(v.k, v.ngay, v.cn, v.nguoi_mua, v.thanh_tien, v.tien_thue, v.mac_dinh) order by v.ngay desc, v.k), '[]')
                 from kt_vat_599_hd(p_tu, p_den) v),
    'vat', kt_vat_599(p_phien, p_tu, p_den));
end $$;
commit;

-- 16/12/2026 anh (ảnh HĐ 00000338 trên app meInvoice: "Thay thế cho hoá đơn số 00000336"): HĐ 338 là HĐ THAY THẾ HĐ 336, không phải HĐ mới.
-- Phiếu thu của khách cộng lại đúng tổng HĐ 338; HĐ 336 không có phiếu thu → HĐ 336 hết hiệu lực.
-- App trước đây tính CẢ 2: trừ tồn kho sổ thuế theo dòng HĐ 336 (7 mã), VAT đầu ra Sổ VAT + dòng "Trừ VAT" P&L cộng cả HĐ 336.
-- Luật cũ chỉ bỏ HĐ bị thay thế khi MISA trả EInvoiceStatus / RefInvoiceStatus — lệnh /invoice/paging KHÔNG trả 2 trường này (0/441 HĐ có).
-- Cách biết chắc: XML HĐ thay thế / điều chỉnh có <TTHDLQuan><TCHDon> (1 = thay thế, 2 = điều chỉnh) + số HĐ gốc.
--   → Edge kt-meinvoice đọc TCHDon khi tải XML dòng hàng, lưu kt_thue_hd_xml.tc_hd; kt_thue_hd_bi_thay() = các HĐ gốc đã bị thay thế.
--   → bỏ HĐ bị thay thế ở: kt_thue_dong_sau_chot (trừ tồn kho sổ thuế + Lập HĐ từ kho), kt_vat_599 (P&L), kt_so_vat (Sổ VAT).
-- Đọc XML cả 20 HĐ có HĐ gốc (16/12): 2 HĐ thay thế (269 thay 237 · 338 thay 336, cùng ký hiệu 1C26THT), 18 HĐ điều chỉnh. — Monsieur Claude

alter table public.kt_thue_hd_xml add column if not exists tc_hd int;   -- TCHDon trong XML: 1 thay thế · 2 điều chỉnh · null HĐ gốc / chưa đọc

drop function if exists public.kt_thue_hd_luu_dong(text, jsonb, text);
create or replace function public.kt_thue_hd_luu_dong(p_ma text, p_ds jsonb, p_loi text, p_tc int default null) returns void
language plpgsql security definer set search_path = public as $$
declare h kt_thue_hd;
begin
  select * into h from kt_thue_hd where ma_ngoai = p_ma limit 1;
  if p_loi is null then
    delete from kt_thue_hd_dong where hd_ma = p_ma;
    insert into kt_thue_hd_dong (hd_ma, stt, ngay, ky_hieu, so_hd, tinh_chat, ma, ten, dvt, sl, don_gia, thanh_tien, thue_suat)
      select p_ma, (d->>'stt')::int, h.ngay, h.ky_hieu, h.so_hd, (d->>'tc')::int, nullif(trim(d->>'ma'), ''), d->>'ten', d->>'dvt',
             (d->>'sl')::numeric, (d->>'dg')::numeric, (d->>'tt')::numeric, d->>'ts'
        from jsonb_array_elements(p_ds) d;
  end if;
  insert into kt_thue_hd_xml (hd_ma, luc, so_dong, loi, tc_hd) values (p_ma, now(), jsonb_array_length(coalesce(p_ds, '[]')), p_loi, p_tc)
    on conflict (hd_ma) do update set luc = now(), so_dong = excluded.so_dong, loi = excluded.loi, tc_hd = coalesce(excluded.tc_hd, kt_thue_hd_xml.tc_hd);
end $$;
revoke execute on function public.kt_thue_hd_luu_dong(text, jsonb, text, int) from public, anon, authenticated;
grant execute on function public.kt_thue_hd_luu_dong(text, jsonb, text, int) to service_role;

-- HĐ gốc đã bị thay thế: (ký hiệu dạng '1C26THT', số '00000336'). Chỉ HĐ thay thế đã đọc XML (tc_hd = 1) mới tính.
create or replace function public.kt_thue_hd_bi_thay() returns table (kh text, so text)
language sql stable security definer set search_path = public as $$
  select coalesce(r.mau, '1') || (r.misa->>'OrgInvSeries'), lpad(r.misa->>'OrgInvNo', 8, '0')
    from kt_thue_hd r join kt_thue_hd_xml x on x.hd_ma = r.ma_ngoai and x.tc_hd = 1
   where r.hkd = 'CTY' and r.chieu = 'ra' and r.misa ? 'OrgInvNo'
$$;
revoke execute on function public.kt_thue_hd_bi_thay() from public, anon, authenticated;

-- điền 1 lần cho 20 HĐ đã có (đọc XML 16/12; HĐ trước 10/2026 chưa từng tải XML nên thêm dòng kt_thue_hd_xml chỉ mang tc_hd —
-- kt_thue_hd_can_xml chỉ xét HĐ từ 01/10 nên không ảnh hưởng). HĐ mới từ nay: Edge tự ghi khi tải XML.
insert into kt_thue_hd_xml (hd_ma, luc, tc_hd)
select r.ma_ngoai, now(), case when r.ky_hieu = '1C26THT' and r.so_hd in ('00000269', '00000338') then 1 else 2 end
  from kt_thue_hd r where r.hkd = 'CTY' and r.chieu = 'ra' and r.misa ? 'OrgInvNo' and r.ma_ngoai is not null
on conflict (hd_ma) do update set tc_hd = excluded.tc_hd;


CREATE OR REPLACE FUNCTION public.kt_thue_dong_sau_chot(p_hkd text, p_bo_don bigint DEFAULT NULL::bigint)
 RETURNS TABLE(ngay date, so_hd text, hd_ma text, stt integer, ten text, sl numeric, don_gia numeric, thanh_tien numeric, ma_hd text, gan boolean, ma text, cach text, ky text, den date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_ky text; v_den date;
begin
  select k.ky into v_ky from (select distinct x.ky from kt_thue_xnt x where x.hkd = p_hkd) k order by kt_thue_ky_den(k.ky) desc nulls last limit 1;
  if v_ky is null then return; end if;
  v_den := kt_thue_ky_den(v_ky);
  return query
  with d as (
      -- công ty: dòng hàng HĐ MISA sau ngày chốt
      select h.ngay, h.so_hd, h.hd_ma, h.stt, h.ten, h.sl, h.don_gia, h.thanh_tien,
             -- 16/12: MISA ghi sai cột mã (HĐ 00000338 chép từ 336: "Tượng thờ 48cm TDBD-0526-06" mang mã BTD0526-02,
             -- "Phí vận chuyển" mang mã HHNKTR01) → tên không chứa gốc mã MISA thì bỏ mã MISA, lấy mã cuối tên. — Monsieur Claude
             kt_thue_ma_dong(case when position(upper(regexp_replace(trim(h.ma), '[.\-]?\d+$', '')) in upper(h.ten)) = 0 then null else h.ma end,
                             kt_thue_ten_hd(h.ten)) ma_hd,
             (h.ten ~* '^\s*điều chỉnh' and h.ten !~* 'số lượng') dc_gia
        from kt_thue_hd_dong h where p_hkd = 'CTY' and h.ngay > v_den and h.tinh_chat in (1, 2)
         -- 16/12 bỏ HĐ đã bị THAY THẾ (TCHDon = 1 trong XML HĐ thay thế, kt_thue_hd_bi_thay) — Monsieur Claude
         and not exists (select 1 from kt_thue_hd_bi_thay() b where b.kh = h.ky_hieu and b.so = h.so_hd)
      union all
      -- 2 hộ: mọi đơn hoá đơn lập trên app sau ngày chốt file (trừ đơn đang sửa)
      select o.ngay, coalesce(nullif(o.so_hd, ''), 'LHD-' || lpad(o.id::text, 4, '0')), 'LHD-' || o.id, e.n::int, e.d->>'ten',
             (e.d->>'sl')::numeric, (e.d->>'don_gia')::numeric, (e.d->>'thanh_tien')::numeric,
             upper(e.d->>'ma'), false
        from kt_thue_don o cross join lateral jsonb_array_elements(o.dong) with ordinality e(d, n)
       where p_hkd <> 'CTY' and o.hkd = p_hkd and o.ngay > v_den and o.id is distinct from p_bo_don and coalesce(e.d->>'ma', '') <> '' and coalesce((e.d->>'tc')::int, 1) <> 4),
    g as (select d.*, mg.ma ma_gan, (mg.ten is not null) co_gan
            from d left join kt_thue_ma_gan mg on mg.hkd = p_hkd and mg.ten = kt_thue_ten_chuan(d.ten)),
    f as (select upper(x.ma) ma, upper(regexp_replace(x.ma, '\.\d+$', '')) goc, upper(x.ten) ten from kt_thue_xnt x where x.hkd = p_hkd and x.ky = v_ky),
    m as (select g.*, case when g.co_gan then upper(g.ma_gan) else g.ma_hd end mm from g),
    k as (select m.*,
            case when m.dc_gia or (m.co_gan and m.ma_gan is null) then 'bo_qua'
                 when exists (select 1 from f where f.ma = m.mm) then 'ma'
                 when exists (select 1 from f where f.goc = m.mm and f.ma <> f.goc) then 'bien_the' end c1,
            case when m.mm ~ '[0-9]' and m.mm ~ '[A-Z]' and length(m.mm) >= 5
                 then (select min(f.ma) from f where f.ten like '%' || m.mm || '%' having count(*) = 1) end ma_model
          from m)
  select k.ngay, k.so_hd, k.hd_ma, k.stt, k.ten, k.sl, k.don_gia, k.thanh_tien, k.ma_hd, k.co_gan,
         case when k.c1 is null and k.ma_model is not null then k.ma_model else k.mm end,
         coalesce(k.c1, case when k.ma_model is not null then 'model' else 'chua' end),
         v_ky, v_den
    from k;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_vat_599(p_phien text, p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'pl');
  return coalesce((select jsonb_agg(jsonb_build_object('thang', thang, 'cn', cn, 'tien', round(tien), 'vat', round(vat), 'so', so) order by thang, cn) from (
    with h as materialized (
           select x.id, x.ky_hieu || '-' || x.so_hd k, x.ngay, x.mst, x.thanh_tien, x.tien_thue, x.misa,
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
                  from h1 left join h1 g on g.k = h1.goc),
         h3 as (select to_char(ngay, 'YYYY-MM') thang, cn, thanh_tien, tien_thue from h2
                 where ngay between greatest(p_tu, '2026-09-01') and p_den
                   and coalesce((misa->>'EInvoiceStatus')::int, 1) <> 2
                   and not (coalesce((misa->>'RefInvoiceStatus')::int, 0) = 3 and coalesce((misa->>'EInvoiceStatus')::int, 1) = 1)
                   -- 16/12 bỏ HĐ đã bị THAY THẾ (TCHDon = 1 trong XML HĐ thay thế, kt_thue_hd_bi_thay) — Monsieur Claude
                   and not exists (select 1 from kt_thue_hd_bi_thay() b where b.kh || '-' || b.so = h2.k)),
         -- (4) HĐ chưa biết cơ sở: chia theo tỷ lệ doanh thu hoá đơn Kiot của tháng (như lãi vay) → tổng VAT giữ đúng số meInvoice, Tổng quan = P&L
         dtk as (select to_char((k.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'YYYY-MM') thang, k.chi_nhanh cn, sum(k.tong) dt from kt_kiot_hoa_don k
                  where k.trang_thai in (1, 3) and k.tong > 0 and (k.ngay at time zone 'Asia/Ho_Chi_Minh')::date between greatest(p_tu, '2026-09-01') and p_den group by 1, 2),
         tl as (select thang, cn, dt / nullif(sum(dt) over (partition by thang), 0) p from dtk),
         u as (select thang, sum(thanh_tien) tien, sum(tien_thue) vat, count(*) so from h3 where cn is null group by 1),
         z as (select thang, cn, thanh_tien tien, tien_thue vat, 1 so from h3 where cn is not null
               union all select u.thang, tl.cn, u.tien * tl.p, u.vat * tl.p, 0 from u join tl on tl.thang = u.thang
               union all select u.thang, null, u.tien, u.vat, u.so from u where not exists (select 1 from tl where tl.thang = u.thang and tl.p is not null))
    select thang, cn, sum(tien) tien, sum(vat) vat, sum(so) so from z group by 1, 2 having round(sum(vat)) <> 0) y), '[]');
end $function$;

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
              and not (coalesce((x.misa->>'RefInvoiceStatus')::int, 0) = 3 and coalesce((x.misa->>'EInvoiceStatus')::int, 1) = 1)
              -- 16/12 bỏ HĐ đã bị THAY THẾ (TCHDon = 1 trong XML HĐ thay thế, kt_thue_hd_bi_thay) — Monsieur Claude
              and not exists (select 1 from kt_thue_hd_bi_thay() b where b.kh = x.ky_hieu and b.so = x.so_hd)),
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
    -- 08/12/2026 kế toán: VAT chi phí hồ sơ nhập khẩu (bảng kê forwarder: cột VAT từng khoản · khoản 'vat_nk' = VAT hàng NK theo tờ khai) — theo ngày khoản, trống thì ngày hàng về.
    -- trung: 'pc' = khoản đã nối phiếu chi có VAT / HĐ MISA (đã ở khac / vao) · 'hd' = số HĐ trùng HĐ MISA đầu vào (đã ở vao) → trang không cộng. — Monsieur Claude
    'nk', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'lo', l.id, 'ma', l.ma, 'ngay', z.ngay, 'nd', c.noi_dung, 'loai', c.loai, 'tien', case when c.loai = 'vat_nk' then null else c.so_tien end,
              'vat', z.vat, 'hd', c.so_hd, 'trung', z.trung) order by z.ngay, c.id), '[]')
             from kt_lo_nk_cp c join kt_lo_nk l on l.id = c.lo_id and not l.da_xoa
             cross join lateral (select coalesce(c.ngay, l.ngay_ve, l.ngay_kh, c.tao_luc::date) ngay, case when c.loai = 'vat_nk' then c.so_tien else c.tien_vat end vat,
                    case when c.chi_id is not null and exists (select 1 from kt_chi k where k.id = c.chi_id and not k.da_xoa and (coalesce(k.tien_vat, 0) > 0 or exists (select 1 from kt_chi_hd g where g.chi_id = k.id))) then 'pc'
                         when nullif(regexp_replace(coalesce(c.so_hd, ''), '\D', '', 'g'), '') is not null and exists (select 1 from kt_thue_hd x where x.nguon like 'misabot:%'
                              and ltrim(regexp_replace(coalesce(x.so_hd, ''), '\D', '', 'g'), '0') = ltrim(regexp_replace(c.so_hd, '\D', '', 'g'), '0')) then 'hd' end trung) z
            where not c.da_xoa and coalesce(z.vat, 0) > 0 and z.ngay between d0 and d1),
    -- đã nộp: phiếu nộp thuế GTGT công ty (cả năm sau, để nộp quý 4 năm nay vào tháng 1 năm sau)
    'nop', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'nd', c.noi_dung, 'so_tien', c.so_tien, 'thang_ht', c.thang_ht, 'tt', c.trang_thai)
              order by coalesce(c.ngay_tt, c.ngay_de_nghi)), '[]')
             from kt_chi c where not c.da_xoa and c.trang_thai in ('cho_tt', 'da_tt') and kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id)
              and coalesce(c.ngay_tt, c.ngay_de_nghi) between d0 and d1 + 120),
    -- VAT đã tách khỏi chi phí P&L theo tháng hạch toán (để đối chiếu)
    'pl', (select coalesce(jsonb_agg(jsonb_build_object('thang', thang, 'vat', vat) order by thang), '[]') from (
             select h.thang, round(sum(h.vat)) vat from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id
              where l.nhom_bc = 'Chi vận hành & quản lí' and h.thang like p_nam || '-%' and h.vat <> 0 group by 1) y));
end $function$;

notify pgrst, 'reload schema';

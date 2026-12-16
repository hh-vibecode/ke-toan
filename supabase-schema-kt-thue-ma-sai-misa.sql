-- 16/12/2026 — Monsieur Claude
-- Tồn sổ thuế công ty: dòng HĐ MISA có cột mã hàng sai so với tên in trên hoá đơn (HĐ 00000338 ngày 19/11 chép từ HĐ 336,
-- giữ nguyên mã BTD0526-02 / HHNKTR01 nhưng đổi tên thành Tượng thờ TDBD-0526-06 / Phí vận chuyển) → app trừ nhầm 5 ban thờ
-- BTD0526-02 (âm sổ -3) + 1 tủ HHNKTR01. Sửa: tên không chứa gốc mã MISA (bỏ đuôi số) thì không tin mã MISA, lấy mã cuối tên.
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
end $function$
;

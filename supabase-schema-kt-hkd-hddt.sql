-- 04/12/2026 — LUỒNG TỒN SỔ THUẾ 2 HKD (anh chốt sáng 04/12, gửi lại chiều): tồn đầu chuẩn (tồn 30/09 + nhập − báo cáo hàng hoá 01/10 → 03/12 = ngày X);
-- app tự kéo hoá đơn Kiot 2 hộ 15 phút / lần + soát trạng thái hoá đơn điện tử (Chưa phát hành / Đã chuyển / Đã phát hành).
-- Cuối ngày kế toán: Tồn kho và lập hoá đơn → tab hộ → Hoá đơn chờ xuất (HĐ Kiot "Đã chuyển"), dòng đỏ = thiếu tồn → chọn mã app đề xuất / mã khác → Lưu
-- → sang Kiot xuất HĐĐT đúng danh mục như app → ~15 phút sau HĐ "Đã phát hành", tồn tự trừ theo bản đã sửa (không sửa = dòng gốc Kiot).
-- Sửa hàng (kể cả sau phát hành) sửa trên app trước; phát hành khi còn dòng đỏ chưa sửa → app gắn cờ. Bỏ nút nạp file / kiểm theo mã (VIEC 456–457). — Monsieur Claude

alter table public.kt_kiot_hoa_don add column if not exists e_tt text, add column if not exists e_so text, add column if not exists e_ngay timestamptz;
create index if not exists kt_kiot_hd_e_tt on public.kt_kiot_hoa_don (e_tt) where e_tt in ('Đã chuyển', 'Đã phát hành');

create or replace function public.kt_hkd_cn(p_cn text) returns text language sql immutable set search_path = public as $f$
  select case when kt_bo_dau(coalesce(p_cn, '')) ~* 'chanh tam' then 'CT' when kt_bo_dau(coalesce(p_cn, '')) ~* 'hien thuy' then 'HT' end
$f$;

-- bản hoá đơn đã sửa mã trên app (dong: [{ma_goc, ma, ten, sl}]) — trừ tồn theo bản này khi HĐ đã phát hành
create table if not exists public.kt_hkd_hd_sua (
  hoa_don_id bigint primary key, hkd text not null, dong jsonb not null, sau_ph boolean not null default false,
  sua_boi text, sua_luc timestamptz not null default now());
alter table public.kt_hkd_hd_sua enable row level security;
revoke all on public.kt_hkd_hd_sua from anon, authenticated;

-- Edge kt-kiot ghi trạng thái HĐĐT (chỉ service_role)
create or replace function public.kt_kiot_e_ghi(p_ds jsonb) returns int
 language plpgsql security definer set search_path = public as $f$
declare v_n int;
begin
  update kt_kiot_hoa_don h set e_tt = coalesce(d->>'e_tt', h.e_tt), e_so = coalesce(nullif(d->>'e_so', ''), h.e_so),
         e_ngay = coalesce(nullif(d->>'e_ngay', '')::timestamptz, h.e_ngay)
    from jsonb_array_elements(coalesce(p_ds, '[]')) d
   where h.id = (d->>'id')::bigint
     and (h.e_tt is distinct from coalesce(d->>'e_tt', h.e_tt) or h.e_so is distinct from coalesce(nullif(d->>'e_so', ''), h.e_so)
          or h.e_ngay is distinct from coalesce(nullif(d->>'e_ngay', '')::timestamptz, h.e_ngay));
  get diagnostics v_n = row_count; return v_n;
end $f$;
revoke all on function public.kt_kiot_e_ghi(jsonb) from public, anon, authenticated;
grant execute on function public.kt_kiot_e_ghi(jsonb) to service_role;

-- HĐ 2 hộ cần đọc chi tiết từng cái: đang "Đã chuyển" (chờ phát hành) hoặc đã phát hành mà chưa có số / ngày HĐĐT
create or replace function public.kt_kiot_e_can_so(p_toi_da int default 40) returns jsonb
 language sql stable security definer set search_path = public as $f$
  select coalesce(jsonb_agg(id), '[]') from (
    select id from kt_kiot_hoa_don where kt_hkd_cn(chi_nhanh) is not null and trang_thai in (1, 3)
       and (e_tt = 'Đã chuyển' or (e_tt = 'Đã phát hành' and (e_so is null or e_ngay is null) and ngay >= now() - interval '120 days'))
     order by (e_tt = 'Đã chuyển') desc, ngay desc limit p_toi_da) q
$f$;
revoke all on function public.kt_kiot_e_can_so(int) from public, anon, authenticated;
grant execute on function public.kt_kiot_e_can_so(int) to service_role;

-- mốc bán ra theo hộ: hết kỳ báo cáo hàng hoá cuối cùng đã nạp (03/12) — HĐĐT phát hành SAU mốc này trừ theo hoá đơn Kiot
create or replace function public.kt_hkd_moc_ban(p_hkd text) returns date language sql stable security definer set search_path = public as $f$
  select greatest(coalesce((select max(den) from kt_hkd_ban where hkd = p_hkd), '1900-01-01'), (kt_hkd_moc()->>'ngay')::date)
$f$;
revoke all on function public.kt_hkd_moc_ban(text) from public, anon, authenticated;

-- dòng xuất của 1 HĐ: bản sửa trên app nếu có, không thì dòng gốc Kiot (SL trên hoá đơn)
create or replace function public.kt_hkd_dong(p_id bigint, p_ct jsonb) returns jsonb language sql stable security definer set search_path = public as $f$
  select coalesce((select s.dong from kt_hkd_hd_sua s where s.hoa_don_id = p_id),
    (select coalesce(jsonb_agg(jsonb_build_object('ma_goc', upper(trim(x->>'ma')), 'ma', upper(trim(x->>'ma')), 'ten', x->>'ten', 'sl', coalesce((x->>'sl')::numeric, 0),
                                                  'nhom', x->>'nhom', 'gia', (x->>'gia')::numeric)), '[]')
       from jsonb_array_elements(coalesce(p_ct, '[]'::jsonb)) x))
$f$;
revoke all on function public.kt_hkd_dong(bigint, jsonb) from public, anon, authenticated;

create or replace function public.kt_hkd_ton(p_phien text, p_hkd text) returns jsonb
 language plpgsql stable security definer set search_path = public as $f$
declare m jsonb := kt_hkd_moc(); v_ky text; v_ngay date; v_mb date;
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  v_ky := m->>'ky'; v_ngay := (m->>'ngay')::date; v_mb := kt_hkd_moc_ban(p_hkd);
  return jsonb_build_object('moc', v_ngay, 'ky', v_ky, 'moc_ban', v_mb,
    'ton', (select coalesce(jsonb_agg(jsonb_build_object('ma', z.ma, 'ten', z.ten, 'nhom', z.nhom, 'dvt', z.dvt, 'gv', z.gv,
                    'dau', z.dau, 'nhap', z.nhap, 'ban', z.ban, 'co_dau', z.co_dau, 'nk', z.nk, 'gb', z.gb) order by z.ma), '[]') from (
        with x as (select upper(trim(ma)) ma, max(ten) ten, max(chung_loai) nhom, max(dvt) dvt,
                          coalesce(max(gia_nhap), case when sum(cuoi_sl) <> 0 then sum(cuoi_tien) / sum(cuoi_sl) end) gv, sum(cuoi_sl) dau
                     from kt_thue_xnt where hkd = p_hkd and ky = v_ky and coalesce(trim(ma), '') <> '' group by 1),
             n as (select upper(trim(ma)) ma, max(ten) ten, max(dvt) dvt, sum(sl) sl from kt_thue_hd
                    where hkd = p_hkd and chieu = 'vao' and ngay > v_ngay and coalesce(trim(ma), '') <> '' group by 1),
             -- bán ra = báo cáo hàng hoá (đến mốc) + HĐ Kiot đã phát hành HĐĐT sau mốc (bản sửa trên app nếu có)
             b0 as (select upper(trim(ma)) ma, ten, dvt, sl from kt_hkd_ban where hkd = p_hkd and tu > v_ngay and coalesce(trim(ma), '') <> ''
                    union all
                    select d->>'ma', d->>'ten', null, (d->>'sl')::numeric
                      from kt_kiot_hoa_don h cross join lateral jsonb_array_elements(kt_hkd_dong(h.id, h.chi_tiet)) d
                     where kt_hkd_cn(h.chi_nhanh) = p_hkd and h.trang_thai in (1, 3) and h.e_tt = 'Đã phát hành'
                       and (coalesce(h.e_ngay, h.ngay) at time zone 'Asia/Ho_Chi_Minh')::date > v_mb and coalesce(d->>'ma', '') <> ''),
             b as (select ma, max(ten) ten, max(dvt) dvt, sum(sl) sl from b0 group by 1),
             k as (select coalesce(x.ma, n.ma, b.ma) ma from x full join n on n.ma = x.ma full join b on b.ma = coalesce(x.ma, n.ma))
        select k.ma, coalesce(x.ten, n.ten, b.ten, kh.ten) ten, x.nhom, coalesce(x.dvt, n.dvt, b.dvt) dvt, round(coalesce(x.gv, 0)) gv,
               coalesce(x.dau, 0) dau, coalesce(n.sl, 0) nhap, coalesce(b.sl, 0) ban, x.ma is not null co_dau, kh.nhom nk, kh.gia_ban gb
          from k left join x on x.ma = k.ma left join n on n.ma = k.ma left join b on b.ma = k.ma
          left join lateral (select h.ten, h.nhom, h.gia_ban from kt_kiot_hang h where upper(h.ma) = k.ma limit 1) kh on true) z),
    'ky_ban', (select coalesce(jsonb_agg(jsonb_build_object('tu', tu, 'den', den) order by tu), '[]') from (select distinct tu, den from kt_hkd_ban where hkd = p_hkd) q));
end $f$;

-- hoá đơn chờ xuất (Đã chuyển) + đã phát hành sau mốc của 1 hộ
create or replace function public.kt_hkd_hd(p_phien text, p_hkd text) returns jsonb
 language plpgsql stable security definer set search_path = public as $f$
declare v_mb date;
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  v_mb := kt_hkd_moc_ban(p_hkd);
  return jsonb_build_object('moc_ban', v_mb, 'ds', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'ma', h.ma, 'ngay', h.ngay, 'khach', h.khach_ten, 'tong', h.tong,
        'e_tt', h.e_tt, 'e_so', h.e_so, 'e_ngay', h.e_ngay, 'dong', kt_hkd_dong(h.id, h.chi_tiet),
        'goc', (select coalesce(jsonb_agg(jsonb_build_object('ma', upper(trim(x->>'ma')), 'ten', x->>'ten', 'sl', coalesce((x->>'sl')::numeric, 0), 'nhom', x->>'nhom', 'gia', (x->>'gia')::numeric)), '[]')
                  from jsonb_array_elements(coalesce(h.chi_tiet, '[]'::jsonb)) x),
        'sua', (select jsonb_build_object('boi', s.sua_boi, 'luc', s.sua_luc, 'sau_ph', s.sau_ph) from kt_hkd_hd_sua s where s.hoa_don_id = h.id))
        order by h.e_tt, h.ngay desc), '[]')
      from kt_kiot_hoa_don h
     where kt_hkd_cn(h.chi_nhanh) = p_hkd and h.trang_thai in (1, 3)
       and (h.e_tt = 'Đã chuyển' or (h.e_tt = 'Đã phát hành' and (coalesce(h.e_ngay, h.ngay) at time zone 'Asia/Ho_Chi_Minh')::date > v_mb))));
end $f$;
revoke all on function public.kt_hkd_hd(text, text) from public;
grant execute on function public.kt_hkd_hd(text, text) to anon, authenticated;

-- lưu bản sửa mã của 1 HĐ (p_dong: [{ma_goc, ma, ten, sl}]); trùng hết dòng gốc → xoá bản sửa
create or replace function public.kt_hkd_luu_sua(p_phien text, p_hoa_don_id bigint, p_dong jsonb) returns text
 language plpgsql security definer set search_path = public as $f$
declare u kt_nguoi_dung; h kt_kiot_hoa_don; v_hkd text; v_goc boolean;
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  if coalesce(current_setting('kt.chi_xem', true), '') = '1' then raise exception 'Đang ở chế độ Xem như — chỉ xem'; end if;
  select * into h from kt_kiot_hoa_don where id = p_hoa_don_id; v_hkd := kt_hkd_cn(h.chi_nhanh);
  if h.id is null or v_hkd is null then raise exception 'Không phải hoá đơn của 2 hộ'; end if;
  if jsonb_typeof(p_dong) <> 'array' or jsonb_array_length(p_dong) = 0 then raise exception 'Hoá đơn không có dòng hàng'; end if;
  if exists (select 1 from jsonb_array_elements(p_dong) d where coalesce(trim(d->>'ma'), '') = '' or coalesce((d->>'sl')::numeric, 0) <= 0) then raise exception 'Dòng thiếu mã hoặc số lượng'; end if;
  select not exists (select 1 from jsonb_array_elements(p_dong) d where upper(trim(d->>'ma')) <> upper(trim(d->>'ma_goc'))) into v_goc;
  if v_goc then delete from kt_hkd_hd_sua where hoa_don_id = h.id;
  else
    insert into kt_hkd_hd_sua (hoa_don_id, hkd, dong, sau_ph, sua_boi) values (h.id, v_hkd,
      (select jsonb_agg(jsonb_build_object('ma_goc', upper(trim(d->>'ma_goc')), 'ma', upper(trim(d->>'ma')), 'ten', d->>'ten', 'sl', (d->>'sl')::numeric)) from jsonb_array_elements(p_dong) d),
      h.e_tt = 'Đã phát hành', u.ho_ten)
    on conflict (hoa_don_id) do update set dong = excluded.dong, sau_ph = excluded.sau_ph or kt_hkd_hd_sua.sau_ph, sua_boi = excluded.sua_boi, sua_luc = now();
  end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_hkd_hd_sua', h.id, case when v_goc then 'bo_sua' else 'sua_ma' end,
    jsonb_build_object('hd', h.ma, 'e_tt', h.e_tt, 'doi', (select jsonb_agg(d->>'ma_goc' || ' → ' || (d->>'ma')) from jsonb_array_elements(p_dong) d where upper(trim(d->>'ma')) <> upper(trim(d->>'ma_goc')))));
  return case when v_goc then 'goc' else 'sua' end;
end $f$;
revoke all on function public.kt_hkd_luu_sua(text, bigint, jsonb) from public;
grant execute on function public.kt_hkd_luu_sua(text, bigint, jsonb) to anon, authenticated;

-- bỏ hàm nạp / kiểm theo mã (kế toán không nạp file — VIEC 458)
drop function if exists public.kt_hkd_kiem_hd(text, text, text[]);
drop function if exists public.kt_hkd_nap_ban(text, text, date, date, text, jsonb, boolean);
drop function if exists public.kt_hkd_xoa_ban(text, text, date, date);

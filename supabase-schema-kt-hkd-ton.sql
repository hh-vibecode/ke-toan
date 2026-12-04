-- 04/12/2026 — KHO SỔ THUẾ 2 HKD (Chánh Tâm, Hiền Thủy) tách trang riêng, chỉ để KIỂM SOÁT TỒN (anh: "mục đích chính là kiểm soát tồn,
-- phần tạo đơn clear hết cho gọn" + "tách riêng hẳn ra tab riêng, không để chung với công ty, công ty có hoá đơn lập cùng MISA").
-- Tồn hiện tại = tồn mốc (file XNT quý 3 anh gửi lại 04/12, chốt 30/09/2026 — kt_thue_xnt ky mốc)
--              + nhập sau mốc (HĐ mua vào kt_thue_hd chieu 'vao')
--              − bán ra sau mốc (báo cáo "Tổng hợp hàng hoá bán ra" của phần mềm HĐ máy tính tiền, nạp theo kỳ → kt_hkd_ban).
-- Mốc đổi được qua kt_cai_dat 'hkd_ton_moc' {"ky":"2026-Q3","ngay":"2026-09-30"}. — Monsieur Claude

create table if not exists public.kt_hkd_ban (
  id bigserial primary key,
  hkd text not null check (hkd in ('CT', 'HT')),
  tu date not null, den date not null,
  ma text, ten text, dvt text, sl numeric not null default 0, tien numeric,
  ten_file text, nap_boi text, nap_luc timestamptz not null default now());
alter table public.kt_hkd_ban enable row level security;
revoke all on public.kt_hkd_ban from anon, authenticated;
create index if not exists kt_hkd_ban_hkd on public.kt_hkd_ban (hkd, tu);

insert into public.kt_cai_dat (khoa, gia_tri) values ('hkd_ton_moc', '{"ky":"2026-Q3","ngay":"2026-09-30"}')
  on conflict (khoa) do nothing;

create or replace function public.kt_hkd_moc() returns jsonb
 language sql stable security definer set search_path = public as $f$
  select coalesce((select gia_tri::jsonb from kt_cai_dat where khoa = 'hkd_ton_moc'), '{"ky":"2026-Q3","ngay":"2026-09-30"}'::jsonb)
$f$;
revoke all on function public.kt_hkd_moc() from public, anon, authenticated;

create or replace function public.kt_hkd_ton(p_phien text, p_hkd text) returns jsonb
 language plpgsql stable security definer set search_path = public as $f$
declare m jsonb := kt_hkd_moc(); v_ky text; v_ngay date;
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  v_ky := m->>'ky'; v_ngay := (m->>'ngay')::date;
  return jsonb_build_object('moc', v_ngay, 'ky', v_ky,
    'ton', (select coalesce(jsonb_agg(jsonb_build_object('ma', z.ma, 'ten', z.ten, 'nhom', z.nhom, 'dvt', z.dvt, 'gv', z.gv,
                    'dau', z.dau, 'nhap', z.nhap, 'ban', z.ban, 'co_dau', z.co_dau) order by z.ma), '[]') from (
        with x as (select upper(trim(ma)) ma, max(ten) ten, max(chung_loai) nhom, max(dvt) dvt,
                          coalesce(max(gia_nhap), case when sum(cuoi_sl) <> 0 then sum(cuoi_tien) / sum(cuoi_sl) end) gv, sum(cuoi_sl) dau
                     from kt_thue_xnt where hkd = p_hkd and ky = v_ky and coalesce(trim(ma), '') <> '' group by 1),
             n as (select upper(trim(ma)) ma, max(ten) ten, max(dvt) dvt, sum(sl) sl from kt_thue_hd
                    where hkd = p_hkd and chieu = 'vao' and ngay > v_ngay and coalesce(trim(ma), '') <> '' group by 1),
             b as (select upper(trim(ma)) ma, max(ten) ten, max(dvt) dvt, sum(sl) sl from kt_hkd_ban
                    where hkd = p_hkd and tu > v_ngay and coalesce(trim(ma), '') <> '' group by 1),
             k as (select coalesce(x.ma, n.ma, b.ma) ma from x full join n on n.ma = x.ma full join b on b.ma = coalesce(x.ma, n.ma))
        select k.ma, coalesce(x.ten, n.ten, b.ten, (select h.ten from kt_kiot_hang h where upper(h.ma) = k.ma limit 1)) ten, x.nhom,
               coalesce(x.dvt, n.dvt, b.dvt) dvt, round(coalesce(x.gv, 0)) gv, coalesce(x.dau, 0) dau, coalesce(n.sl, 0) nhap, coalesce(b.sl, 0) ban, x.ma is not null co_dau
          from k left join x on x.ma = k.ma left join n on n.ma = k.ma left join b on b.ma = k.ma) z),
    'ky_ban', (select coalesce(jsonb_agg(jsonb_build_object('tu', tu, 'den', den, 'ten_file', ten_file, 'nap_boi', nap_boi, 'nap_luc', nap_luc,
                    'so_dong', so_dong, 'sl', sl, 'tien', tien) order by tu), '[]') from (
        select tu, den, max(ten_file) ten_file, max(nap_boi) nap_boi, max(nap_luc) nap_luc, count(*) so_dong, sum(sl) sl, sum(tien) tien
          from kt_hkd_ban where hkd = p_hkd group by tu, den) q),
    'khong_ma', (select coalesce(jsonb_agg(jsonb_build_object('loai', loai, 'ngay', ngay, 'so_hd', so_hd, 'ten', ten, 'dvt', dvt, 'sl', sl, 'tien', tien) order by loai, ngay), '[]') from (
        select 'ban' loai, den ngay, to_char(tu, 'DD/MM') || ' → ' || to_char(den, 'DD/MM/YYYY') so_hd, ten, dvt, sl, tien
          from kt_hkd_ban where hkd = p_hkd and tu > v_ngay and coalesce(trim(ma), '') = ''
        union all
        select 'nhap', ngay, so_hd, ten, dvt, sl, thanh_tien from kt_thue_hd
         where hkd = p_hkd and chieu = 'vao' and ngay > v_ngay and coalesce(trim(ma), '') = '') q),
    'nhap', (select coalesce(jsonb_agg(jsonb_build_object('ngay', ngay, 'so_hd', so_hd, 'ma', upper(trim(ma)), 'ten', ten, 'sl', sl) order by ngay, so_hd), '[]')
               from kt_thue_hd where hkd = p_hkd and chieu = 'vao' and ngay > v_ngay and coalesce(trim(ma), '') <> ''));
end $f$;
revoke all on function public.kt_hkd_ton(text, text) from public;
grant execute on function public.kt_hkd_ton(text, text) to anon, authenticated;

-- nạp 1 kỳ báo cáo bán ra (đọc file trên máy, gửi các dòng). Kỳ không được trùng / chồng kỳ đã nạp (trừ khi p_thay = nạp lại đúng kỳ đó).
create or replace function public.kt_hkd_nap_ban(p_phien text, p_hkd text, p_tu date, p_den date, p_ten_file text, p_dong jsonb, p_thay boolean default false) returns int
 language plpgsql security definer set search_path = public as $f$
declare u kt_nguoi_dung; v_ngay date := (kt_hkd_moc()->>'ngay')::date; v_n int; v_cu int;
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  if coalesce(current_setting('kt.chi_xem', true), '') = '1' then raise exception 'Đang ở chế độ Xem như — chỉ xem'; end if;
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  if p_tu is null or p_den is null or p_den < p_tu then raise exception 'Không đọc được kỳ báo cáo (Từ ngày … Đến ngày …)'; end if;
  if p_tu <= v_ngay then raise exception 'Kỳ báo cáo phải bắt đầu SAU ngày chốt tồn đầu %', to_char(v_ngay, 'DD/MM/YYYY'); end if;
  if jsonb_typeof(p_dong) <> 'array' or jsonb_array_length(p_dong) = 0 then raise exception 'File không có dòng hàng'; end if;
  select count(*) into v_cu from kt_hkd_ban where hkd = p_hkd and tu = p_tu and den = p_den;
  if v_cu > 0 and not coalesce(p_thay, false) then raise exception 'Kỳ % → % đã nạp — chọn nạp lại để thay', to_char(p_tu, 'DD/MM/YYYY'), to_char(p_den, 'DD/MM/YYYY'); end if;
  if exists (select 1 from kt_hkd_ban where hkd = p_hkd and not (tu = p_tu and den = p_den) and tu <= p_den and den >= p_tu) then
    raise exception 'Kỳ % → % chồng lên kỳ đã nạp — mỗi ngày chỉ được nằm trong 1 file (tránh trừ tồn 2 lần)', to_char(p_tu, 'DD/MM/YYYY'), to_char(p_den, 'DD/MM/YYYY');
  end if;
  delete from kt_hkd_ban where hkd = p_hkd and tu = p_tu and den = p_den;
  insert into kt_hkd_ban (hkd, tu, den, ma, ten, dvt, sl, tien, ten_file, nap_boi)
  select p_hkd, p_tu, p_den, nullif(upper(trim(d->>'ma')), ''), left(d->>'ten', 500), left(d->>'dvt', 50), coalesce((d->>'sl')::numeric, 0), (d->>'tien')::numeric, left(p_ten_file, 200), u.ho_ten
    from jsonb_array_elements(p_dong) d where upper(coalesce(trim(d->>'ma'), '')) <> 'CK';
  get diagnostics v_n = row_count;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_hkd_ban', 0, case when v_cu > 0 then 'nap_lai' else 'nap' end,
    jsonb_build_object('hkd', p_hkd, 'tu', p_tu, 'den', p_den, 'file', p_ten_file, 'so_dong', v_n));
  return v_n;
end $f$;
revoke all on function public.kt_hkd_nap_ban(text, text, date, date, text, jsonb, boolean) from public;
grant execute on function public.kt_hkd_nap_ban(text, text, date, date, text, jsonb, boolean) to anon, authenticated;

create or replace function public.kt_hkd_xoa_ban(p_phien text, p_hkd text, p_tu date, p_den date) returns int
 language plpgsql security definer set search_path = public as $f$
declare u kt_nguoi_dung; v_n int;
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  if coalesce(current_setting('kt.chi_xem', true), '') = '1' then raise exception 'Đang ở chế độ Xem như — chỉ xem'; end if;
  delete from kt_hkd_ban where hkd = p_hkd and tu = p_tu and den = p_den;
  get diagnostics v_n = row_count;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_hkd_ban', 0, 'xoa', jsonb_build_object('hkd', p_hkd, 'tu', p_tu, 'den', p_den, 'so_dong', v_n));
  return v_n;
end $f$;
revoke all on function public.kt_hkd_xoa_ban(text, text, date, date) from public;
grant execute on function public.kt_hkd_xoa_ban(text, text, date, date) to anon, authenticated;

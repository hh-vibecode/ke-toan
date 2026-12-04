-- 04/12/2026 — ĐỐI CHIẾU CUỐI THÁNG tồn sổ thuế 2 HKD (luồng anh chốt): kế toán kéo 2 file xuất từ mục Hoá đơn điện tử trên Kiot (Danh sách hoá đơn + Tổng hợp hàng hoá)
-- vào tab hộ → app so từng HĐ (số HĐĐT, tiền) + từng mã (SL) với hoá đơn đã phát hành trên app → sửa lệch → Chốt tồn: SL bán theo file thành bán ra chuẩn của kỳ
-- (kt_hkd_ban), mốc bán ra dời tới hết kỳ — sau mốc app lại trừ theo HĐ Kiot đã phát hành. Kỳ chốt phải bắt đầu ngay sau mốc hiện tại (không hở, không chồng). — Monsieur Claude

-- hoá đơn đã phát hành trên app trong 1 khoảng (theo ngày phát hành HĐĐT)
create or replace function public.kt_hkd_hd_ky(p_phien text, p_hkd text, p_tu date, p_den date) returns jsonb
 language plpgsql stable security definer set search_path = public as $f$
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  return jsonb_build_object('moc_ban', kt_hkd_moc_ban(p_hkd), 'ds', (select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'ma', h.ma, 'e_so', h.e_so, 'e_ngay', h.e_ngay, 'tong', h.tong,
      'dong', kt_hkd_dong(h.id, h.chi_tiet), 'sua', exists (select 1 from kt_hkd_hd_sua s where s.hoa_don_id = h.id)) order by h.e_so), '[]')
    from kt_kiot_hoa_don h where kt_hkd_cn(h.chi_nhanh) = p_hkd and h.trang_thai in (1, 3) and h.e_tt = 'Đã phát hành'
      and (coalesce(h.e_ngay, h.ngay) at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den));
end $f$;
revoke all on function public.kt_hkd_hd_ky(text, text, date, date) from public;
grant execute on function public.kt_hkd_hd_ky(text, text, date, date) to anon, authenticated;

-- chốt tồn kỳ: lưu SL bán theo file Tổng hợp hàng hoá (bỏ dòng CK)
create or replace function public.kt_hkd_chot(p_phien text, p_hkd text, p_tu date, p_den date, p_ten_file text, p_dong jsonb) returns int
 language plpgsql security definer set search_path = public as $f$
declare u kt_nguoi_dung; v_mb date; v_n int;
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  if coalesce(current_setting('kt.chi_xem', true), '') = '1' then raise exception 'Đang ở chế độ Xem như — chỉ xem'; end if;
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  v_mb := kt_hkd_moc_ban(p_hkd);
  if p_tu is distinct from v_mb + 1 then raise exception 'Kỳ chốt phải bắt đầu từ % (ngay sau kỳ đã chốt) — file đang từ %', to_char(v_mb + 1, 'DD/MM/YYYY'), to_char(p_tu, 'DD/MM/YYYY'); end if;
  if p_den is null or p_den < p_tu or p_den > (now() at time zone 'Asia/Ho_Chi_Minh')::date then raise exception 'Kỳ chốt không hợp lệ'; end if;
  if jsonb_typeof(p_dong) <> 'array' or jsonb_array_length(p_dong) = 0 then raise exception 'File không có dòng hàng'; end if;
  insert into kt_hkd_ban (hkd, tu, den, ma, ten, dvt, sl, tien, ten_file, nap_boi)
  select p_hkd, p_tu, p_den, nullif(upper(trim(d->>'ma')), ''), left(d->>'ten', 500), left(d->>'dvt', 50), coalesce((d->>'sl')::numeric, 0), (d->>'tien')::numeric, left(p_ten_file, 200), u.ho_ten
    from jsonb_array_elements(p_dong) d where upper(coalesce(trim(d->>'ma'), '')) <> 'CK';
  get diagnostics v_n = row_count;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_hkd_ban', 0, 'chot_ton', jsonb_build_object('hkd', p_hkd, 'tu', p_tu, 'den', p_den, 'file', p_ten_file, 'so_dong', v_n));
  return v_n;
end $f$;
revoke all on function public.kt_hkd_chot(text, text, date, date, text, jsonb) from public;
grant execute on function public.kt_hkd_chot(text, text, date, date, text, jsonb) to anon, authenticated;

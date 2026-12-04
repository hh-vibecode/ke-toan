-- 04/12/2026 anh: "hoá đơn kéo vào để đo tồn cho kế toán ở chỗ nào … đo để xem có được xuất HĐĐT không chứ" → TRƯỚC khi xuất HĐĐT, kế toán nhập mã hoá đơn Kiot
-- (1 hoặc nhiều mã) ở tab hộ (Tồn kho và lập hoá đơn) → trả dòng hàng (SL trừ phần đã trả) để trang so với tồn sổ thuế hiện tại: đủ / thiếu từng mã. Chỉ đọc. — Monsieur Claude
create or replace function public.kt_hkd_kiem_hd(p_phien text, p_hkd text, p_ma text[]) returns jsonb
 language plpgsql stable security definer set search_path = public as $f$
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  if p_hkd not in ('CT', 'HT') then raise exception 'Đơn vị không hợp lệ'; end if;
  if coalesce(cardinality(p_ma), 0) = 0 or cardinality(p_ma) > 50 then raise exception 'Nhập 1 – 50 mã hoá đơn'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('hd', h.ma, 'ngay', (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'cn', h.chi_nhanh, 'tt', h.trang_thai_ten,
            'dung_ho', case p_hkd when 'CT' then h.chi_nhanh ilike '%chánh tâm%' else h.chi_nhanh ilike '%hiền thủy%' end,
            'dong', (select coalesce(jsonb_agg(jsonb_build_object('ma', upper(trim(x->>'ma')), 'ten', x->>'ten', 'sl', coalesce((x->>'sl')::numeric, 0) - coalesce((x->>'sl_tra')::numeric, 0))), '[]')
                       from jsonb_array_elements(coalesce(h.chi_tiet, '[]'::jsonb)) x)) order by h.ma), '[]')
            from kt_kiot_hoa_don h where h.ma = any(select upper(trim(m)) from unnest(p_ma) m));
end $f$;
revoke all on function public.kt_hkd_kiem_hd(text, text, text[]) from public;
grant execute on function public.kt_hkd_kiem_hd(text, text, text[]) to anon, authenticated;

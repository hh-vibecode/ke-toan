-- 14/12/2026 kế toán: "cần xoá báo giá, không xoá được, để update cái mới" — trước chỉ có ✕ xoá từng dòng (NCC 627 sản phẩm).
-- → xoá nhiều sản phẩm báo giá 1 lệnh (tick chọn / cả báo giá 1 NCC). Xoá mềm (da_xoa) như kt_bg_xoa, ghi nhật ký. — Monsieur Claude
create or replace function public.kt_bg_xoa_ds(p_phien text, p_ids bigint[])
returns integer language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; n int;
begin
  u := kt_chan(p_phien, 'ncc', true);
  if p_ids is null or cardinality(p_ids) = 0 then return 0; end if;
  if cardinality(p_ids) > 5000 then raise exception 'Tối đa 5000 sản phẩm / lần'; end if;
  update kt_bao_gia set da_xoa = true, sua_boi = coalesce(u.ho_ten, u.ten_dang_nhap), sua_luc = now()
   where not da_xoa and id = any(p_ids);
  get diagnostics n = row_count;
  perform kt_ghi_nhat_ky(coalesce(u.ho_ten, u.ten_dang_nhap), 'kt_bao_gia', null, 'xoa', jsonb_build_object('so_dong', n, 'ids', to_jsonb(p_ids)));
  return n;
end $$;
revoke all on function public.kt_bg_xoa_ds(text, bigint[]) from public;
grant execute on function public.kt_bg_xoa_ds(text, bigint[]) to anon, authenticated;
notify pgrst, 'reload schema';

-- 08/12/2026 kế toán: "khi up bảng chi phí lên, có chi phí có thuế VAT và không thuế VAT → bổ sung cột thuế VAT để hệ thống tự tách ra ở sổ thuế VAT".
-- kt_lo_nk_cp: + tien_vat (VAT đầu vào của khoản: so_tien vẫn là tiền TRƯỚC thuế, tính giá vốn) + so_hd (số HĐ trên bảng kê — để chống tính 2 lần với HĐ MISA).
-- Khoản loại 'vat_nk' (thuế GTGT hàng nhập khẩu theo tờ khai) thì chính so_tien là VAT. Sổ VAT (kt_so_vat) thêm nguồn 'nk'.
-- Không tính 2 lần: khoản đã nối phiếu chi có VAT / có HĐ MISA gắn → đã ở 'khac' / 'vao'; số HĐ trùng HĐ MISA đầu vào → đã ở 'vao' (cờ trung, trang không cộng). — Monsieur Claude
alter table kt_lo_nk_cp add column if not exists tien_vat numeric, add column if not exists so_hd text;

create or replace function public.kt_luu_lo_nk_cp(p_phien text, p_dong jsonb)
 returns bigint language plpgsql security definer set search_path to 'public' as $function$
declare u kt_nguoi_dung; v_id bigint := (p_dong->>'id')::bigint; v_lo bigint := (p_dong->>'lo_id')::bigint; v_chi bigint := nullif(p_dong->>'chi_id', '')::bigint;
  v_vat numeric := nullif(p_dong->>'tien_vat', '')::numeric;
begin
  u := kt_chan(p_phien, 'ncc', true);
  if v_id is not null then select lo_id into v_lo from kt_lo_nk_cp where id = v_id and not da_xoa; if v_lo is null then raise exception 'Không thấy khoản chi phí'; end if; end if;
  if not exists (select 1 from kt_lo_nk where id = v_lo and not da_xoa) then raise exception 'Không thấy hồ sơ nhập khẩu'; end if;
  if not (nullif(p_dong->>'so_tien', '')::numeric >= 0) then raise exception 'Nhập số tiền'; end if;
  if v_vat is not null and v_vat < 0 then raise exception 'Tiền thuế VAT không âm'; end if;
  if v_chi is not null and not exists (select 1 from kt_chi where id = v_chi and not da_xoa) then raise exception 'Không thấy phiếu chi PC%', lpad(v_chi::text, 6, '0'); end if;
  if v_id is null then
    insert into kt_lo_nk_cp (lo_id, loai, noi_dung, so_tien, tinh_gv, chi_id, ngay, ghi_chu, tao_boi, don_vi_nhan, tien_vat, so_hd)
    values (v_lo, coalesce(nullif(p_dong->>'loai', ''), 'khac'), nullif(trim(p_dong->>'noi_dung'), ''), (p_dong->>'so_tien')::numeric,
      coalesce((p_dong->>'tinh_gv')::boolean, true), v_chi, nullif(p_dong->>'ngay', '')::date, nullif(trim(p_dong->>'ghi_chu'), ''), u.ho_ten, nullif(trim(p_dong->>'don_vi_nhan'), ''),
      nullif(v_vat, 0), nullif(trim(p_dong->>'so_hd'), '')) returning id into v_id;
  else
    update kt_lo_nk_cp set loai = coalesce(nullif(p_dong->>'loai', ''), loai), noi_dung = nullif(trim(p_dong->>'noi_dung'), ''), so_tien = (p_dong->>'so_tien')::numeric,
      tinh_gv = coalesce((p_dong->>'tinh_gv')::boolean, tinh_gv), chi_id = v_chi, ngay = nullif(p_dong->>'ngay', '')::date, ghi_chu = nullif(trim(p_dong->>'ghi_chu'), ''), don_vi_nhan = nullif(trim(p_dong->>'don_vi_nhan'), ''),
      tien_vat = case when p_dong ? 'tien_vat' then nullif(v_vat, 0) else tien_vat end, so_hd = case when p_dong ? 'so_hd' then nullif(trim(p_dong->>'so_hd'), '') else so_hd end,
      sua_boi = u.ho_ten, sua_luc = now() where id = v_id;
  end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_lo_nk_cp', v_id, case when (p_dong->>'id') is null then 'them' else 'sua' end, p_dong);
  return v_id;
end $function$;

-- 2 khoản thuế GTGT hàng NK của NK-2026-01 (tờ khai 108850367510 / 108850371930) đang loại 'khac' → 'vat_nk' để vào sổ VAT
update kt_lo_nk_cp set loai = 'vat_nk' where not da_xoa and loai = 'khac' and not tinh_gv and noi_dung ~* '^thuế gtgt hàng nk';

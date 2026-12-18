-- 18/12/2026 — Két TM lệch Kiot (kế toán báo). Monsieur Claude
-- Nguyên nhân: lần thanh toán NCC nước ngoài #22 (trung gian chuyển ngày 30/09, quy đổi lệch phiếu chi 1 đ) tạo 11/12 với
-- Nguồn tiền = tài khoản nhưng KHÔNG gắn phiếu chi → tự trừ số dư lần 2; khoản này đã chi bằng PC000366 (két, 30/09, đã khớp Kiot).
-- 11/12–16/12 trừ thừa ở VCB CN …1991, từ 16/12 (đổi nguồn sang két) trừ thừa ở KÉT TIỀN MẶT.
-- (1) Gắn #22 vào PC000366 → kt_v_bien_dong bỏ dòng trừ của #22; phân bổ PO 24 / 78 giữ nguyên (PO không gắn PC000366).
-- (2) kt_tt_nn_luu: có Nguồn tiền mà chưa gắn phiếu chi, tài khoản đó đã có phiếu chi đã chi cùng số (±1.000 đ, ±10 ngày, chưa gắn lần thanh toán khác)
--     → báo TRUNG_PC để trang hỏi: gắn vào phiếu chi đó hay vẫn lưu riêng (p_dong.bo_trung = true).

update kt_tt_nn set chi_id = 366, sua_boi = 'Hệ thống', sua_luc = now() where id = 22 and chi_id is null and tk_id = 15;
select kt_ghi_nhat_ky('Hệ thống', 'kt_tt_nn', 22, 'sua', jsonb_build_object('chi_id', 366, 'ly_do', 'Gắn phiếu chi PC000366 (cùng lần chi 30/09) — trước đó trừ số dư 2 lần'));

CREATE OR REPLACE FUNCTION public.kt_tt_nn_luu(p_phien text, p_dong jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung; v bigint := nullif(p_dong->>'id', '')::bigint; pb jsonb; tong numeric := coalesce(nullif(p_dong->>'so_tien_nt', '')::numeric, 0);
  v_te text := coalesce(nullif(p_dong->>'tien_te', ''), 'CNY'); v_pte text := nullif(p_dong->>'pb_tien_te', ''); v_pty numeric := nullif(p_dong->>'pb_ty_gia', '')::numeric;
  v_tg bigint := nullif(p_dong->>'tg_ncc_id', '')::bigint;
  v_tk bigint := nullif(p_dong->>'tk_id', '')::bigint; v_ngay date := coalesce(nullif(p_dong->>'ngay', '')::date, current_date);
  v_vnd numeric; c record;
begin
  u := kt_chan(p_phien, 'ncc', true);
  if tong <= 0 then raise exception 'Nhập số tiền nguyên tệ'; end if;
  if nullif(p_dong->>'ty_gia', '') is not null and (p_dong->>'ty_gia')::numeric <= 0 then raise exception 'Tỷ giá phải lớn hơn 0'; end if;
  if v_tg is not null and not exists (select 1 from kt_ncc where id = v_tg and loai = 'trung_gian' and not da_xoa) then raise exception 'Đơn vị trung gian không hợp lệ'; end if;
  -- 18/12: chặn trừ số dư 2 lần khi khoản chuyển đã có phiếu chi
  if v_tk is not null and nullif(p_dong->>'chi_id', '') is null and coalesce((p_dong->>'bo_trung')::boolean, false) = false then
    v_vnd := case when v_te = 'VND' then tong when nullif(p_dong->>'ty_gia', '')::numeric > 0 then round(tong * (p_dong->>'ty_gia')::numeric) end;
    if v_vnd is not null then
      select ch.id, ch.ngay_tt, ch.so_tien into c from kt_chi ch
       where not ch.da_xoa and ch.trang_thai = 'da_tt' and ch.tai_khoan_id = v_tk and abs(ch.so_tien - v_vnd) <= 1000 and abs(ch.ngay_tt - v_ngay) <= 10
         and not exists (select 1 from kt_tt_nn t where t.chi_id = ch.id and not t.da_xoa and t.id is distinct from v)
       order by abs(ch.so_tien - v_vnd), abs(ch.ngay_tt - v_ngay) limit 1;
      if found then raise exception 'TRUNG_PC:%:%:%', c.id, c.ngay_tt, c.so_tien; end if;
    end if;
  end if;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('ncc_id', nullif(e->>'ncc_id', '')::bigint, 'ncc_ten', e->>'ncc_ten', 'po_id', nullif(e->>'po_id', '')::bigint,
           'so_tien_nt', (e->>'so_tien_nt')::numeric, 'ghi_chu', nullif(btrim(e->>'ghi_chu'), ''), 'ngay', nullif(e->>'ngay', ''), 'xn_boi', nullif(e->>'xn_boi', '')))), '[]') into pb
    from jsonb_array_elements(coalesce(p_dong->'phan_bo', '[]')) e where coalesce(nullif(e->>'so_tien_nt', '')::numeric, 0) > 0;
  if exists (select 1 from jsonb_array_elements(pb) e where e->>'ncc_id' is null) then raise exception 'Mỗi dòng phân bổ chọn nhà cung cấp'; end if;
  if v_pte is null or v_pte = v_te then v_pte := null; v_pty := null;
  elsif coalesce(v_pty, 0) <= 0 then raise exception 'Nhập tỷ giá đổi % sang % để phân bổ', v_te, v_pte; end if;
  if (select coalesce(sum((e->>'so_tien_nt')::numeric), 0) from jsonb_array_elements(pb) e) > round(tong * coalesce(v_pty, 1), 2) + 0.01 then raise exception 'Tổng phân bổ lớn hơn số tiền chuyển%', case when v_pty is not null then ' (đã quy đổi sang ' || v_pte || ')' else '' end; end if;
  if v is null then
    insert into kt_tt_nn (ngay, tk_id, chi_id, ben_nhan, tien_te, so_tien_nt, ty_gia, phi, phan_bo, ghi_chu, tao_boi, pb_tien_te, pb_ty_gia, phi_tk_id, tg_ncc_id)
    values (v_ngay, v_tk, nullif(p_dong->>'chi_id', '')::bigint, nullif(btrim(p_dong->>'ben_nhan'), ''),
      coalesce(nullif(p_dong->>'tien_te', ''), 'CNY'), tong, nullif(p_dong->>'ty_gia', '')::numeric, nullif(p_dong->>'phi', '')::numeric, pb, nullif(btrim(p_dong->>'ghi_chu'), ''), u.ho_ten, v_pte, v_pty, nullif(p_dong->>'phi_tk_id', '')::bigint, v_tg)
    returning id into v;
  else
    update kt_tt_nn set ngay = coalesce(nullif(p_dong->>'ngay', '')::date, ngay), tk_id = v_tk, chi_id = nullif(p_dong->>'chi_id', '')::bigint,
      ben_nhan = nullif(btrim(p_dong->>'ben_nhan'), ''), tien_te = coalesce(nullif(p_dong->>'tien_te', ''), tien_te), so_tien_nt = tong, ty_gia = nullif(p_dong->>'ty_gia', '')::numeric,
      phi = nullif(p_dong->>'phi', '')::numeric, phi_tk_id = nullif(p_dong->>'phi_tk_id', '')::bigint, phan_bo = pb, pb_tien_te = v_pte, pb_ty_gia = v_pty, ghi_chu = nullif(btrim(p_dong->>'ghi_chu'), ''),
      tg_ncc_id = case when p_dong ? 'tg_ncc_id' then v_tg else tg_ncc_id end, sua_boi = u.ho_ten, sua_luc = now()
     where id = v and not da_xoa;
    if not found then raise exception 'Không thấy lần thanh toán'; end if;
  end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_tt_nn', v, case when p_dong->>'id' is null then 'them' else 'sua' end, p_dong - 'bo_trung');
  return v;
end $function$;

-- (3) Nghi trùng (kt_tt_nn_ds): lệch < 1 đ → ≤ 1.000 đ (PCTG000022 lệch 1 đ do làm tròn tỷ giá nên không bị báo)
CREATE OR REPLACE FUNCTION public.kt_tt_nn_ds(p_phien text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'ncc');
  return coalesce((select jsonb_agg(to_jsonb(t) - 'da_xoa' || jsonb_build_object('phan_bo', (select coalesce(jsonb_agg(x || jsonb_build_object('ncc_loai', (select loai from kt_ncc where id = nullif(x->>'ncc_id', '')::bigint))), '[]') from jsonb_array_elements(coalesce(t.phan_bo, '[]')) x)) || jsonb_build_object('tk', (select ten from kt_tai_khoan where id = t.tk_id), 'tk_loai', (select loai from kt_tai_khoan where id = t.tk_id), 'vay_ten', (select ten from kt_vay where id = t.vay_id and not da_xoa),
      'ra', kt_tt_nn_ra(t),
      'chi', (select jsonb_build_object('id', c.id, 'so_tien', c.so_tien, 'tt', c.trang_thai, 'ngay', c.ngay_tt) from kt_chi c where c.id = t.chi_id and not c.da_xoa),
      'nghi_trung', case when t.chi_id is null and t.tk_id is not null and kt_tt_nn_ra(t) > 0 then (select jsonb_agg(jsonb_build_object('id', c.id, 'ngay', c.ngay_tt, 'nd', left(c.noi_dung, 80)) order by abs(c.ngay_tt - t.ngay))
          from kt_chi c where not c.da_xoa and c.trang_thai = 'da_tt' and c.tai_khoan_id = t.tk_id and c.ngay_tt between t.ngay - 10 and t.ngay + 10
           and abs(c.so_tien - kt_tt_nn_ra(t)) <= 1000 and not exists (select 1 from kt_tt_nn o where o.chi_id = c.id and not o.da_xoa)) end) order by t.ngay desc, t.id desc)
    from kt_tt_nn t where not t.da_xoa), '[]');
end $function$;

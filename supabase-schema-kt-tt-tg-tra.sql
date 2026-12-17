-- 17/12/2026 (VIEC 502) — Trả công nợ ĐƠN VỊ TRUNG GIAN tại hồ sơ đối tác (anh: "a Tấn chưa thanh toán lại cho anh ấy nhưng không thấy ghi nhận công nợ"
-- + "thêm nút thanh toán thủ công để ghi nhận trả 1 cục tiền, giống Kiot"). Lần thanh toán trung gian để trống tài khoản (trung gian đi tiền trước, VIEC 476) = 1 khoản
-- phải trả trung gian; trả bằng phiếu chi lập tại hồ sơ (kt_tt_lap, cùng luật duyệt) → kt_tt_khoan loại 'tg' trỏ về lần chuyển (tt_id). Chạy lại được. — Monsieur Claude
alter table kt_tt_khoan add column if not exists tt_id bigint references kt_tt_nn(id);
alter table kt_tt_khoan drop constraint if exists kt_tt_khoan_loai_check;
alter table kt_tt_khoan add constraint kt_tt_khoan_loai_check check (loai = any (array['po','cp','lo','tg']));
create index if not exists kt_tt_khoan_tt_idx on kt_tt_khoan (tt_id) where tt_id is not null;

CREATE OR REPLACE FUNCTION public.kt_tt_lap(p_phien text, p_dong jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung; n kt_ncc; ph jsonb := coalesce(p_dong->'phieu', '{}'); v_ncc bigint := nullif(p_dong->>'ncc_id', '')::bigint;
  v_id bigint; v_tien numeric := nullif(ph->>'so_tien', '')::numeric; v_kh numeric; v_nh numeric; e jsonb; v_ngay date := coalesce(nullif(ph->>'ngay', '')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  u := kt_chan(p_phien, 'ncc', true);
  select * into n from kt_ncc where id = v_ncc and not da_xoa;
  if n.id is null then raise exception 'Không thấy đối tác'; end if;
  if coalesce(v_tien, 0) <= 0 then raise exception 'Số tiền thanh toán phải lớn hơn 0'; end if;
  if jsonb_array_length(coalesce(p_dong->'khoan', '[]')) + jsonb_array_length(coalesce(p_dong->'nhap', '[]')) = 0 then raise exception 'Chọn ít nhất 1 khoản công nợ'; end if;
  select coalesce(sum((x->>'vnd')::numeric), 0) into v_kh from jsonb_array_elements(coalesce(p_dong->'khoan', '[]')) x;
  select coalesce(sum((x->>'so_tien')::numeric), 0) into v_nh from jsonb_array_elements(coalesce(p_dong->'nhap', '[]')) x;
  if abs(v_kh + v_nh - v_tien) > 1 then raise exception 'Tổng các khoản (% đ) khác số tiền phiếu chi (% đ)', round(v_kh + v_nh), round(v_tien); end if;
  for e in select * from jsonb_array_elements(coalesce(p_dong->'khoan', '[]')) loop
    if e->>'loai' not in ('po','cp','lo','tg') or coalesce((e->>'so_tien')::numeric, 0) <= 0 then raise exception 'Khoản thanh toán không hợp lệ'; end if;
    if e->>'loai' in ('po','cp') and not exists (select 1 from kt_po p where p.id = (e->>'po_id')::bigint and not p.da_xoa) then raise exception 'Không thấy PO của khoản thanh toán'; end if;
    if e->>'loai' = 'po' and not exists (select 1 from kt_po p where p.id = (e->>'po_id')::bigint and p.ncc_id = v_ncc) then raise exception 'PO không thuộc nhà cung cấp này'; end if;
    if e->>'loai' = 'cp' and not exists (select 1 from kt_po p, jsonb_array_elements(p.chi_phi) z where p.id = (e->>'po_id')::bigint and z->>'k' = e->>'cp_k' and nullif(z->>'dvn_id', '')::bigint = v_ncc) then
      raise exception 'Dòng chi phí không còn chọn đơn vị này làm Đơn vị nhận tiền (PO đã sửa?) — tải lại trang'; end if;
    if e->>'loai' = 'tg' and not exists (select 1 from kt_tt_nn t where t.id = (e->>'tt_id')::bigint and not t.da_xoa and t.tg_ncc_id = v_ncc and t.tk_id is null and t.chi_id is null) then
      raise exception 'Lần chuyển % không còn là công nợ của đơn vị trung gian này (đã chọn tài khoản trả / đã xoá?) — tải lại trang', e->>'tt_id'; end if;
    if e->>'loai' = 'lo' and not exists (select 1 from kt_lo_nk l where l.id = (e->>'lo_id')::bigint and l.dv_vc_id = v_ncc and not l.da_xoa) then raise exception 'Lô hàng không còn chọn đơn vị vận chuyển này'; end if;
  end loop;
  -- phiếu chi trên Thu–Chi: cùng luật duyệt (tự chi khi có quyền, còn lại thành đề nghị chờ duyệt)
  v_id := kt_luu_chi(p_phien, jsonb_strip_nulls(jsonb_build_object('noi_dung', ph->>'noi_dung', 'so_tien', v_tien, 'ngay_de_nghi', v_ngay, 'ngay_su_dung', v_ngay,
    'bo_phan_id', nullif(ph->>'bo_phan_id', ''), 'thu_huong_ten', ph->>'thu_huong_ten', 'thu_huong_nh', ph->>'thu_huong_nh', 'thu_huong_stk', ph->>'thu_huong_stk',
    'noi_dung_ck', ph->>'noi_dung_ck', 'ghi_chu', ph->>'ghi_chu', 'loai_id', nullif(ph->>'loai_id', ''), 'tai_khoan_id', nullif(ph->>'tai_khoan_id', ''),
    'trang_thai', nullif(ph->>'trang_thai', ''), 'ngay_tt', case when ph->>'trang_thai' = 'da_tt' then v_ngay end, 'nguoi_nhan_tien', ph->>'nguoi_nhan_tien')));
  insert into kt_ncc_gan (bang, dong_id, ncc_id, tao_boi) values ('chi', v_id, v_ncc, u.ho_ten)
    on conflict (bang, dong_id) do update set ncc_id = excluded.ncc_id, ho_so_id = null, tao_boi = excluded.tao_boi, tao_luc = now();
  insert into kt_tt_khoan (chi_id, ncc_id, loai, po_id, cp_k, lo_id, tt_id, te, so_tien, vnd, tao_boi)
    select v_id, v_ncc, x->>'loai', nullif(x->>'po_id', '')::bigint, nullif(x->>'cp_k', ''), nullif(x->>'lo_id', '')::bigint, nullif(x->>'tt_id', '')::bigint, coalesce(nullif(x->>'te', ''), 'VND'), (x->>'so_tien')::numeric, round((x->>'vnd')::numeric), u.ho_ten
      from jsonb_array_elements(coalesce(p_dong->'khoan', '[]')) x;
  if jsonb_array_length(coalesce(p_dong->'nhap', '[]')) > 0 then
    perform kt_ncc_phan_bo_luu(p_phien, v_ncc, 'chi', v_id, p_dong->'nhap');
  end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_tt_khoan', v_id, 'thanh_toan_doi_tac', p_dong);
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_tt_khoan_ds(p_phien text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'ncc');
  return coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'chi_id', k.chi_id, 'ncc_id', k.ncc_id, 'loai', k.loai, 'po_id', k.po_id, 'cp_k', k.cp_k, 'lo_id', k.lo_id, 'tt_id', k.tt_id,
      'te', k.te, 'so_tien', k.so_tien, 'vnd', k.vnd, 'ghi_chu', k.ghi_chu, 'tao_boi', k.tao_boi, 'tao_luc', k.tao_luc,
      'tt', c.trang_thai, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'chi_tien', c.so_tien, 'tk', (select ten from kt_tai_khoan where id = c.tai_khoan_id)) order by k.id desc)
    from kt_tt_khoan k join kt_chi c on c.id = k.chi_id and not c.da_xoa), '[]');
end $function$;

-- Lần chuyển đã có phiếu chi trả trung gian thì KHÔNG cho chọn thêm tài khoản nguồn (tránh trừ tiền 2 lần)
create or replace function kt_tt_nn_chan_tra_2_lan() returns trigger language plpgsql set search_path = public as $$
begin
  if new.tk_id is not null and old.tk_id is null and exists (select 1 from kt_tt_khoan k join kt_chi c on c.id = k.chi_id and not c.da_xoa where k.tt_id = new.id) then
    raise exception 'Lần chuyển % đã trả trung gian bằng phiếu chi ở hồ sơ đơn vị trung gian — không chọn thêm tài khoản nguồn (sẽ trừ tiền 2 lần)', 'PCTG' || lpad(new.id::text, 6, '0');
  end if;
  return new;
end $$;
drop trigger if exists kt_tt_nn_chan_tra_2_lan on kt_tt_nn;
create trigger kt_tt_nn_chan_tra_2_lan before update of tk_id on kt_tt_nn for each row execute function kt_tt_nn_chan_tra_2_lan();

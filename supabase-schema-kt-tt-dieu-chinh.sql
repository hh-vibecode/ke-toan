-- 17/12/2026 (VIEC 503) — ĐIỀU CHỈNH CÔNG NỢ tại hồ sơ đối tác (anh: "thêm cả nút điều chỉnh công nợ nữa để clear các khoản lúc chưa có app").
-- Ghi 1 khoản (PO / chi phí PO / phí lô / trung gian đi tiền trước) là ĐÃ TRẢ mà KHÔNG lập phiếu chi, KHÔNG trừ số dư tài khoản nào
-- (tiền đã trả ngoài app / trước khi có app). Dòng kt_tt_khoan chi_id trống + dieu_chinh = true, bắt buộc lý do; xoá được cả lần (dc_nhom). Chạy lại được. — Monsieur Claude
alter table kt_tt_khoan alter column chi_id drop not null;
alter table kt_tt_khoan add column if not exists dieu_chinh boolean not null default false;
alter table kt_tt_khoan add column if not exists ngay date;
alter table kt_tt_khoan add column if not exists dc_nhom bigint;
alter table kt_tt_khoan drop constraint if exists kt_tt_khoan_dc_check;
alter table kt_tt_khoan add constraint kt_tt_khoan_dc_check check (chi_id is not null or (dieu_chinh and ngay is not null and dc_nhom is not null));

create or replace function kt_tt_dieu_chinh(p_phien text, p_dong jsonb) returns bigint language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; n kt_ncc; v_ncc bigint := nullif(p_dong->>'ncc_id', '')::bigint; e jsonb; v_nhom bigint;
  v_ngay date := coalesce(nullif(p_dong->>'ngay', '')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date); v_ly text := trim(coalesce(p_dong->>'ly_do', ''));
begin
  u := kt_chan(p_phien, 'ncc', true);
  select * into n from kt_ncc where id = v_ncc and not da_xoa;
  if n.id is null then raise exception 'Không thấy đối tác'; end if;
  if n.kiot_id is not null then raise exception 'Nhà cung cấp theo Kiot: điều chỉnh công nợ trên Kiot'; end if;
  if v_ly = '' then raise exception 'Nhập lý do điều chỉnh'; end if;
  if jsonb_array_length(coalesce(p_dong->'khoan', '[]')) = 0 then raise exception 'Chọn ít nhất 1 khoản công nợ'; end if;
  for e in select * from jsonb_array_elements(p_dong->'khoan') loop
    if e->>'loai' not in ('po','cp','lo','tg') or coalesce((e->>'so_tien')::numeric, 0) <= 0 then raise exception 'Khoản điều chỉnh không hợp lệ'; end if;
    if e->>'loai' = 'po' and not exists (select 1 from kt_po p where p.id = (e->>'po_id')::bigint and p.ncc_id = v_ncc and not p.da_xoa) then raise exception 'PO không thuộc nhà cung cấp này'; end if;
    if e->>'loai' = 'cp' and not exists (select 1 from kt_po p, jsonb_array_elements(p.chi_phi) z where p.id = (e->>'po_id')::bigint and not p.da_xoa and z->>'k' = e->>'cp_k' and nullif(z->>'dvn_id', '')::bigint = v_ncc) then
      raise exception 'Dòng chi phí không còn chọn đơn vị này — tải lại trang'; end if;
    if e->>'loai' = 'lo' and not exists (select 1 from kt_lo_nk l where l.id = (e->>'lo_id')::bigint and l.dv_vc_id = v_ncc and not l.da_xoa) then raise exception 'Lô hàng không còn chọn đơn vị vận chuyển này'; end if;
    if e->>'loai' = 'tg' and not exists (select 1 from kt_tt_nn t where t.id = (e->>'tt_id')::bigint and not t.da_xoa and t.tg_ncc_id = v_ncc and t.tk_id is null and t.chi_id is null) then
      raise exception 'Lần chuyển không còn là công nợ của đơn vị trung gian này — tải lại trang'; end if;
  end loop;
  v_nhom := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  insert into kt_tt_khoan (chi_id, ncc_id, loai, po_id, cp_k, lo_id, tt_id, te, so_tien, vnd, ghi_chu, tao_boi, dieu_chinh, ngay, dc_nhom)
    select null, v_ncc, x->>'loai', nullif(x->>'po_id', '')::bigint, nullif(x->>'cp_k', ''), nullif(x->>'lo_id', '')::bigint, nullif(x->>'tt_id', '')::bigint,
      coalesce(nullif(x->>'te', ''), 'VND'), (x->>'so_tien')::numeric, greatest(round(coalesce(nullif(x->>'vnd', '')::numeric, 0)), 0), v_ly, u.ho_ten, true, v_ngay, v_nhom
      from jsonb_array_elements(p_dong->'khoan') x;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_tt_khoan', v_nhom, 'dieu_chinh_cong_no', p_dong);
  return v_nhom;
end $$;

create or replace function kt_tt_dieu_chinh_xoa(p_phien text, p_nhom bigint) returns int language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; v_n int; v_cu jsonb;
begin
  u := kt_chan(p_phien, 'ncc', true);
  select jsonb_agg(to_jsonb(k)) into v_cu from kt_tt_khoan k where k.dc_nhom = p_nhom and k.dieu_chinh;
  delete from kt_tt_khoan where dc_nhom = p_nhom and dieu_chinh;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'Không thấy lần điều chỉnh này (đã xoá?)'; end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_tt_khoan', p_nhom, 'xoa_dieu_chinh_cong_no', v_cu);
  return v_n;
end $$;
revoke all on function kt_tt_dieu_chinh(text, jsonb), kt_tt_dieu_chinh_xoa(text, bigint) from public;
grant execute on function kt_tt_dieu_chinh(text, jsonb), kt_tt_dieu_chinh_xoa(text, bigint) to anon, authenticated;

create or replace function kt_tt_khoan_ds(p_phien text) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform kt_chan(p_phien, 'ncc');
  return coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'chi_id', k.chi_id, 'ncc_id', k.ncc_id, 'loai', k.loai, 'po_id', k.po_id, 'cp_k', k.cp_k, 'lo_id', k.lo_id, 'tt_id', k.tt_id,
      'te', k.te, 'so_tien', k.so_tien, 'vnd', k.vnd, 'ghi_chu', k.ghi_chu, 'tao_boi', k.tao_boi, 'tao_luc', k.tao_luc, 'dieu_chinh', k.dieu_chinh, 'dc_nhom', k.dc_nhom,
      'tt', case when k.dieu_chinh then 'da_tt' else c.trang_thai end, 'ngay', case when k.dieu_chinh then k.ngay else coalesce(c.ngay_tt, c.ngay_de_nghi) end,
      'chi_tien', c.so_tien, 'tk', (select ten from kt_tai_khoan where id = c.tai_khoan_id)) order by k.id desc)
    from kt_tt_khoan k left join kt_chi c on c.id = k.chi_id
    where k.dieu_chinh or (c.id is not null and not c.da_xoa)), '[]');
end $$;

-- chặn chọn tài khoản nguồn cho lần chuyển đã trả (phiếu chi) HOẶC đã điều chỉnh (thay bản ở supabase-schema-kt-tt-tg-tra.sql)
create or replace function kt_tt_nn_chan_tra_2_lan() returns trigger language plpgsql set search_path = public as $$
begin
  if new.tk_id is not null and old.tk_id is null and exists (select 1 from kt_tt_khoan k left join kt_chi c on c.id = k.chi_id
      where k.tt_id = new.id and (k.dieu_chinh or (c.id is not null and not c.da_xoa))) then
    raise exception 'Lần chuyển % đã trả / điều chỉnh ở hồ sơ đơn vị trung gian — không chọn thêm tài khoản nguồn (sẽ trừ tiền 2 lần)', 'PCTG' || lpad(new.id::text, 6, '0');
  end if;
  return new;
end $$;

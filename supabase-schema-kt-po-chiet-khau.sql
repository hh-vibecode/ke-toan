-- 15/12/2026 kế toán: "trong PO có dòng chiết khấu cả đơn xong nó tự phân bổ ra từng món".
-- kt_po thêm ck (số tiền chiết khấu cả đơn, theo tiền tệ PO) + ck_pt (% khi gõ theo %, null = gõ số tiền).
-- Trình duyệt chia ck cho từng dòng theo tỷ lệ thành tiền, ghi vào dòng: ck (phần chiết khấu của dòng) + don_gia_ck (đơn giá sau chiết khấu).
-- Hàng của hồ sơ nhập khẩu lấy từ PO (kt_hang_theo_po) dùng đơn giá sau chiết khấu khi có → giá trị đơn trong hồ sơ = tổng PO sau chiết khấu.
-- PO không có chiết khấu: không đổi gì. — Monsieur Claude
alter table kt_po add column if not exists ck numeric, add column if not exists ck_pt numeric;

create or replace function kt_po_luu(p_phien text, p_dong jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; v bigint := nullif(p_dong->>'id', '')::bigint; ten text; n int; so_tay text := nullif(btrim(p_dong->>'so'), ''); pre text;
begin
  u := kt_chan(p_phien, 'ncc', true); ten := coalesce(u.ho_ten, u.ten_dang_nhap);
  if jsonb_typeof(coalesce(p_dong->'dong', '[]')) <> 'array' then raise exception 'Dòng hàng không hợp lệ'; end if;
  if coalesce(nullif(p_dong->>'ck', '')::numeric, 0) < 0 or coalesce(nullif(p_dong->>'ck_pt', '')::numeric, 0) not between 0 and 100 then
    raise exception 'Chiết khấu không hợp lệ';
  end if;
  -- 17/11 kế toán: "để chị tự đặt mã" — số PO gõ tay không được trùng PO khác (chưa xoá); để trống = tự cấp số chưa dùng
  if so_tay is not null and exists (select 1 from kt_po where not da_xoa and lower(btrim(so)) = lower(so_tay) and id is distinct from v) then
    raise exception 'Số PO "%" đã có ở PO khác — đặt số khác', so_tay;
  end if;
  if v is null then
    -- 19/11 kế toán: MMYY (tháng năm PO)-viết tắt NCC + STT nếu nhiều PO trong tháng. 21/11 kế toán: "bỏ THT, dài dòng quá, chốt là PO-…"
    -- → PO-MMYY-<viết tắt>; tháng đó NCC đã có PO thì thêm STT 2 số tiếp theo (PO đầu không số = 01) — PO đã có không bị đổi số khi có PO sau.
    pre := 'PO-' || to_char(coalesce(nullif(p_dong->>'ngay', '')::date, current_date), 'MMYY') || '-' || kt_po_viet_tat(nullif(p_dong->>'ncc_id', '')::bigint, p_dong->>'ncc_ten');
    select coalesce(max(case when so = pre then 1 else substring(so from '([0-9]{2})$')::int end), 0) into n from kt_po where not da_xoa and (so = pre or so ~ ('^' || pre || '[0-9]{2}$'));
    insert into kt_po (so, loai, ncc_id, ncc_ten, ngay, so_pi, tien_te, ty_gia, noi_giao, ngay_giao, vat, dat_coc, ngay_coc, trang_thai, dong, khach, ghi_chu, tao_boi)
    values (coalesce(nullif(btrim(p_dong->>'so'), ''), pre || case when n = 0 then '' else lpad((n + 1)::text, 2, '0') end),
      coalesce(p_dong->>'loai', 'noi_dia'), nullif(p_dong->>'ncc_id', '')::bigint, p_dong->>'ncc_ten', coalesce(nullif(p_dong->>'ngay', '')::date, current_date), p_dong->>'so_pi',
      coalesce(nullif(p_dong->>'tien_te', ''), 'VND'), nullif(p_dong->>'ty_gia', '')::numeric, p_dong->>'noi_giao', nullif(p_dong->>'ngay_giao', '')::date,
      nullif(p_dong->>'vat', '')::numeric, nullif(p_dong->>'dat_coc', '')::numeric, nullif(p_dong->>'ngay_coc', '')::date, coalesce(nullif(p_dong->>'trang_thai', ''), 'nhap'),
      coalesce(p_dong->'dong', '[]'), p_dong->'khach', p_dong->>'ghi_chu', ten) returning id into v;
    update kt_po set chi_ids = coalesce(p_dong->'chi_ids', '[]'), chi_phi = coalesce(p_dong->'chi_phi', '[]'),
      ck = nullif(nullif(p_dong->>'ck', '')::numeric, 0), ck_pt = nullif(nullif(p_dong->>'ck_pt', '')::numeric, 0) where id = v;
  else
    update kt_po set so = coalesce(nullif(btrim(p_dong->>'so'), ''), so), loai = coalesce(p_dong->>'loai', loai), ncc_id = nullif(p_dong->>'ncc_id', '')::bigint, ncc_ten = p_dong->>'ncc_ten',
      ngay = coalesce(nullif(p_dong->>'ngay', '')::date, ngay), so_pi = p_dong->>'so_pi', tien_te = coalesce(nullif(p_dong->>'tien_te', ''), tien_te),
      ty_gia = nullif(p_dong->>'ty_gia', '')::numeric, noi_giao = p_dong->>'noi_giao', ngay_giao = nullif(p_dong->>'ngay_giao', '')::date, vat = nullif(p_dong->>'vat', '')::numeric,
      dat_coc = nullif(p_dong->>'dat_coc', '')::numeric, ngay_coc = nullif(p_dong->>'ngay_coc', '')::date, trang_thai = coalesce(nullif(p_dong->>'trang_thai', ''), trang_thai),
      dong = coalesce(p_dong->'dong', dong), khach = p_dong->'khach', chi_ids = coalesce(p_dong->'chi_ids', chi_ids), chi_phi = coalesce(p_dong->'chi_phi', chi_phi), ghi_chu = p_dong->>'ghi_chu',
      -- trình duyệt cũ (chưa F5) không gửi ck → giữ chiết khấu đang có
      ck = case when p_dong ? 'ck' then nullif(nullif(p_dong->>'ck', '')::numeric, 0) else ck end,
      ck_pt = case when p_dong ? 'ck' then nullif(nullif(p_dong->>'ck_pt', '')::numeric, 0) else ck_pt end,
      la_mau = false, sua_boi = ten, sua_luc = now()
    where id = v and not da_xoa;
    if not found then raise exception 'Không tìm thấy PO'; end if;
  end if;
  perform kt_ghi_nhat_ky(ten, 'kt_po', v, case when p_dong->>'id' is null then 'them' else 'sua' end, p_dong);
  return v;
end $$;

-- Hàng hồ sơ nhập khẩu theo PO: đơn giá sau chiết khấu (don_gia_ck) khi PO có chiết khấu cả đơn
create or replace function kt_hang_theo_po(p_dong jsonb) returns jsonb
language sql immutable set search_path = public as $$
  select jsonb_agg(jsonb_build_object('ma', btrim(coalesce(e->>'ma_tht', '')), 'ten', coalesce(nullif(e->>'ten', ''), e->>'ma_tht'),
           'sl', coalesce(nullif(e->>'sl', '')::numeric, 0), 'gia', coalesce(nullif(e->>'don_gia_ck', '')::numeric, nullif(e->>'don_gia', '')::numeric, 0)) order by o)
    from jsonb_array_elements(case when jsonb_typeof(p_dong) = 'array' then p_dong else '[]' end) with ordinality x(e, o)
   where coalesce(e->>'ten', '') <> '' or coalesce(e->>'ma_tht', '') <> ''
$$;
revoke all on function kt_hang_theo_po(jsonb) from public, anon, authenticated;

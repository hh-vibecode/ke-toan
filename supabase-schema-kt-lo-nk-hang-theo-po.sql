-- 08/12/2026 kế toán: "2 mã 7353 và 8097 khách cần gấp nên đã chuyển lẻ về, thực tế hàng cont không có — đã cố tình xoá đi (ở PO) cho khớp list hàng hoá, vẫn lại kê vào".
-- → Đơn hàng trong hồ sơ nhập khẩu có gắn PO: danh sách hàng = ĐÚNG danh sách PO trên app (mã, tên, SL, đơn giá), file tải lên không còn ghi đè.
-- Giá trị đơn (gia_tri) đang là tổng hàng thì cập nhật theo; PO không có dòng hàng thì giữ hàng của hồ sơ. Thay luật kt_hang_dien_ma (ma-po / ma-po-3). — Monsieur Claude
create or replace function kt_hang_theo_po(p_dong jsonb) returns jsonb
language sql immutable set search_path = public as $$
  select jsonb_agg(jsonb_build_object('ma', btrim(coalesce(e->>'ma_tht', '')), 'ten', coalesce(nullif(e->>'ten', ''), e->>'ma_tht'),
           'sl', coalesce(nullif(e->>'sl', '')::numeric, 0), 'gia', coalesce(nullif(e->>'don_gia', '')::numeric, 0)) order by o)
    from jsonb_array_elements(case when jsonb_typeof(p_dong) = 'array' then p_dong else '[]' end) with ordinality x(e, o)
   where coalesce(e->>'ten', '') <> '' or coalesce(e->>'ma_tht', '') <> ''
$$;
revoke all on function kt_hang_theo_po(jsonb) from public, anon, authenticated;

create or replace function kt_hang_tong(p_hang jsonb) returns numeric
language sql immutable set search_path = public as $$
  select coalesce(sum(coalesce(nullif(x->>'sl', '')::numeric, 0) * coalesce(nullif(x->>'gia', '')::numeric, 0)), 0)
    from jsonb_array_elements(case when jsonb_typeof(p_hang) = 'array' then p_hang else '[]' end) x
$$;
revoke all on function kt_hang_tong(jsonb) from public, anon, authenticated;

create or replace function kt_lo_nk_don_dien_ma() returns trigger
language plpgsql security definer set search_path = public as $$
declare h jsonb;
begin
  if new.po_id is not null then
    select kt_hang_theo_po(dong) into h from kt_po where id = new.po_id;
    if h is not null then
      if new.gia_tri is null or abs(new.gia_tri - kt_hang_tong(new.hang)) < 0.01
         or (tg_op = 'UPDATE' and abs(new.gia_tri - kt_hang_tong(old.hang)) < 0.01) then new.gia_tri := kt_hang_tong(h); end if;
      new.hang := h;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists kt_lo_nk_don_dien_ma on kt_lo_nk_don;
create trigger kt_lo_nk_don_dien_ma before insert or update of hang, po_id, gia_tri on kt_lo_nk_don for each row execute function kt_lo_nk_don_dien_ma();

create or replace function kt_po_dien_ma_lo() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update kt_lo_nk_don set hang = kt_hang_theo_po(new.dong)
   where po_id = new.id and not da_xoa and kt_hang_theo_po(new.dong) is not null and kt_hang_theo_po(new.dong) is distinct from hang;
  return null;
end $$;

-- chạy 1 lần: TSF bỏ SP007353 (2 × 580), SP008097 (1 × 1080), SP007737 2 → 1 cái (giá trị 98.600 → 92.760 CNY); TBDC bỏ dòng Thích Ca toàn liên 2025 thừa (251.750 → 250.550 CNY)
update kt_lo_nk_don d set hang = kt_hang_theo_po(p.dong)
  from kt_po p where p.id = d.po_id and not d.da_xoa and kt_hang_theo_po(p.dong) is not null and kt_hang_theo_po(p.dong) is distinct from d.hang;

-- bỏ hàm cũ kt_hang_dien_ma (chỉ điền mã) — thay bằng kt_hang_theo_po
drop function if exists kt_hang_dien_ma(jsonb, jsonb);

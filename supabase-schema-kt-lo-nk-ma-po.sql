-- 08/12/2026 kế toán: "PO cont hàng chị đã khai hết mã SP rồi, nhưng sang phần tính giá vốn hệ thống vẫn để trống phần mã".
-- Nguyên nhân: đơn hàng trong hồ sơ nhập khẩu (kt_lo_nk_don.hang) là bản CHÉP danh sách hàng của PO lúc gắn PO; mã khai ở PO sau đó không sang.
-- Sửa: điền mã CÒN TRỐNG (trống / "chưa có mã" / không phải mã hàng) từ dòng PO cùng tên + SL + đơn giá (cùng vị trí trước, rồi dòng chưa dùng đầu tiên;
-- cuối cùng cùng tên mà chỉ 1 mã). KHÔNG ghi đè dòng đã có mã (hàng trong cont có thể khác PO: thêm dòng, đổi SL theo hàng về thực tế).
-- Trigger: sửa PO (dong) → điền lại các đơn hàng hồ sơ gắn PO đó; lưu đơn hàng hồ sơ → điền từ PO. — Monsieur Claude
create or replace function kt_hang_dien_ma(p_hang jsonb, p_dong jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare
  ma_ok constant text := '^[A-Za-z]{1,6}[0-9]{3,}';
  p jsonb := '[]'; e jsonb; h jsonb; ra jsonb := '[]'; dung text[] := '{}'; i int; j int; n int; chon text; ds text[];
  nt text; hs numeric; hg numeric;
begin
  if p_hang is null or jsonb_typeof(p_hang) <> 'array' or p_dong is null or jsonb_typeof(p_dong) <> 'array' then return p_hang; end if;
  -- dòng PO có mã: [{t: tên chuẩn hoá, s: SL, g: đơn giá, m: mã}] giữ thứ tự (chỉ dòng có tên hoặc mã, như lúc chép)
  for e in select x from jsonb_array_elements(p_dong) x where coalesce(x->>'ten', '') <> '' or coalesce(x->>'ma_tht', '') <> '' loop
    p := p || jsonb_build_array(jsonb_build_object('t', lower(regexp_replace(btrim(coalesce(e->>'ten', '')), '\s+', ' ', 'g')),
           's', coalesce(nullif(e->>'sl', '')::numeric, 0), 'g', coalesce(nullif(e->>'don_gia', '')::numeric, 0),
           'm', case when btrim(coalesce(e->>'ma_tht', '')) ~ ma_ok then btrim(e->>'ma_tht') end));
  end loop;
  select coalesce(array_agg(btrim(x->>'ma')), '{}') into dung from jsonb_array_elements(p_hang) x where btrim(coalesce(x->>'ma', '')) ~ ma_ok;
  n := jsonb_array_length(p);
  for i in 0 .. jsonb_array_length(p_hang) - 1 loop
    h := p_hang->i;
    if jsonb_typeof(h) = 'object' and not (btrim(coalesce(h->>'ma', '')) ~ ma_ok) then
      nt := lower(regexp_replace(btrim(coalesce(h->>'ten', '')), '\s+', ' ', 'g'));
      hs := coalesce(nullif(h->>'sl', '')::numeric, 0); hg := coalesce(nullif(h->>'gia', '')::numeric, 0);
      chon := null;
      -- a. cùng vị trí, cùng tên + SL + giá
      if i < n and (p->i->>'m') is not null and p->i->>'t' = nt and (p->i->>'s')::numeric = hs and (p->i->>'g')::numeric = hg
         and not (p->i->>'m') = any(dung) then chon := p->i->>'m'; end if;
      -- b. dòng PO đầu tiên chưa dùng cùng tên + SL + giá
      if chon is null and nt <> '' then
        for j in 0 .. n - 1 loop
          if (p->j->>'m') is not null and p->j->>'t' = nt and (p->j->>'s')::numeric = hs and (p->j->>'g')::numeric = hg and not (p->j->>'m') = any(dung) then
            chon := p->j->>'m'; exit; end if;
        end loop;
      end if;
      -- c. cùng tên, chỉ 1 mã chưa dùng
      if chon is null and nt <> '' then
        select array_agg(distinct x->>'m') into ds from jsonb_array_elements(p) x where x->>'t' = nt and (x->>'m') is not null and not (x->>'m') = any(dung);
        if coalesce(array_length(ds, 1), 0) = 1 then chon := ds[1]; end if;
      end if;
      if chon is not null then h := jsonb_set(h, '{ma}', to_jsonb(chon)); dung := dung || chon; end if;
    end if;
    ra := ra || jsonb_build_array(h);
  end loop;
  return ra;
end $$;
revoke all on function kt_hang_dien_ma(jsonb, jsonb) from public, anon, authenticated;

-- lưu đơn hàng hồ sơ (thêm / sửa hàng / đổi PO) → điền mã trống từ PO
create or replace function kt_lo_nk_don_dien_ma() returns trigger
language plpgsql security definer set search_path = public as $$
declare d jsonb;
begin
  if new.po_id is not null and new.hang is not null then
    select dong into d from kt_po where id = new.po_id;
    if d is not null then new.hang := kt_hang_dien_ma(new.hang, d); end if;
  end if;
  return new;
end $$;
drop trigger if exists kt_lo_nk_don_dien_ma on kt_lo_nk_don;
create trigger kt_lo_nk_don_dien_ma before insert or update of hang, po_id on kt_lo_nk_don for each row execute function kt_lo_nk_don_dien_ma();

-- sửa PO (khai mã) → điền mã trống cho các đơn hàng hồ sơ gắn PO đó
create or replace function kt_po_dien_ma_lo() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update kt_lo_nk_don set hang = kt_hang_dien_ma(hang, new.dong)
   where po_id = new.id and not da_xoa and hang is not null and kt_hang_dien_ma(hang, new.dong) is distinct from hang;
  return null;
end $$;
drop trigger if exists kt_po_dien_ma_lo on kt_po;
create trigger kt_po_dien_ma_lo after update of dong on kt_po for each row when (new.dong is distinct from old.dong) execute function kt_po_dien_ma_lo();
revoke all on function kt_lo_nk_don_dien_ma() from public, anon, authenticated;
revoke all on function kt_po_dien_ma_lo() from public, anon, authenticated;

-- chạy 1 lần cho dữ liệu hiện có (trigger before-update tự điền khi gán lại hang)
update kt_lo_nk_don d set hang = kt_hang_dien_ma(d.hang, p.dong)
  from kt_po p where p.id = d.po_id and not d.da_xoa and d.hang is not null and kt_hang_dien_ma(d.hang, p.dong) is distinct from d.hang;

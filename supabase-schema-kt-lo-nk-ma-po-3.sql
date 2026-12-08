-- 08/12/2026 kế toán: "mã trên file có vài mã sai, chị đã sửa trực tiếp ở trong PO trên app rồi — lấy theo PO trên app".
-- → kt_hang_dien_ma: dòng hàng hồ sơ khớp được dòng PO thì mã LUÔN theo PO (trước chỉ điền mã trống). Khớp: (a) cùng vị trí + cùng tên + SL + đơn giá;
-- (b) dòng PO chưa dùng đầu tiên cùng tên + SL + đơn giá; (c) cùng tên, chỉ 1 dòng PO chưa dùng. Dòng không khớp dòng PO nào giữ mã của file. — Monsieur Claude
create or replace function kt_hang_dien_ma(p_hang jsonb, p_dong jsonb) returns jsonb
language plpgsql immutable set search_path = public as $$
declare
  ma_ok constant text := '^[A-Za-z]{1,6}[0-9]{3,}';
  p jsonb := '[]'; e jsonb; h jsonb; ra jsonb := '[]'; dung int[] := '{}'; i int; j int; n int; k int; ds int[];
  nt text; hs numeric; hg numeric;
begin
  if p_hang is null or jsonb_typeof(p_hang) <> 'array' or p_dong is null or jsonb_typeof(p_dong) <> 'array' then return p_hang; end if;
  for e in select x from jsonb_array_elements(p_dong) x where coalesce(x->>'ten', '') <> '' or coalesce(x->>'ma_tht', '') <> '' loop
    p := p || jsonb_build_array(jsonb_build_object('t', lower(regexp_replace(btrim(coalesce(e->>'ten', '')), '\s+', ' ', 'g')),
           's', coalesce(nullif(e->>'sl', '')::numeric, 0), 'g', coalesce(nullif(e->>'don_gia', '')::numeric, 0),
           'm', case when btrim(coalesce(e->>'ma_tht', '')) ~ ma_ok then btrim(e->>'ma_tht') end));
  end loop;
  n := jsonb_array_length(p);
  for i in 0 .. jsonb_array_length(p_hang) - 1 loop
    h := p_hang->i; k := null;
    if jsonb_typeof(h) = 'object' then
      nt := lower(regexp_replace(btrim(coalesce(h->>'ten', '')), '\s+', ' ', 'g'));
      hs := coalesce(nullif(h->>'sl', '')::numeric, 0); hg := coalesce(nullif(h->>'gia', '')::numeric, 0);
      if nt <> '' then
        if i < n and (p->i->>'m') is not null and p->i->>'t' = nt and (p->i->>'s')::numeric = hs and (p->i->>'g')::numeric = hg and not i = any(dung) then k := i; end if;
        if k is null then
          for j in 0 .. n - 1 loop
            if (p->j->>'m') is not null and p->j->>'t' = nt and (p->j->>'s')::numeric = hs and (p->j->>'g')::numeric = hg and not j = any(dung) then k := j; exit; end if;
          end loop;
        end if;
        if k is null then
          select array_agg(o - 1) into ds from jsonb_array_elements(p) with ordinality x(v, o) where v->>'t' = nt and (v->>'m') is not null and not (o - 1)::int = any(dung);
          if coalesce(array_length(ds, 1), 0) = 1 then k := ds[1]; end if;
        end if;
      end if;
      if k is not null then
        dung := dung || k;
        if coalesce(h->>'ma', '') is distinct from p->k->>'m' then h := jsonb_set(h, '{ma}', to_jsonb(p->k->>'m')); end if;
      end if;
    end if;
    ra := ra || jsonb_build_array(h);
  end loop;
  return ra;
end $$;
revoke all on function kt_hang_dien_ma(jsonb, jsonb) from public, anon, authenticated;

-- chạy 1 lần: 4 dòng file ghi mã khác PO → theo PO (TBDC dòng 48 SP007652→SP007653 · TSF dòng 21 SP007299→SP007301 · TSF dòng 31 SP007363→SP007362 · dòng 33 SP007362→SP007363)
update kt_lo_nk_don d set hang = kt_hang_dien_ma(d.hang, p.dong)
  from kt_po p where p.id = d.po_id and not d.da_xoa and d.hang is not null and kt_hang_dien_ma(d.hang, p.dong) is distinct from d.hang;

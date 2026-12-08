-- 08/12/2026 anh: "hồ sơ là file chị tải lên" — hàng trong hồ sơ nhập khẩu = file kế toán tải 15/11; mã khai ở PO sau đó (24–28/11) là bản đúng.
-- 3 dòng file có mã khác PO (cùng vị trí, cùng tên + SL + đơn giá) → đổi theo PO. Mã cũ: đơn 24 dòng 4 SP007227 · đơn 15 dòng 9 "SP006335 / SP006331" · đơn 17 dòng 11 SP007347. — Monsieur Claude
update kt_lo_nk_don d set hang = jsonb_set(d.hang, array[x.i::text, 'ma'], to_jsonb(btrim(p.dong->x.i->>'ma_tht')))
  from kt_po p, (values (24, 3, 'SP007227'), (15, 8, 'SP006335 / SP006331'), (17, 10, 'SP007347')) x(id, i, cu)
 where d.id = x.id and p.id = d.po_id and d.hang->x.i->>'ma' = x.cu
   and d.hang->x.i->>'ten' = p.dong->x.i->>'ten' and (d.hang->x.i->>'sl')::numeric = (p.dong->x.i->>'sl')::numeric and (d.hang->x.i->>'gia')::numeric = (p.dong->x.i->>'don_gia')::numeric
returning d.id, x.i + 1 dong, x.cu, d.hang->x.i->>'ma' moi;

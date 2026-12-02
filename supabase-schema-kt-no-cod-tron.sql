-- 02/12/2026 kế toán (ảnh Công nợ phải thu khách hàng, lọc COD chưa thu hồi): "1 số khách hàng đang lẫn cả 2 nhóm nợ thật và COD chưa thu hồi".
-- Nguyên nhân: hoá đơn COD chỉ tính COD đúng số ghi chú, phần còn nợ dư ra thành nợ thật — (1) số COD viết tắt nghìn đọc thành đồng; (2) COD ghi lệch vài trăm nghìn
-- so với phần còn nợ; (3) cọc ghi chú chưa vào Kiot. 3 khách bị tách đôi (danh sách ở file local).
-- Sửa: hoá đơn đánh dấu COD (ô COD Kiot hoặc ghi chú) → TOÀN BỘ phần còn nợ (sau sẽ trả hàng) là COD, không tách nợ thật; số COD ghi chú chỉ dùng để
-- soát cọc chưa ghi Kiot (cảnh báo giữ như cũ). Số COD viết tắt nghìn (×1000 khớp phần còn nợ ±2%) hiểu là nghìn. Kế toán nhập tay (kt_no_tach) giữ nguyên. — Monsieur Claude
create or replace function public.kt_no_tach_hd(p_hd bigint, p_phan numeric, p_cod boolean, p_gc text, p_ngay timestamp with time zone, p_da_tra numeric)
 returns jsonb language plpgsql stable set search_path to 'public' as $function$
declare t kt_no_tach; d jsonb := kt_doc_ghi_chu(p_gc); tra numeric; cod numeric; cl numeric; ng text; tu timestamptz; da numeric := 0;
  a_tra numeric; a_cod numeric; a_cl numeric; phan numeric := greatest(coalesce(p_phan, 0), 0); la_cod boolean := false; cod_gc numeric; coc_ng numeric;
begin
  select * into t from kt_no_tach where hoa_don_id = p_hd;
  if t.hoa_don_id is not null then tra := t.tra_hang; cod := t.cod; cl := t.chua_lay; ng := 'tay'; tu := t.tra_luc;
  else ng := 'ghi_chu';
    tra := case when (d->>'tra_hang')::boolean then coalesce((d->>'tra_tien')::numeric, phan) else 0 end;
    la_cod := coalesce(p_cod, false) or coalesce((d->>'cod')::boolean, false);
    cod_gc := (d->>'cod_tien')::numeric;
    if cod_gc > 0 and cod_gc < 1000000 and cod_gc * 1000 between phan * 0.98 and phan * 1.02 then cod_gc := cod_gc * 1000; end if;   -- viết tắt nghìn
    cod := case when la_cod then phan else 0 end;   -- 02/12: hoá đơn COD → cả phần còn nợ là COD
    cl := case when (d->>'chua_lay')::boolean then coalesce((d->>'chua_lay_tien')::numeric, phan) else 0 end;
    tu := p_ngay;
  end if;
  if tra > 0 then   -- phiếu trả hàng Kiot gắn hoá đơn này (từ lúc đánh dấu) → trừ dần
    select coalesce(sum(tong_tra), 0) into da from kt_kiot_tra_hang where hoa_don_id = p_hd and trang_thai = 1 and (tu is null or ngay >= tu);
    tra := greatest(tra - da, 0);
  end if;
  a_tra := least(tra, phan); a_cod := least(cod, phan - a_tra); a_cl := least(cl, phan - a_tra - a_cod);
  -- ghi chú có cọc mà phần còn nợ vẫn dư ra (nợ thật, hoặc COD vượt số COD ghi chú) → nghi tiền cọc chưa ghi vào Kiot (kế toán kiểm)
  coc_ng := case when la_cod and cod_gc is not null then greatest(phan - a_tra - cod_gc, 0) else greatest(phan - a_tra - a_cod - a_cl, 0) end;
  return jsonb_build_object('tra', a_tra, 'cod', a_cod, 'cl', a_cl, 'that', phan - a_tra - a_cod - a_cl, 'nguon', ng, 'da_tra_hang', da,
    'tra_lau', a_tra > 0 and coalesce(tu, p_ngay) < now() - interval '30 days',
    'coc_ngoai', least(coc_ng, coalesce((d->>'coc')::numeric, 0)));
end $function$;

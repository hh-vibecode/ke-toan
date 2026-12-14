-- 14/12/2026 kế toán: "hqua up 1 cái báo giá mới lên không lưu hết nổi" — NCC Xinyi Pavilion: file 628 dòng nhưng chỉ 65 mã NCC (1 mã nhiều cỡ / giá)
-- → khớp theo mã: dòng sau ĐÈ dòng trước (1 mã bị đè 188 lần), chỉ còn 65 SP. Sửa: dòng có khop_ct=true (trình duyệt đánh dấu khi mã / tên lặp trong file)
-- thì khớp thêm tên + kích thước + màu → mỗi cỡ 1 sản phẩm riêng. Dòng không lặp khớp như cũ. — Monsieur Claude
CREATE OR REPLACE FUNCTION public.kt_bg_nhap(p_phien text, p_ncc bigint, p_ncc_ten text, p_ds jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung; v_ten text; r jsonb; c kt_bao_gia; v bigint; ids bigint[] := '{}'; moi int := 0; cn int := 0; g numeric; gcl numeric;
begin
  u := kt_chan(p_phien, 'ncc', true); v_ten := coalesce(u.ho_ten, u.ten_dang_nhap);
  if p_ncc is null then raise exception 'Chọn nhà cung cấp'; end if;
  if jsonb_typeof(p_ds) <> 'array' or jsonb_array_length(p_ds) = 0 then raise exception 'File không có dòng nào'; end if;
  if jsonb_array_length(p_ds) > 2000 then raise exception 'Tối đa 2000 dòng / lần'; end if;
  for r in select * from jsonb_array_elements(p_ds) loop
    if coalesce(btrim(r->>'ten'), '') = '' and coalesce(btrim(r->>'ma_ncc'), '') = '' then ids := ids || null::bigint; continue; end if;
    g := nullif(r->>'gia', '')::numeric; gcl := nullif(r->>'gia_chua_lap', '')::numeric;
    c := null;
    select * into c from kt_bao_gia b where not b.da_xoa and b.ncc_id = p_ncc and (
        (nullif(btrim(r->>'ma_ncc'), '') is not null and lower(b.ma_ncc) = lower(btrim(r->>'ma_ncc')))
     or (nullif(btrim(r->>'ma_ncc'), '') is null and nullif(btrim(r->>'ma_tht'), '') is not null and b.ma_tht = btrim(r->>'ma_tht'))
     or (nullif(btrim(r->>'ma_ncc'), '') is null and nullif(btrim(r->>'ma_tht'), '') is null and lower(b.ten) = lower(btrim(r->>'ten'))))
     and (coalesce(r->>'khop_ct', '') <> 'true' or (lower(coalesce(b.ten, '')) = lower(coalesce(btrim(r->>'ten'), '')) and lower(coalesce(b.kt, '')) = lower(coalesce(btrim(r->>'kt'), '')) and lower(coalesce(b.mau, '')) = lower(coalesce(btrim(r->>'mau'), ''))))
     order by b.id limit 1;
    if c.id is null then
      if g is null and gcl is null then ids := ids || null::bigint; continue; end if;
      insert into kt_bao_gia (ma_tht, ma_ncc, ten, nhom, mau, kt, chat_lieu, quy_cach, dvt, ncc_id, ncc_ten, gia, gia_chua_lap, tien_te, moq, ngay, anh, anh_ct, ghi_chu, tao_boi)
      values (nullif(btrim(r->>'ma_tht'), ''), nullif(btrim(r->>'ma_ncc'), ''), coalesce(nullif(btrim(r->>'ten'), ''), btrim(r->>'ma_ncc')), nullif(btrim(r->>'nhom'), ''),
        nullif(btrim(r->>'mau'), ''), nullif(btrim(r->>'kt'), ''), nullif(btrim(r->>'chat_lieu'), ''),
        nullif(btrim(r->>'quy_cach'), ''), nullif(btrim(r->>'dvt'), ''), p_ncc, p_ncc_ten, g, gcl, coalesce(nullif(r->>'tien_te', ''), 'CNY'),
        nullif(r->>'moq', '')::numeric, coalesce(nullif(r->>'ngay', '')::date, current_date), nullif(r->>'anh', ''), nullif(r->>'anh_ct', '')::bigint,
        nullif(btrim(r->>'ghi_chu'), ''), v_ten) returning id into v;
      moi := moi + 1;
    else
      v := c.id;
      update kt_bao_gia set ma_tht = coalesce(nullif(btrim(r->>'ma_tht'), ''), ma_tht), ten = coalesce(nullif(btrim(r->>'ten'), ''), ten), nhom = coalesce(nullif(btrim(r->>'nhom'), ''), nhom),
        mau = coalesce(nullif(btrim(r->>'mau'), ''), mau), kt = coalesce(nullif(btrim(r->>'kt'), ''), kt), chat_lieu = coalesce(nullif(btrim(r->>'chat_lieu'), ''), chat_lieu),
        quy_cach = coalesce(nullif(btrim(r->>'quy_cach'), ''), quy_cach), dvt = coalesce(nullif(btrim(r->>'dvt'), ''), dvt),
        gia = coalesce(g, gia), gia_chua_lap = coalesce(gcl, gia_chua_lap), tien_te = coalesce(nullif(r->>'tien_te', ''), tien_te), moq = coalesce(nullif(r->>'moq', '')::numeric, moq),
        ngay = coalesce(nullif(r->>'ngay', '')::date, current_date), anh = coalesce(anh, nullif(r->>'anh', '')), anh_ct = coalesce(anh_ct, nullif(r->>'anh_ct', '')::bigint),
        ghi_chu = coalesce(nullif(btrim(r->>'ghi_chu'), ''), ghi_chu), la_mau = false, sua_boi = v_ten, sua_luc = now(),
        lich_su = case when (g is not null and c.gia is distinct from g) or (gcl is not null and c.gia_chua_lap is distinct from gcl)
                         or ((g is not null or gcl is not null) and c.tien_te is distinct from coalesce(nullif(r->>'tien_te', ''), c.tien_te))
                       then c.lich_su || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('gia', c.gia, 'gia_chua_lap', c.gia_chua_lap, 'tien_te', c.tien_te, 'ngay', c.ngay))) else c.lich_su end
      where id = v;
      cn := cn + 1;
    end if;
    ids := ids || v;
  end loop;
  perform kt_ghi_nhat_ky(v_ten, 'kt_bao_gia', null, 'nhap_file', jsonb_build_object('ncc', p_ncc, 'moi', moi, 'cap_nhat', cn));
  return jsonb_build_object('ids', to_jsonb(ids), 'moi', moi, 'cap_nhat', cn);
end $function$;
notify pgrst, 'reload schema';

-- 01/12/2026 (VIEC 428) — kt_dong_bo_kiot: phiếu thu Kiot ghi số TK ngưng theo dõi (TK cá nhân chủ) KHÔNG còn bị bỏ im lặng.
-- Kế toán (Trang): phiếu "thu nhập khác" TNH000758 28/11 160.000.000 vào VCB CTY 599 "CT tu …1626 (TK cá nhân)" không lên app —
-- luật cũ thấy số …1626 = TK app "VCB …1626" (ngưng) → coi là chuyển nội bộ → bỏ, nhưng app không có điều chuyển nào.
-- Luật mới: số TK đang dùng = nội bộ (như cũ); số TK ngưng = nội bộ chỉ khi đã có điều chuyển vào cùng TK, cùng số tiền, lệch ≤ 3 ngày
-- (TNH000695 → điều chuyển #14, TNH000711 → #253 vẫn bỏ như cũ); còn lại chép vào phiếu thu, khong_hach_toan = true (không vào P&L). — Monsieur Claude
CREATE OR REPLACE FUNCTION public.kt_dong_bo_kiot(p_tu date DEFAULT '2026-09-01'::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_them int; v_sua int; v_huy int; v_bo int; v_quay int;
  l_ban int; l_coc int; l_no int; l_khac int;
begin
  select id into l_ban  from kt_loai where nhom = 'thu' and ten = 'Thu bán hàng';
  select id into l_coc  from kt_loai where nhom = 'thu' and ten = 'Thu đặt cọc';
  select id into l_no   from kt_loai where nhom = 'thu' and ten = 'Thu công nợ';
  select id into l_khac from kt_loai where nhom = 'thu' and ten = 'Thu khác';
  select id into v_quay from kt_tai_khoan where 'TIEN_MAT_QUAY' = any(kiot_ma) limit 1;

  create temp table _k on commit drop as
  select k.*,
    -- mã TTD_ / CTD_ = 2 chiều của lệnh chuyển quỹ trong Kiot, kể cả khi Kiot để trống nhóm "Chuyển rút" (T9: TTD_CTM004014)
    k.ma ~ '^(TTD_|CTD_)' or coalesce(k.nd, '') ~* 'cân bằng quỹ|can bang quy'   -- 'cân bằng quỹ' = chỉ chỉnh số quỹ, không tính thu (anh trả lời 09/10)
    -- nội dung ghi số TK của app: TK đang dùng = chuyển nội bộ; TK ngưng theo dõi (TK cá nhân) chỉ coi là nội bộ khi app ĐÃ có điều chuyển
    -- vào cùng TK, cùng số tiền, lệch ≤ 3 ngày (01/12/2026: TNH000758 160tr "CT tu …1626" bị bỏ im lặng vì khớp TK ngưng VCB …1626)
    or exists (select 1 from kt_tai_khoan t where t.hoat_dong and length(regexp_replace(t.ten, '[^0-9]', '', 'g')) >= 8
             and coalesce(k.nd, '') like '%' || regexp_replace(t.ten, '[^0-9]', '', 'g') || '%')
    or (k.tk_ngoai and exists (select 1 from kt_dieu_chuyen d where not d.da_xoa and d.tk_nhan_id = k.tk_id and d.so_tien = k.so_tien
             and abs(d.ngay - k.ngay) <= 3)) noi_bo
  from (
  select q.id, q.ma, (q.ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay, q.so_tien, q.trang_thai, q.noi_dung nd,
    case when q.phuong_thuc = 'Cash' then v_quay
         else coalesce((select t.id from kt_tai_khoan t where q.tai_khoan = any(t.kiot_ma) limit 1),
                       case when q.tai_khoan is null then v_quay end) end tk_id,
    -- tiền từ TK ngưng theo dõi (TK cá nhân chủ) → chép vào phiếu thu nhưng mặc định KHÔNG hạch toán P&L (kế toán đổi được)
    exists (select 1 from kt_tai_khoan t where not t.hoat_dong and length(regexp_replace(t.ten, '[^0-9]', '', 'g')) >= 8
             and coalesce(q.noi_dung, '') like '%' || regexp_replace(t.ten, '[^0-9]', '', 'g') || '%') tk_ngoai,
    (select d.id from kt_don_vi d where q.chi_nhanh = any(d.kiot_chi_nhanh) limit 1) dv_id,
    case when q.ma ~ '^TTHD' then l_ban
         when q.ma ~ '^TTDH' or q.nhom = 'Thu tiền đặt cọc' then l_coc
         when q.ma ~ '^TT[0-9]' then l_no
         else l_khac end loai_id,
    -- nội dung gọn: tên khách (hoặc nhóm) · mô tả · mã phiếu Kiot (cơ sở / TK / loại đã hiện ở dòng dưới trên app)
    left(concat_ws(' · ', coalesce(nullif(trim(q.doi_tac), ''), q.nhom, case when q.ma ~ '^TNH' then 'Thu khác' else 'Khách lẻ' end), nullif(trim(q.noi_dung), ''), 'Kiot ' || q.ma), 300) noi_dung
  from kt_kiot_so_quy q
  where q.la_thu and q.so_tien > 0 and coalesce(q.nhom, '') <> 'Chuyển rút'
    and (q.ngay at time zone 'Asia/Ho_Chi_Minh')::date >= p_tu
    -- 12/10/2026: phiếu đã dọn vĩnh viễn (vd nhà hàng AMHP — anh: không thuộc app) → không chép lại, kể cả khi kéo lại tháng cũ
    and not exists (select 1 from kt_bo_qua_nguon b where b.ma_nguon = 'kiot:' || q.id)
  ) k;

  -- 12/10/2026: không đếm 3 quỹ "Tiền Quỹ Ngoài" trên Kiot (đã chốt 09/10: chưa theo dõi) → cảnh báo chỉ hiện khi có tài khoản Kiot LẠ thật
  select count(*) into v_bo from _k where trang_thai = '0' and tk_id is null and not noi_bo
    and not exists (select 1 from kt_kiot_so_quy q2 where q2.id = _k.id and coalesce(q2.goc->>'account', '') ~* 'quỹ ngoài');

  with up as (
    insert into kt_thu (ngay, noi_dung, so_tien, don_vi_id, tai_khoan_id, loai_id, trang_thai, nguon, ma_nguon, tao_boi, khong_hach_toan)
    select ngay, noi_dung, so_tien, dv_id, tk_id, loai_id, 'da_duyet', 'kiot', 'kiot:' || id, 'Kiot (tự kéo)', tk_ngoai
      from _k where trang_thai = '0' and tk_id is not null and not noi_bo
    on conflict (ma_nguon) do update set ngay = excluded.ngay, noi_dung = excluded.noi_dung, so_tien = excluded.so_tien,
      don_vi_id = excluded.don_vi_id, tai_khoan_id = excluded.tai_khoan_id, loai_id = excluded.loai_id, da_xoa = false,
      sua_luc = now(), sua_boi = 'Kiot (tự kéo)'
      where not kt_thu.xoa_tay and (kt_thu.ngay, kt_thu.noi_dung, kt_thu.so_tien, kt_thu.don_vi_id, kt_thu.tai_khoan_id, kt_thu.loai_id, kt_thu.da_xoa)
        is distinct from (excluded.ngay, excluded.noi_dung, excluded.so_tien, excluded.don_vi_id, excluded.tai_khoan_id, excluded.loai_id, false)
    returning (xmax = 0) moi)
  select count(*) filter (where moi), count(*) filter (where not moi) into v_them, v_sua from up;

  update kt_thu t set da_xoa = true, sua_luc = now(), sua_boi = case when _k.noi_bo then 'Kiot (chuyển nội bộ, không tính thu)' else 'Kiot (phiếu đã huỷ)' end
    from _k where t.ma_nguon = 'kiot:' || _k.id and (_k.trang_thai <> '0' or _k.noi_bo) and not t.da_xoa;
  get diagnostics v_huy = row_count;

  return jsonb_build_object('them', v_them, 'sua', v_sua, 'huy', v_huy, 'bo_qua_khong_ghep_tk', v_bo,
    'chi', kt_dong_bo_kiot_chi(p_tu),   -- đề xuất chi từ Kiot (từ 08/10/2026)
    'tu_khop_4a', kt_dong_bo_kiot_4a());   -- 13/10: phiếu chi app đã có phiếu chi Kiot khớp → tự gán 4A (supabase-schema-kt-kiot-4a.sql)
end $function$;

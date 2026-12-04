-- 04/12/2026: kt_bao — p_bang / p_dong_id có mặc định NULL. Lỗi: kt_ghi_luu_luong (lịch kt-luu-luong, đêm 02 + 03/12) và các hàm gọi kiểu cũ 5 tham số
-- (kt_kiem_he_thong…) báo 42883 "function kt_bao(integer[], unknown, unknown, text, text) does not exist" — chỉ lộ khi có cảnh báo cần gửi. Thân hàm không đổi. — Monsieur Claude
CREATE OR REPLACE FUNCTION public.kt_bao(p_nguoi integer[], p_tu text, p_loai text, p_tieu_de text, p_noi_dung text, p_bang text DEFAULT NULL::text, p_dong_id bigint DEFAULT NULL::bigint)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into kt_thong_bao (nguoi_dung_id, tu, loai, tieu_de, noi_dung, bang, dong_id)
  select distinct x, p_tu, p_loai, p_tieu_de, p_noi_dung, p_bang, p_dong_id from unnest(p_nguoi) x
   where x is not null
     and (not (coalesce(p_noi_dung, '') like 'THỬ HỆ THỐNG%' or coalesce(p_tieu_de, '') like 'THỬ HỆ THỐNG%'
           or (p_bang = 'chi' and exists (select 1 from kt_chi c where c.id = p_dong_id and c.noi_dung like 'THỬ HỆ THỐNG%'))
           or (p_bang = 'thu' and exists (select 1 from kt_thu t where t.id = p_dong_id and t.noi_dung like 'THỬ HỆ THỐNG%'))
           or (p_bang = 'dieu_chuyen' and exists (select 1 from kt_dieu_chuyen d where d.id = p_dong_id and d.noi_dung like 'THỬ HỆ THỐNG%')))
          or exists (select 1 from kt_nguoi_dung n where n.id = x and n.ten_dang_nhap like 'tam-%'));
$function$;

-- 17/12/2026 (VIEC 501): phiếu TT011684 trên Kiot ngày 06/09 mà app ghi 08/09 → kế toán thấy "mất phiếu", lệch quỹ.
-- So khớp tháng chỉ so trạng thái + số tiền sổ quỹ, nên phiếu bị SỬA NGÀY / TÀI KHOẢN trên Kiot sau khi qua cửa sổ kéo không bao giờ được ghi lại.
-- Sửa: trả thêm ngày, tài khoản, phương thức, nhóm (trước mã — mã luôn là phần tử cuối) để Edge kt-kiot so. Monsieur Claude
create or replace function public.kt_kiot_dc_db2(p_tu date, p_den date)
 returns jsonb language sql stable security definer set search_path to 'public'
as $function$
  select jsonb_build_object(
    'sq', (select coalesce(jsonb_agg(jsonb_build_array(id, trang_thai, so_tien, la_thu, chi_nhanh,
               to_char(ngay at time zone 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD'), tai_khoan, phuong_thuc, nhom, ma)), '[]')
             from kt_kiot_so_quy where ngay >= (p_tu::timestamp at time zone 'Asia/Ho_Chi_Minh') and ngay < (p_den::timestamp at time zone 'Asia/Ho_Chi_Minh')),
    'nh', (select coalesce(jsonb_agg(jsonb_build_array(id, trang_thai, tong, chi_nhanh, ma)), '[]')
             from kt_kiot_nhap_hang where ngay >= (p_tu::timestamp at time zone 'Asia/Ho_Chi_Minh') and ngay < (p_den::timestamp at time zone 'Asia/Ho_Chi_Minh')),
    'dh', (select coalesce(jsonb_agg(jsonb_build_array(id, trang_thai, tong, chi_nhanh, ma)), '[]')
             from kt_kiot_dat_hang where coalesce(trang_thai_ten, '') <> 'Đã xoá trên Kiot' and ngay >= (p_tu::timestamp at time zone 'Asia/Ho_Chi_Minh') and ngay < (p_den::timestamp at time zone 'Asia/Ho_Chi_Minh')));
$function$;
revoke execute on function public.kt_kiot_dc_db2(date, date) from public, anon, authenticated;

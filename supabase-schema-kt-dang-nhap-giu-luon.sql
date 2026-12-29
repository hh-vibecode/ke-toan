-- GIỮ ĐĂNG NHẬP LUÔN (29/12/2026, anh Hải: "đăng nhập app kế toán h để full đi trừ khi logout" + "cả đt lẫn mt"). Monsieur Claude
-- Trước: 12 giờ, tick Ghi nhớ thì 30 ngày. Giờ: mọi lần đăng nhập giữ tới khi bấm Đăng xuất (hạn 10 năm). p_nho giữ lại cho đúng chữ ký hàm, không dùng nữa.
-- Vẫn bị thoát ngay: khoá tài khoản (kt_chan kiểm hoat_dong mọi lượt), đổi / đặt lại mật khẩu (xoá phiên). Phiên "Xem như" vẫn 2 giờ.
do $$
declare d text; n int;
begin
  d := pg_get_functiondef('public.kt_dang_nhap(text,text,boolean)'::regprocedure); n := length(d);
  d := replace(d, $a$now() + case when p_nho then interval '30 days' else interval '12 hours' end$a$, $a$now() + interval '10 years'$a$);
  if length(d) = n then raise exception 'kt_dang_nhap: khong thay cho sua'; end if;
  execute d;
end $$;
-- người đang đăng nhập khỏi phải đăng nhập lại
update public.kt_phien set het_han = now() + interval '10 years' where het_han > now() and not coalesce(chi_xem, false);

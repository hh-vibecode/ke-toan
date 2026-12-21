-- TK "BIDV CN DTMO" (id 7): chỉnh tồn đầu 01/09 cho số dư cuối 30/09 khớp sao kê ngân hàng — 21/12/2026. Monsieur Claude
-- Kế toán: "chỉnh lại tiền tồn quỹ ngày 1/10 cho đúng số thực tế đã ghi bên cạnh" (ô Tồn thực tế 01/10, Sổ quỹ theo ngày).
-- Sổ sách thấp hơn sao kê từ tháng 9 (chưa có sao kê T9): đã treo từ 16/10 (thiếu 1 khoản vào ngày 14/09) + phiếu Pancake #104 19/09
-- tạm gắn TK này (VIEC 82). Sao kê T10 trong Kho sao kê (kỳ 24) cho tồn đầu kỳ = số dư thật cuối 30/09 → cộng phần chênh vào tồn đầu.
-- Không ghi cứng số: tự tính lúc chạy, chỉ sửa khi chênh dương và nhỏ hơn 20 tr (chạy lại lần 2 thì chênh = 0, không sửa gì).
do $$ declare v_sk numeric; v_app numeric; v_lech numeric; begin
  select dau_ky into v_sk from kt_sao_ke_ky where id = 24 and tk_id = 7 and tu = date '2026-10-01';
  select tk.ton_dau + coalesce((select sum(vao - ra) from kt_v_bien_dong b where b.tai_khoan_id = tk.id and b.ngay >= tk.ngay_ton_dau and b.ngay <= date '2026-09-30'), 0)
    into v_app from kt_tai_khoan tk where tk.id = 7;
  v_lech := v_sk - v_app;
  if v_lech > 0 and v_lech < 20000000 then
    update kt_tai_khoan set ton_dau = ton_dau + v_lech where id = 7;
    perform kt_ghi_nhat_ky('Hệ thống', 'kt_tai_khoan', 7, 'sua', jsonb_build_object('ton_dau_cong', v_lech,
      'ly_do', 'khớp số dư cuối 30/09 theo sao kê BIDV T10 (tồn đầu kỳ) — kế toán báo tồn thực tế 01/10'));
  end if;
end $$;

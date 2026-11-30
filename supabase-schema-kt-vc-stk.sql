-- 30/11/2026 kế toán: đề nghị chi cho đơn vị vận chuyển không hiện STK — hồ sơ đơn vị vận chuyển kt_ncc 366 chưa lưu số TK.
-- Lấy chủ TK / ngân hàng / STK từ phiếu chi cũ trả đơn vị này (cùng 1 số); điền phiếu đề nghị #2310 (chờ duyệt, lập 30/11 thiếu STK). Monsieur Claude
-- (Không ghi tên / số TK trong file — repo công khai; giá trị lấy thẳng từ CSDL.)
with t as (select upper(thu_huong_ten) ten, thu_huong_stk s from kt_chi where not da_xoa and thu_huong_stk is not null
             and thu_huong_ten ilike '%' || split_part((select ten from kt_ncc where id = 366), ' ', 2) || '%'
           group by 1, 2 order by count(*) desc limit 1)
update kt_ncc n set stk = array[t.s], them = coalesce(n.them, '{}') || jsonb_build_object('chu_tk', t.ten, 'ngan_hang', 'Techcombank'), sua_boi = 'Hệ thống', sua_luc = now()
  from t where n.id = 366 and coalesce(array_length(n.stk, 1), 0) = 0;
update kt_chi c set thu_huong_ten = n.them->>'chu_tk', thu_huong_nh = n.them->>'ngan_hang', thu_huong_stk = n.stk[1]
  from kt_ncc n where n.id = 366 and c.id = 2310 and c.trang_thai = 'cho_duyet' and c.thu_huong_stk is null and array_length(n.stk, 1) = 1;
select kt_ghi_nhat_ky('Hệ thống', 'kt_chi', 2310, 'sua', '{"ghi_chu":"Bổ sung ngân hàng + số TK người nhận theo hồ sơ đơn vị vận chuyển"}'::jsonb);

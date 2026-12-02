-- 02/12/2026 anh: "thêm 1 phần đối chiếu vận chuyển bên Hoá đơn & Thuế: lấy tất cả đơn chuyển tiền vào công ty, hoá đơn nào (phiếu thu có sẵn thông tin — kéo từ
-- phiếu thu sang), sử dụng hình thức vận chuyển nào".
-- → kt_dc_vc: mọi phiếu thu vào tài khoản ngân hàng trong kỳ (trang lọc mặc định TK công ty) + chứng từ Kiot của phiếu: hoá đơn được chia tiền (kt_kiot_hd_thu),
-- hoá đơn của phiếu cục phân bổ theo khách (kt_hd_thu_cuc2), đơn đặt của phiếu cọc TTDH / cọc phiếu thường (kt_coc_tt) + hoá đơn của đơn đặt đó.
-- 02/12 (sau): đơn đặt gửi thêm trạng thái Kiot (tt: 1 phiếu tạm · 2 đang giao · 3 hoàn thành · 4 huỷ) → trang tách "đơn cọc chưa đi hàng" khỏi "chưa gắn HĐ".
-- Mỗi chứng từ gửi ghi chú + cờ COD Kiot; trang đọc ghi chú ra hình thức vận chuyển (Nhất Tín, xe khách, nhân viên giao…). HĐ điện tử gắn phiếu lấy ở kt_hd_thu_ds. — Monsieur Claude
create or replace function public.kt_dc_vc(p_phien text, p_tu date, p_den date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v jsonb;
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  with t as materialized (
    select u.id, u.ngay, u.so_tien, u.tai_khoan_id, u.don_vi_id, u.loai_id, u.noi_dung, u.trang_thai, u.nguon, q.ma pma, q.doi_tac
      from kt_thu u join kt_tai_khoan k on k.id = u.tai_khoan_id and k.loai = 'ngan_hang'
      left join kt_kiot_so_quy q on u.nguon = 'kiot' and 'kiot:' || q.id = u.ma_nguon
     where not u.da_xoa and u.ngay between p_tu and p_den),
  ctt as materialized (select * from kt_coc_tt()),
  pm as materialized (select distinct pma from t where pma is not null),
  -- mã đơn đặt của phiếu cọc: TTDH<mã>-n hoặc cọc phiếu thường (kt_coc_tt)
  t2 as materialized (select t.id, coalesce(c.dh, case when t.pma like 'TTDH%' then regexp_replace(substr(t.pma, 3), '-[0-9]+$', '') end) dm
                        from t left join ctt c on c.ma = t.pma where t.pma is not null),
  dh as materialized (select t2.id, o.id o_id, o.ma from t2 join kt_kiot_dat_hang o on o.ma = t2.dm where t2.dm is not null),
  hx as materialized (select x.id hid, e->>'ma' ma from kt_kiot_hd_thu x cross join lateral jsonb_array_elements(x.ds) e where e->>'ma' in (select pma from pm)),
  a as (
    select t.id, hx.hid, 'hd' loai from t join hx on hx.ma = t.pma
    union select t.id, c.hoa_don_id, 'hd' from t join kt_hd_thu_cuc2() c on c.ma = t.pma where c.hoa_don_id is not null
    union select dh.id, h.id, 'hd' from dh join kt_kiot_hoa_don h on h.dat_hang_id = dh.o_id and h.trang_thai in (1, 3)
    union select dh.id, h.id, 'hd' from dh join kt_kiot_hoa_don h on h.ma_dat_hang = dh.ma and h.trang_thai in (1, 3)),
  ct as (
    select a.id, jsonb_build_object('loai', 'hd', 'ma', h.ma, 'ngay', (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'tong', h.tong, 'cn', h.chi_nhanh, 'gc', h.ghi_chu, 'cod', h.cod) j
      from a join kt_kiot_hoa_don h on h.id = a.hid
    union all
    select dh.id, jsonb_build_object('loai', 'dh', 'ma', o.ma, 'ngay', (o.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'tong', o.tong, 'cn', o.chi_nhanh, 'gc', o.ghi_chu, 'tt', o.trang_thai)
      from dh join kt_kiot_dat_hang o on o.id = dh.o_id)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', t.id, 'ngay', t.ngay, 'so_tien', t.so_tien, 'tk', t.tai_khoan_id, 'dv', t.don_vi_id, 'nd', t.noi_dung,
           'tt', t.trang_thai, 'nguon', t.nguon, 'loai', t.loai_id, 'pma', t.pma, 'khach', t.doi_tac,
           'ct', (select jsonb_agg(ct.j order by ct.j->>'loai' desc, ct.j->>'ma') from ct where ct.id = t.id))) order by t.ngay desc, t.id desc), '[]') into v
    from t;
  return v;
end $$;
revoke all on function public.kt_dc_vc(text, date, date) from public;
grant execute on function public.kt_dc_vc(text, date, date) to anon, authenticated;

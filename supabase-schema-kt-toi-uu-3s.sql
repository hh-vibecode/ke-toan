-- 08/12/2026: 3 hàm quá trần 3 s của vai anon khi chọn kỳ Năm (đánh giá skill kt-kiem-thu). Chỉ đổi cách tính cho nhanh, KẾT QUẢ GIỐNG HỆT (so md5 T9–T12, quý, năm).
-- Kèm chỉ mục mã đơn đặt Kiot (nhiều hàm tra đơn đặt theo mã). — Monsieur Claude
create index if not exists kt_kiot_dat_hang_ma_idx on kt_kiot_dat_hang (ma);

CREATE OR REPLACE FUNCTION public.kt_quy_cua_hang(p_phien text, p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- 08/12/2026: số dư đầu kỳ tính 1 lần / chi nhánh (trước: lặp lại từng ngày → kỳ năm quá 3 s). Kết quả không đổi. — Monsieur Claude
  perform kt_chan(p_phien, 'quy_ch');
  return coalesce((select jsonb_agg(jsonb_build_object('ngay', ng, 'cn', chi_nhanh, 'thu', thu, 'chi', chi, 'nop', nop, 'nhan', nhan, 'dau', dau) order by ng, chi_nhanh) from (
    select x.*, coalesce(dk.dau, 0) dau
    from (select (ngay at time zone 'Asia/Ho_Chi_Minh')::date ng, chi_nhanh,
      sum(so_tien) filter (where la_thu and coalesce(nhom,'') <> 'Chuyển rút' and ma !~ '^(TTD_|CTD_)') thu,
      sum(so_tien) filter (where not la_thu and coalesce(nhom,'') <> 'Chuyển rút' and ma !~ '^(TTD_|CTD_)') chi,
      sum(so_tien) filter (where not la_thu and nhom = 'Chuyển rút') nop,
      sum(so_tien) filter (where la_thu and nhom = 'Chuyển rút') nhan
    from kt_kiot_so_quy where trang_thai = '0' and phuong_thuc = 'Cash' and (ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den
    group by 1, 2) x
    left join (select q.chi_nhanh, sum(case when q.la_thu then q.so_tien else -q.so_tien end) dau from kt_kiot_so_quy q
        where q.trang_thai = '0' and q.phuong_thuc = 'Cash' and (q.ngay at time zone 'Asia/Ho_Chi_Minh')::date < p_tu
          and (q.nhom = 'Chuyển rút' or q.ma !~ '^(TTD_|CTD_)') group by 1) dk on dk.chi_nhanh = x.chi_nhanh) y), '[]');
end $function$;

CREATE OR REPLACE FUNCTION public.kt_dc_vc(p_phien text, p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v jsonb;
begin
  -- 08/12/2026: chứng từ đi kèm gom 1 lượt theo phiếu (trước: truy vấn con từng phiếu → kỳ năm quá 3 s). Kết quả không đổi. — Monsieur Claude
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
      from dh join kt_kiot_dat_hang o on o.id = dh.o_id),
  ctg as (select ct.id, jsonb_agg(ct.j order by ct.j->>'loai' desc, ct.j->>'ma') js from ct group by ct.id)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', t.id, 'ngay', t.ngay, 'so_tien', t.so_tien, 'tk', t.tai_khoan_id, 'dv', t.don_vi_id, 'nd', t.noi_dung,
           'tt', t.trang_thai, 'nguon', t.nguon, 'loai', t.loai_id, 'pma', t.pma, 'khach', t.doi_tac,
           'ct', ctg.js)) order by t.ngay desc, t.id desc), '[]') into v
    from t left join ctg on ctg.id = t.id;
  return v;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_tq_don(p_phien text, p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'tong_quan');
  return jsonb_build_object(
    'kenh', (select coalesce(jsonb_agg(jsonb_build_object('ten', ten, 'cn', cn, 'dt', dt, 'so', so) order by dt desc), '[]') from (
        select kt_kenh_ten(k.ten, h.chi_nhanh) ten, h.chi_nhanh cn, sum(h.tong) dt, count(*) so
          from kt_kiot_hoa_don h left join kt_kiot_kenh k on k.id = h.kenh_id
         where h.trang_thai in (1, 3) and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den group by 1, 2) x),
    -- nhóm CHA: doanh thu dòng hàng quy về tổng hoá đơn (đã trừ giảm giá HĐ); giá vốn HĐ chia cho các dòng theo tỷ lệ (SL × giá vốn hiện tại)
    'nhom', (select coalesce(jsonb_agg(jsonb_build_object('nhom', nhom, 'cn', cn, 'on', onl, 'dt', round(dt), 'gv', round(gv)) order by dt desc), '[]') from (
        -- 08/12/2026: cùng công thức, mỗi dòng hàng tra giá vốn 1 lần, tổng tiền / giá vốn hoá đơn bằng cửa sổ (trước: n² / hoá đơn → kỳ năm quá 3 s). — Monsieur Claude
        with h as materialized (select h.id, h.chi_nhanh, h.tong, h.gia_von, h.chi_tiet,
                 kt_dh_online(coalesce(kh.ten, (select k2.ten from kt_kiot_dat_hang o2 join kt_kiot_kenh k2 on k2.id = o2.kenh_id where h.kenh_id is null and h.dat_hang_id = o2.id limit 1)), h.chi_nhanh, h.khach_ten, h.khach_id) onl
            from kt_kiot_hoa_don h left join kt_kiot_kenh kh on kh.id = h.kenh_id
           where h.trang_thai in (1, 3) and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den),
        l as (select h.id, h.chi_nhanh, h.tong, h.gia_von, h.onl, d, (d->>'tien')::numeric tien,
                 (d->>'sl')::numeric * coalesce((select (e->>'gia_von')::numeric from kt_kiot_hang p, jsonb_array_elements(p.ton) e
                               where p.id = (d->>'sp')::bigint and e->>'cn' = h.chi_nhanh limit 1), 0) gvl
            from h cross join lateral jsonb_array_elements(h.chi_tiet) d),
        w as (select l.*, sum(tien) over (partition by id) t_tien, sum(gvl) over (partition by id) t_gv from l),
        g as (select coalesce(d->>'nhom', '(không nhóm)') nh, chi_nhanh cn, onl,
               sum((d->>'tien')::numeric * tong / nullif(t_tien, 0)) dt,
               sum(coalesce(gia_von, 0) * coalesce(gvl / nullif(t_gv, 0), (d->>'tien')::numeric / nullif(t_tien, 0))) gv
          from w group by 1, 2, 3)
        select kt_nhom_cha(nh) nhom, cn, onl, sum(dt) dt, sum(gv) gv from g group by 1, 2, 3) x),
    -- đơn đặt hàng tạo trong kỳ: đã đi hàng (Hoàn thành) / đã cọc chưa đi hàng / báo giá (không dấu vết tiền) / huỷ
    'don_ky', (select coalesce(jsonb_agg(jsonb_build_object('nhom', nhom, 'cn', cn, 'so', so, 'tong', tong, 'coc', coc)), '[]') from (
        select case when o.trang_thai = 4 and exists (select 1 from kt_kiot_hoa_don h4 where (h4.dat_hang_id = o.id or h4.ma_dat_hang = o.ma) and h4.trang_thai in (1, 3)) then 'di_hang' when o.trang_thai = 4 and coalesce(o.da_tra, 0) > 0 then 'huy' when o.trang_thai = 4 then 'bg_dong' when coalesce(o.tong, 0) = 0 and o.trang_thai = 3 then 'tang' when exists (select 1 from kt_kiot_hoa_don h2 where (h2.dat_hang_id = o.id or h2.ma_dat_hang = o.ma) and h2.cod and h2.trang_thai = 2) and not exists (select 1 from kt_kiot_hoa_don h3 where (h3.dat_hang_id = o.id or h3.ma_dat_hang = o.ma) and h3.trang_thai in (1, 3)) then 'huy' when o.trang_thai = 3 then 'di_hang'
                    when v.tinh_trang = 'da_hd' then 'di_hang' when v.tinh_trang = 'nghi_di' then 'nghi_di' when v.tinh_trang in ('cho', 'treo') then 'coc' else 'bao_gia' end nhom, o.chi_nhanh cn,
               count(*) so, sum(o.tong) tong, sum(case when o.trang_thai not in (3, 4) then coalesce(v.coc, 0) else 0 end) coc
          from kt_kiot_dat_hang o left join kt_kiot_khach k on k.id = o.khach_id left join kt_v_don_coc v on v.id = o.id
         where (o.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den group by 1, 2) x),
    -- TẤT CẢ đơn đã cọc chưa đi hàng (không theo kỳ) — doanh thu dự kiến
    'coc_cho', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'ma', o.ma, 'ngay', (o.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'cn', o.chi_nhanh,
                 'khach', o.khach_ten, 'nv', o.nv_ban, 'tong', o.tong, 'da_tra', o.da_tra, 'tra_truoc', coalesce(v.coc_tt, 0),
                 'ghi_chu', o.ghi_chu, 'coc', v.coc, 'tinh_trang', v.tinh_trang, 'ngay_hd', v.ngay_hd, 'hd_ma', v.hd_ma) order by o.ngay desc), '[]')
          from kt_kiot_dat_hang o left join kt_kiot_khach k on k.id = o.khach_id left join kt_v_don_coc v on v.id = o.id
         where v.tinh_trang in ('cho', 'treo')),
    -- 16/10/2026: đơn trước đây bị tính "đã cọc chưa đi hàng" nhưng thực ra đã có hoá đơn (gắn đơn / nghi đã đi hàng) — để kế toán soát
    'coc_loai', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'ma', o.ma, 'ngay', (o.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'cn', o.chi_nhanh,
                 'khach', o.khach_ten, 'nv', o.nv_ban, 'tong', o.tong, 'da_tra', o.da_tra, 'ghi_chu', o.ghi_chu, 'tinh_trang', v.tinh_trang, 'ngay_hd', v.ngay_hd, 'hd_ma', v.hd_ma)
                 order by o.ngay desc), '[]')
          from kt_kiot_dat_hang o join kt_v_don_coc v on v.id = o.id where v.tinh_trang in ('da_hd', 'nghi_di')));
end $function$;

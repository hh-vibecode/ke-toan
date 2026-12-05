-- 05/12/2026 kế toán: "check lại các phần chi phí này, phiếu chi thật chị đã chia cho từng nơi nhưng nay vào đây xem số cứ sai sai, sau khi có số thật thì dùng số thật trong báo cáo, không xài ước tính nữa, app nó vẫn cứ bù cho đủ ước tính".
-- (1) Phiếu chi thật của khoản ước tính chỉ cộng phần phiếu đã phân bổ cho đúng đơn vị của khoản (trước cộng cả loại chi mọi đơn vị → lương HT / CT / Shidai cùng ra 125.063.439).
-- (2) Tháng đã có phiếu thật (> 0) → P&L lấy phiếu thật, không bù phần thiếu so với ước tính; chưa có phiếu → dùng ước tính; "Chốt số thật" → 0. Monsieur Claude
CREATE OR REPLACE FUNCTION public.kt_pl_dinh_ky_thang(p_phien text, p_tu text, p_den text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_nay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  perform kt_chan(p_phien, 'pl');
  return (select coalesce(jsonb_agg(z), '[]') from (
    with th as (select to_char(g, 'YYYY-MM') thang, g::date d1, (g + interval '1 month - 1 day')::date d2,
                       case when g::date + interval '1 month' <= date_trunc('month', v_nay) then 1.0
                            when g::date = date_trunc('month', v_nay)::date then extract(day from v_nay) / extract(day from (g + interval '1 month - 1 day'))
                            else 0 end hs
                  from generate_series((greatest(p_tu, '2026-09') || '-01')::date, (p_den || '-01')::date, interval '1 month') g),
    cs as (select id dv, kiot_chi_nhanh cn from kt_don_vi where id in (2, 3, 4)),
    dsm as (select th.thang, cs.dv,
                   greatest(coalesce((select sum(h.tong) from kt_kiot_hoa_don h where h.trang_thai in (1, 3) and h.chi_nhanh = any(cs.cn)
                                       and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between th.d1 and least(th.d2, v_nay)), 0)
                         - coalesce((select sum(t.tong_tra) from kt_kiot_tra_hang t where coalesce(t.trang_thai, 1) = 1 and t.chi_nhanh = any(cs.cn)
                                       and (t.ngay at time zone 'Asia/Ho_Chi_Minh')::date between th.d1 and least(th.d2, v_nay)), 0), 0) dt
              from th cross join cs),
    dsw as (select thang, dv, dt / nullif(sum(dt) over (partition by thang), 0) w from dsm),
    k as (select d.*, th.thang, th.hs, coalesce(d.loai_con_id, d.loai_id) muc,
                 exists (select 1 from kt_pl_dinh_ky_chot c where c.dinh_ky_id = d.id and c.thang = th.thang) chot
            from kt_pl_dinh_ky d join th on th.thang >= d.tu_thang and (d.den_thang is null or th.thang <= d.den_thang) where not d.da_xoa),
    t as (select k.*, k.so_tien * k.hs so_tien_ky, case when k.kieu = 'uoc_tinh' then coalesce((select sum(h.tien) from kt_v_chi_ht h
                   where h.thang = k.thang and h.loai_id in (select kt_loai_cay(k.muc))
                     -- 05/12 kế toán: phiếu thật chỉ tính phần đã phân bổ cho ĐÚNG đơn vị của khoản (khoản chia % doanh số / không phân bổ → mọi đơn vị)
                     and (k.phan_bo_ds or jsonb_typeof(k.phan_bo) is distinct from 'array' or jsonb_array_length(k.phan_bo) = 0
                          or h.don_vi_id in (select (p->>'don_vi_id')::int from jsonb_array_elements(k.phan_bo) p))), 0) end thuc from k),
    s as (select t.*, case when kieu = 'luon' then so_tien_ky when chot or thuc > 0 then 0 else so_tien_ky end them /* 05/12: có phiếu thật thì dùng phiếu thật, không bù cho đủ ước tính */ from t),
    -- chia cố định (phan_bo) / không chia
    r as (select s.id, s.ten, s.kieu, s.thang, s.muc loai, s.so_tien, s.so_tien_ky, s.hs, s.thuc, s.chot, s.them,
                 (pb->>'don_vi_id')::int dv, case when pb is null then s.them else s.them * (pb->>'so_tien')::numeric / s.so_tien end raw, false theo_ds
            from s left join lateral jsonb_array_elements(case when jsonb_array_length(s.phan_bo) > 0 then s.phan_bo end) pb on true
           where not s.phan_bo_ds or not exists (select 1 from dsw where dsw.thang = s.thang and dsw.w > 0)
          union all
          -- chia % doanh số tháng đó
          select s.id, s.ten, s.kieu, s.thang, s.muc, s.so_tien, s.so_tien_ky, s.hs, s.thuc, s.chot, s.them, w.dv, s.them * w.w, true
            from s join dsw w on w.thang = s.thang and w.w > 0 where s.phan_bo_ds),
    -- làm tròn từng phần, phần lẻ dồn vào dòng cuối → tổng các phần = đúng số khoản (09/11 anh: số và chi tiết phải khớp tuyệt đối)
    rr as (select r.*, row_number() over (partition by id, thang order by dv nulls first) rn, count(*) over (partition by id, thang) cnt,
                  sum(round(raw)) over (partition by id, thang) tong_tron from r)
    select id, ten, kieu, thang, loai, so_tien, round(so_tien_ky) so_tien_ky, round(hs, 4) he_so, round(thuc) thuc, chot, round(them) them, dv,
           case when rn = cnt then round(raw) + round(them) - tong_tron else round(raw) end tien, theo_ds
      from rr) z);
end $function$
;

-- CÔNG NỢ THEO KỲ (09/12/2026, anh: "chỗ công nợ khách hàng cũng chưa thấy sửa filter" → anh chọn "Nợ HĐ trong kỳ").
-- kt_cong_no_dt thêm p_tu / p_den (tuỳ chọn). Bỏ trống = Y HỆT bản cũ (Tổng quan, Xuất dữ liệu, đếm chuông vẫn gọi không kỳ).
-- Có kỳ: mỗi khách / NCC chỉ tính PHẦN CÒN NỢ (tính tới hôm nay, chia FIFO như cũ) của các hoá đơn / phiếu nhập LẬP TRONG KỲ:
--   no, tong_ct, COD / chưa lấy / sẽ trả, tuổi nợ, đến hạn, quá hạn đều theo các chứng từ trong kỳ; phần nợ trước 2026 (không gắn chứng từ) không thuộc kỳ nào.
--   Khách trả trước (nợ âm) không gắn hoá đơn → giữ nguyên số hôm nay. no_tong = tổng nợ hôm nay (để đối chiếu).
-- Monsieur Claude
drop function if exists public.kt_cong_no_dt(text, text);
create or replace function public.kt_cong_no_dt(p_phien text, p_loai text default 'kh', p_tu date default null, p_den date default null)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare hom date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; r jsonb; han int; ky boolean := p_tu is not null or p_den is not null;
begin
  perform kt_chan(p_phien, case when p_loai = 'ncc' then 'ncc' else 'khach_hang' end);
  select coalesce(nullif(gia_tri, '')::int, 30) into han from kt_cai_dat where khoa = case when p_loai = 'ncc' then 'han_no_ncc_ngay' else 'han_no_kh_ngay' end;
  han := coalesce(han, 30);
  with dt as (
    select id, ma, ten, sdt, cong_no no, tong_mua tong from kt_kiot_khach where p_loai = 'kh' and cong_no <> 0
    union all select id, ma, ten, sdt, cong_no, tong_nhap from kt_kiot_ncc where p_loai = 'ncc' and cong_no <> 0),
  ct as (   -- hoá đơn bán (khách) / phiếu nhập (NCC) đã hoàn thành
    select khach_id dt_id, id, ngay, chi_nhanh, tong, nv_ban nv, cod, ghi_chu, da_tra from kt_kiot_hoa_don where p_loai = 'kh' and trang_thai in (1, 3) and tong > 0
    union all select ncc_id, id, ngay, chi_nhanh, tong, null, null::boolean, null::text, null::numeric from kt_kiot_nhap_hang where p_loai = 'ncc' and trang_thai = 3 and tong > 0),
  lk as (select ct.*, d.no, sum(ct.tong) over (partition by ct.dt_id order by ct.ngay desc, ct.id desc) cum
           from ct join dt d on d.id = ct.dt_id where d.no > 0),
  pb0 as (select dt_id, id, chi_nhanh, ngay ngay_tz, (ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay, tong, least(tong, no - (cum - tong)) phan, cod, ghi_chu, da_tra from lk where cum - tong < no),
  -- 28/10/2026 PA3: chia phần còn nợ của từng hoá đơn theo SỐ TIỀN (sẽ trả hàng → COD → chưa lấy hàng → nợ thật), không gán cả hoá đơn 1 loại
  pb as (select pb0.*, case when p_loai = 'kh' then kt_no_tach_hd(id, phan, cod, ghi_chu, ngay_tz, da_tra) end s from pb0
           where (p_tu is null or ngay >= p_tu) and (p_den is null or ngay <= p_den)),
  g as (select dt_id, sum(phan) da_gan, sum(tong) tong_ct, min(ngay) cu_nhat, count(*) so_ct, (array_agg(chi_nhanh order by ngay desc))[1] cn,
          sum(phan) filter (where hom - ngay <= 30) b1, sum(phan) filter (where hom - ngay between 31 and 60) b2,
          sum(phan) filter (where hom - ngay between 61 and 90) b3, sum(phan) filter (where hom - ngay > 90) b4,
          sum((s->>'cod')::numeric) n_cod, sum((s->>'cl')::numeric) n_cl, sum((s->>'tra')::numeric) n_tra,
          count(*) filter (where (s->>'tra_lau')::boolean) tra_lau, sum((s->>'coc_ngoai')::numeric) coc_ngoai
          from pb group by 1),
  cn_cuoi as (select distinct on (dt_id) dt_id, chi_nhanh, nv from ct order by dt_id, ngay desc),
  ns as (select id, ten, bo_phan_id, array(select lower(btrim(x)) from unnest(ten_kiot || ten) x) ten_kt from kt_nhan_su),
  -- có kỳ: nợ = phần còn nợ của chứng từ trong kỳ; khách không có chứng từ còn nợ trong kỳ bị bỏ (trừ khách trả trước)
  v as (select d.id, d.ma, d.ten, d.sdt, d.tong, d.no no_tong, g.*,
          case when ky and d.no > 0 then coalesce(g.da_gan, 0) else d.no end no,
          case when ky then 0 else greatest(d.no - coalesce(g.da_gan, 0), 0) end truoc
        from dt d left join g on g.dt_id = d.id where not ky or d.no < 0 or coalesce(g.da_gan, 0) > 0)
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'ma', d.ma, 'ten', d.ten, 'sdt', d.sdt, 'no', d.no, 'no_tong', d.no_tong, 'tong', d.tong,
      'cn', coalesce(d.cn, c.chi_nhanh), 'so_ct', coalesce(d.so_ct, 0), 'cu_nhat', d.cu_nhat, 'tuoi', hom - d.cu_nhat,
      'b1', coalesce(d.b1, 0), 'b2', coalesce(d.b2, 0), 'b3', coalesce(d.b3, 0), 'b4', coalesce(d.b4, 0),
      'truoc_2026', d.truoc, 'nv', coalesce(ng.ten, nk.ten, c.nv), 'nv_id', coalesce(ng.id, nk.id), 'nv_gan', pt.nhan_su_id is not null, 'nv_kiot', c.nv, 'han', han,
      'no_cod', coalesce(d.n_cod, 0), 'no_chua_lay', coalesce(d.n_cl, 0), 'no_tra_hang', coalesce(d.n_tra, 0),
      'no_that', d.no - coalesce(d.n_cod, 0) - coalesce(d.n_cl, 0) - coalesce(d.n_tra, 0), 'tra_lau', coalesce(d.tra_lau, 0), 'coc_ngoai', coalesce(d.coc_ngoai, 0),
      'tong_ct', coalesce(d.tong_ct, 0) + d.truoc, 'den_han', d.cu_nhat + han,
      'qua_han', case when d.no > 0 and d.cu_nhat is not null then greatest(hom - (d.cu_nhat + han), 0) end) order by d.no desc), '[]') into r
    from v d left join cn_cuoi c on c.dt_id = d.id
    left join kt_cong_no_pt pt on pt.loai = p_loai and pt.dt_id = d.id left join ns ng on ng.id = pt.nhan_su_id
    left join lateral (select n.id, n.ten from ns n where c.nv is not null and lower(btrim(c.nv)) = any(n.ten_kt) limit 1) nk on true;
  return r;
end $function$;
revoke execute on function public.kt_cong_no_dt(text, text, date, date) from public;
grant execute on function public.kt_cong_no_dt(text, text, date, date) to anon, authenticated;

-- KHO SỔ THUẾ — TỒN HIỆN TẠI = tồn file chốt kỳ − hoá đơn xuất sau ngày chốt (03/12/2026, anh: "tồn kho công ty hình như
-- hệ thống không tự trừ tồn từ các hoá đơn xuất ra trong tháng, check lại").
-- Trước: trang Kho sổ thuế chỉ hiện số file (chốt 31/10); chỉ Lập HĐ từ kho trừ ngầm, và sót 51/137 dòng HĐ T11 vì:
--   (1) HĐ ghi mã gốc "HN-141026-02" còn file NXT tách biến thể "HN-141026-02.1/.2/.3" → nay trừ lần lượt .1 → .2 → … (hết .1 mới sang .2);
--   (2) HĐ điều chỉnh giảm (khách trả) để tên hàng trong ngoặc kép → nay đọc tên trong ngoặc, cộng lại tồn;
--   (3) hàng bán theo tên thương mại không có mã (nến…) / phí vận chuyển → kế toán GÁN MÃ 1 lần theo tên (bảng kt_thue_ma_gan),
--       các HĐ sau cùng tên tự trừ; gán "bỏ qua" = không phải hàng tồn kho.
-- Một hàm tính chung kt_thue_tru_ma cho cả trang Kho sổ thuế lẫn Lập HĐ từ kho (số liệu liên kết). — Monsieur Claude

create table if not exists kt_thue_ma_gan (
  hkd text not null, ten text not null,        -- ten = tên hàng trên HĐ đã chuẩn hoá (kt_thue_ten_chuan)
  ma text,                                      -- mã sổ thuế (mã đủ hoặc mã gốc có biến thể); null = bỏ qua, không phải hàng tồn
  boi text, luc timestamptz default now(), primary key (hkd, ten));
alter table kt_thue_ma_gan enable row level security;
revoke all on kt_thue_ma_gan from anon, authenticated;

-- Tên hàng dùng để tra: HĐ điều chỉnh "Điều chỉnh giảm số lượng mã hàng " X " số thứ tự…" → X
create or replace function kt_thue_ten_hd(p_ten text) returns text language sql immutable as $$
  select trim(case when p_ten ~* '^\s*điều chỉnh' then coalesce(substring(p_ten from '"(.*)"\s*số thứ tự'), substring(p_ten from '"(.*)"'), p_ten) else p_ten end)
$$;
create or replace function kt_thue_ten_chuan(p_ten text) returns text language sql immutable as $$
  select lower(regexp_replace(trim(kt_thue_ten_hd(p_ten)), '\s+', ' ', 'g'))
$$;

-- Mọi dòng hàng HĐ sau ngày chốt kỳ mới nhất của 1 đơn vị, kèm cách khớp. sl dương = xuất (trừ tồn), âm = nhập / khách trả (cộng tồn).
-- cach: 'ma' (đúng mã) · 'model' (mã model trên HĐ nằm trong tên đúng 1 mã file) · 'bien_the' (mã gốc, trừ lần lượt các biến thể .1 .2 …) · 'bo_qua' (gán bỏ qua / điều chỉnh giá) · 'chua' (chưa trừ được)
create or replace function kt_thue_dong_sau_chot(p_hkd text)
returns table (ngay date, so_hd text, hd_ma text, stt int, ten text, sl numeric, don_gia numeric, thanh_tien numeric,
               ma_hd text, gan boolean, ma text, cach text, ky text, den date)
language plpgsql stable security definer set search_path = public as $$
declare v_ky text; v_den date;
begin
  select k.ky into v_ky from (select distinct x.ky from kt_thue_xnt x where x.hkd = p_hkd) k order by kt_thue_ky_den(k.ky) desc nulls last limit 1;
  if v_ky is null then return; end if;
  v_den := kt_thue_ky_den(v_ky);
  return query
  with d as (
      select h.ngay, h.so_hd, h.hd_ma, h.stt, h.ten, h.sl, h.don_gia, h.thanh_tien,
             kt_thue_ma_dong(h.ma, kt_thue_ten_hd(h.ten)) ma_hd,
             (h.ten ~* '^\s*điều chỉnh' and h.ten !~* 'số lượng') dc_gia
        from kt_thue_hd_dong h where p_hkd = 'CTY' and h.ngay > v_den and h.tinh_chat in (1, 2)
      union all
      select h.ngay, h.so_hd, h.ma_ngoai, null::int, h.ten, case h.chieu when 'ra' then h.sl else -h.sl end, h.don_gia, h.thanh_tien,
             upper(h.ma), false
        from kt_thue_hd h where p_hkd <> 'CTY' and h.hkd = p_hkd and h.ngay > v_den and h.ma is not null),
    g as (select d.*, mg.ma ma_gan, (mg.ten is not null) co_gan
            from d left join kt_thue_ma_gan mg on mg.hkd = p_hkd and mg.ten = kt_thue_ten_chuan(d.ten)),
    f as (select upper(x.ma) ma, upper(regexp_replace(x.ma, '\.\d+$', '')) goc, upper(x.ten) ten from kt_thue_xnt x where x.hkd = p_hkd and x.ky = v_ky),
    m as (select g.*, case when g.co_gan then upper(g.ma_gan) else g.ma_hd end mm from g),
    k as (select m.*,
            case when m.dc_gia or (m.co_gan and m.ma_gan is null) then 'bo_qua'
                 when exists (select 1 from f where f.ma = m.mm) then 'ma'
                 when exists (select 1 from f where f.goc = m.mm and f.ma <> f.goc) then 'bien_the' end c1,
            -- mã model trên HĐ nằm trong tên hàng file NXT ("…, model: DPT0424-07") và chỉ đúng 1 mã → mã file đó
            case when m.mm ~ '[0-9]' and m.mm ~ '[A-Z]' and length(m.mm) >= 5
                 then (select min(f.ma) from f where f.ten like '%' || m.mm || '%' having count(*) = 1) end ma_model
          from m)
  select k.ngay, k.so_hd, k.hd_ma, k.stt, k.ten, k.sl, k.don_gia, k.thanh_tien, k.ma_hd, k.co_gan,
         case when k.c1 is null and k.ma_model is not null then k.ma_model else k.mm end,
         coalesce(k.c1, case when k.ma_model is not null then 'model' else 'chua' end),
         v_ky, v_den
    from k;
end $$;
revoke all on function kt_thue_dong_sau_chot(text) from public, anon, authenticated;

-- Số lượng trừ theo từng mã file (đã chia mã gốc cho biến thể: hết tồn .1 mới sang .2; biến thể cuối nhận phần dư; trả lại cộng vào .1)
create or replace function kt_thue_tru_ma(p_hkd text)
returns table (ma text, sl numeric) language sql stable security definer set search_path = public as $$
  with d as (select * from kt_thue_dong_sau_chot(p_hkd)),
    ky as (select distinct d.ky from d limit 1),
    thang as (select d.ma, sum(d.sl) sl from d where d.cach in ('ma', 'model') group by 1),
    goc as (select d.ma goc, sum(d.sl) q from d where d.cach = 'bien_the' group by 1),
    bt as (select upper(x.ma) ma, g.goc, g.q, greatest(x.cuoi_sl, 0) s,
                  row_number() over (partition by g.goc order by nullif(substring(x.ma from '\.(\d+)$'), '')::int nulls first, x.ma) rn,
                  count(*) over (partition by g.goc) n
             from goc g join kt_thue_xnt x on x.hkd = p_hkd and x.ky = (select ky from ky)
              and upper(regexp_replace(x.ma, '\.\d+$', '')) = g.goc and upper(x.ma) <> g.goc),
    bt2 as (select bt.*, coalesce(sum(s) over (partition by goc order by rn rows between unbounded preceding and 1 preceding), 0) truoc from bt),
    chia as (select bt2.ma, case when q <= 0 then case when rn = 1 then q else 0 end
                                 when rn = n then greatest(q - truoc, 0)
                                 else greatest(least(s, q - truoc), 0) end sl from bt2)
  select ma, sum(sl) from (select * from thang union all select * from chia) z group by 1 having sum(sl) <> 0
$$;
revoke all on function kt_thue_tru_ma(text) from public, anon, authenticated;

-- Trang Kho sổ thuế: số trừ theo mã + danh sách dòng HĐ sau ngày chốt (để kế toán thấy dòng nào chưa trừ được và gán mã)
create or replace function kt_thue_ton_ht(p_phien text, p_hkd text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_ky text; v_den date;
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  select k.ky into v_ky from (select distinct x.ky from kt_thue_xnt x where x.hkd = p_hkd) k order by kt_thue_ky_den(k.ky) desc nulls last limit 1;
  v_den := kt_thue_ky_den(v_ky);
  return jsonb_build_object('ky', v_ky, 'den', v_den,
    'tru', coalesce((select jsonb_object_agg(t.ma, t.sl) from kt_thue_tru_ma(p_hkd) t), '{}'),
    'dong', coalesce((select jsonb_agg(jsonb_build_object('ngay', d.ngay, 'so_hd', d.so_hd, 'hd_ma', d.hd_ma, 'ten', d.ten, 'sl', d.sl,
        'don_gia', d.don_gia, 'thanh_tien', d.thanh_tien, 'ma_hd', d.ma_hd, 'gan', d.gan, 'ma', d.ma, 'cach', d.cach,
        'tc', kt_thue_ten_chuan(d.ten)) order by d.ngay desc, d.so_hd desc, d.stt) from kt_thue_dong_sau_chot(p_hkd) d), '[]'));
end $$;

-- Gán mã cho tên hàng trên HĐ (p_ma = '' → bỏ qua, không phải hàng tồn; p_xoa = true → bỏ gán)
create or replace function kt_thue_ma_gan_luu(p_phien text, p_hkd text, p_ten text, p_ma text, p_xoa boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; v_ten text := kt_thue_ten_chuan(p_ten);
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  if coalesce(v_ten, '') = '' then raise exception 'Thiếu tên hàng'; end if;
  if p_xoa then delete from kt_thue_ma_gan where hkd = p_hkd and ten = v_ten;
  else insert into kt_thue_ma_gan (hkd, ten, ma, boi, luc) values (p_hkd, v_ten, nullif(upper(trim(p_ma)), ''), coalesce(u.ho_ten, u.ten_dang_nhap), now())
         on conflict (hkd, ten) do update set ma = excluded.ma, boi = excluded.boi, luc = now(); end if;
  perform kt_ghi_nhat_ky(coalesce(u.ho_ten, u.ten_dang_nhap), 'kt_thue_ma_gan', null, case when p_xoa then 'xoa' else 'sua' end,
    jsonb_build_object('hkd', p_hkd, 'ten', v_ten, 'ma', p_ma));
end $$;

-- Lập HĐ từ kho: phần HĐ đã xuất sau ngày chốt dùng chung kt_thue_tru_ma (trước tự cộng riêng, sót mã gốc / HĐ điều chỉnh / tên gán)
create or replace function kt_thue_lap_nguon(p_phien text, p_hkd text, p_bo_don bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_ky text; v_den date; v_cn text := case p_hkd when 'HT' then 'Đồ thờ Hiền Thủy' when 'CT' then 'Đồ Thờ Chánh Tâm' else 'Tổng kho sỉ Shidai' end; r jsonb;
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  select ky into v_ky from (select distinct ky from kt_thue_xnt where hkd = p_hkd) k order by kt_thue_ky_den(ky) desc nulls last limit 1;
  if v_ky is null then return jsonb_build_object('ky', null, 'ds', '[]'::jsonb, 'nhom', '[]'::jsonb); end if;
  v_den := kt_thue_ky_den(v_ky);
  with dung as (   -- đã dùng sau ngày chốt kỳ
         -- đơn lập trong app CHƯA xuất HĐ (đơn đã xuất nằm trong HĐ bên dưới) — trừ đơn đang sửa
         select upper(d->>'ma') ma, sum((d->>'sl')::numeric) sl from kt_thue_don o, jsonb_array_elements(o.dong) d
          where o.hkd = p_hkd and o.ngay > v_den and o.id is distinct from p_bo_don and o.trang_thai <> 'Đã xuất HĐ' group by 1
         union all   -- HĐ đã xuất sau ngày chốt (hàm chung với trang Kho sổ thuế)
         select t.ma, t.sl from kt_thue_tru_ma(p_hkd) t),
       kiot as (
         select upper(k.ma) ma, coalesce(p.ten, n.ten, k.nhom) cha, (e->>'ton')::numeric ton, (e->>'gia_von')::numeric gv
           from kt_kiot_hang k cross join lateral jsonb_array_elements(k.ton) e
           left join kt_kiot_nhom n on n.id = k.nhom_id left join kt_kiot_nhom p on p.id = n.cha_id
          where e->>'cn' = v_cn),
       ss as (
         select x.ma, x.ten, x.dvt, coalesce(nullif(x.gia_nhap, 0), round(x.cuoi_tien / nullif(x.cuoi_sl, 0))) gv,
                x.cuoi_sl - coalesce((select sum(sl) from dung where dung.ma = upper(x.ma)), 0) con,
                coalesce((select sum(sl) from dung where dung.ma = upper(x.ma)), 0) da_xuat,
                k.ton tt, coalesce(case when p_hkd <> 'CTY' then k.cha end, x.chung_loai, '(chưa có nhóm)') nhom
           from kt_thue_xnt x left join kiot k on k.ma = upper(x.ma)
          where x.hkd = p_hkd and x.ky = v_ky)
  select jsonb_build_object('ky', v_ky, 'den', v_den, 'cn', v_cn,
    'ds', coalesce((select jsonb_agg(jsonb_build_object('ma', ma, 'ten', ten, 'dvt', dvt, 'gv', gv, 'con', con, 'da_xuat', da_xuat, 'tt', tt, 'nhom', nhom) order by con * coalesce(gv, 0) desc) from ss), '[]'),
    'nhom', coalesce((select jsonb_agg(jsonb_build_object('nhom', g, 'ss', s, 'tt', t) order by s - t desc) from (
        select coalesce(a.g, b.g) g, coalesce(a.s, 0) s, coalesce(b.t, 0) t
          from (select nhom g, sum(greatest(con, 0) * coalesce(gv, 0)) s from ss group by 1) a
          full join (select cha g, sum(ton * coalesce(gv, 0)) t from kiot where ton > 0 group by 1) b on b.g = a.g) z
       where s > 0), '[]'),
    'ts', coalesce((select jsonb_object_agg(nhom, jsonb_build_object('ts', thue_suat, 'boi', boi, 'luc', luc)) from kt_thue_nhom_ts where hkd = p_hkd), '{}'),
    -- HĐ MISA đã trừ sau ngày chốt kỳ (công ty THT): số HĐ, số dòng, dòng chưa trừ được (xem / gán mã ở trang Kho sổ thuế), HĐ chưa lấy được dòng hàng
    'hd_tru', case when p_hkd = 'CTY' then jsonb_build_object(
        'so_hd', (select count(distinct hd_ma) from kt_thue_hd_dong where ngay > v_den),
        'so_dong', (select count(*) from kt_thue_hd_dong where ngay > v_den and tinh_chat in (1, 2)),
        'khong_khop', (select count(*) from kt_thue_dong_sau_chot(p_hkd) d where d.cach = 'chua'),
        'chua_xml', (select count(*) from kt_thue_hd h where h.hkd = 'CTY' and h.chieu = 'ra' and h.ngay > v_den
                      and not exists (select 1 from kt_thue_hd_xml x where x.hd_ma = h.ma_ngoai and x.loi is null))) end) into r;
  return r;
end $$;

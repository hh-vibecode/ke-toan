-- 08/12/2026 (đánh giá skill kt-kiem-thu, đợt 3): bỏ hàm không nơi nào gọi (web, Edge, cron, trigger, hàm khác, view, script — soát lại ngay trước khi bỏ).
-- Cần khôi phục: chạy phần KHÔI PHỤC bên dưới (định nghĩa nguyên văn lúc bỏ). — Monsieur Claude

drop function if exists kt_ung_vien_hd_vao();
drop function if exists kt_loai_no(p_hd bigint, p_cod boolean, p_ghi_chu text);
drop function if exists kt_luu_loai_no(p_phien text, p_hd bigint, p_loai text);
drop function if exists kt_hd_pdf_bu();
drop function if exists kt_ds_nap_thue(p_phien text, p_hkd text);
drop function if exists kt_chat_xoa(p_phien text, p_id bigint);
drop function if exists kt_hkd_chi_nhanh(p text);
drop function if exists kt_chua_kiot(c kt_chi);
drop function if exists kt_luu_thu_muc(p_phien text, p_ncc bigint, p_ten text, p_cha text);
drop function if exists kt_luu_nhan_su(p_phien text, p_dong jsonb);
drop function if exists kt_hh_doi_chieu(p_phien text, p_tu date, p_den date);
drop function if exists kt_kiem_sao_luu();
drop function if exists kt_dm_de_xuat();
drop function if exists kt_kd_kiot(p_phien text);

/* ===== KHÔI PHỤC =====
CREATE OR REPLACE FUNCTION public.kt_ung_vien_hd_vao()
 RETURNS TABLE(chi_id bigint, hd_ma text, so_hd text, ky_hieu text, ngay_hd date, ncc text, mst text, tong numeric, diem numeric, n_hd integer, n_chi integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with c as (select id, so_tien, ngay_tt, coalesce(thu_huong_ten, '') ten, coalesce(noi_dung, '') || ' ' || coalesce(ghi_chu, '') nd from kt_chi
              where not da_xoa and trang_thai = 'da_tt' and co_hd_do and not coalesce(hd_do_nhan, false)
                and not exists (select 1 from kt_chi_hd g where g.chi_id = kt_chi.id)),
       h as (select ma_ngoai, so_hd, ky_hieu, ngay, nguoi_mua ncc, mst, tong from kt_thue_hd
              where nguon like 'misabot:%' and ma_ngoai is not null and not exists (select 1 from kt_chi_hd g where g.hd_ma = kt_thue_hd.ma_ngoai)),
       p as (select c.id chi_id, h.*, greatest(kt_diem_ten(c.ten, h.ncc), kt_diem_ten(c.nd, h.ncc)) diem from c join h
               on abs(h.tong - c.so_tien) <= 1000 and h.ngay between c.ngay_tt - 45 and c.ngay_tt + 60)
  select chi_id, ma_ngoai, so_hd, ky_hieu, ngay, ncc, mst, tong, diem,
         (count(*) over (partition by chi_id))::int, (count(*) over (partition by ma_ngoai))::int from p;
$function$;

CREATE OR REPLACE FUNCTION public.kt_loai_no(p_hd bigint, p_cod boolean, p_ghi_chu text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  -- 16/10/2026 (soát số thật): sales ghi "thu cod 1.300.000" / "Ship COD" / "ĐƠN COD" ở ghi chú, hiếm khi tick ô COD Kiot
  select coalesce((select loai from kt_no_phan_loai where hoa_don_id = p_hd),
    case when coalesce(p_cod, false) then 'cod'
         when p_ghi_chu ~* '\mcod\M|thu hộ|thu ho\M' and p_ghi_chu !~* '(không|khong|ko|k)\s+(thu\s+)?cod' then 'cod'
         when p_ghi_chu ~* '(chưa|chua)\s*(lấy|lay|nhận|nhan|giao|lây)|gửi lại|gui lai|giữ hàng|giu hang|để lại|de lai|hẹn lấy|hen lay|chưa đi hàng|chua di hang' then 'chua_lay'
         else 'that' end);
$function$;

CREATE OR REPLACE FUNCTION public.kt_luu_loai_no(p_phien text, p_hd bigint, p_loai text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung;
begin
  u := kt_chan(p_phien, 'khach_hang', true);
  if not exists (select 1 from kt_kiot_hoa_don where id = p_hd) then raise exception 'Không tìm thấy hoá đơn'; end if;
  if coalesce(p_loai, '') = '' then delete from kt_no_phan_loai where hoa_don_id = p_hd;
  elsif p_loai not in ('that', 'cod', 'chua_lay') then raise exception 'Loại nợ không hợp lệ';
  else insert into kt_no_phan_loai (hoa_don_id, loai, sua_boi) values (p_hd, p_loai, u.ho_ten)
       on conflict (hoa_don_id) do update set loai = excluded.loai, sua_boi = excluded.sua_boi, sua_luc = now(); end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_no_phan_loai', p_hd, 'sua', jsonb_build_object('loai', p_loai));
end $function$;

CREATE OR REPLACE FUNCTION public.kt_hd_pdf_bu()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'cron'
AS $function$
declare c text; con_ra int; con_vao int; dung_ra boolean; dung_vao boolean;
begin
  select count(*) into con_ra from kt_hd_can_pdf_xem('ra', 5000);
  select count(*) into con_vao from kt_hd_can_pdf_xem('vao', 5000);
  dung_ra := con_ra > 0 and not exists (select 1 from kt_hd_pdf where chieu = 'ra' and luc > now() - interval '20 minutes');
  dung_vao := con_vao > 0 and not exists (select 1 from kt_hd_pdf where chieu = 'vao' and luc > now() - interval '20 minutes');
  if (con_ra = 0 or dung_ra) and (con_vao = 0 or dung_vao) then
    perform cron.unschedule('kt-hd-pdf-bu');
    insert into kt_nhat_ky (nguoi, bang, hanh_dong, du_lieu) values ('Hệ thống', 'kt_hd_pdf', 'tai_pdf_hd_bu_xong',
      jsonb_build_object('con_ra', con_ra, 'con_vao', con_vao,
        'ra', (select count(*) from kt_hd_pdf where chieu = 'ra'), 'vao', (select count(*) from kt_hd_pdf where chieu = 'vao')));
    return 'xong · còn ' || con_ra || ' ra · ' || con_vao || ' vào không tải được';
  end if;
  if con_ra > 0 and not dung_ra then select command into c from cron.job where jobname = 'kt-hd-pdf-ra'; execute c; end if;
  if con_vao > 0 and not dung_vao then select command into c from cron.job where jobname = 'kt-hd-pdf-vao'; execute c; end if;
  return con_ra || ' ra · ' || con_vao || ' vào';
end $function$;

CREATE OR REPLACE FUNCTION public.kt_ds_nap_thue(p_phien text, p_hkd text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  return coalesce((select jsonb_agg(to_jsonb(n) order by n.nap_luc desc) from (select * from kt_thue_nap where hkd = p_hkd order by nap_luc desc limit 10) n), '[]');
end $function$;

CREATE OR REPLACE FUNCTION public.kt_chat_xoa(p_phien text, p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung;
begin
  u := kt_chan(p_phien);
  if coalesce(current_setting('kt.chi_xem', true), '') = '1' then raise exception 'Đang Xem như — không gửi / sửa tin thay người khác'; end if;
  update kt_tin_nhan set da_xoa = true where id = p_id and nguoi_id = u.id;
  if not found then raise exception 'Chỉ xoá được tin của mình'; end if;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_hkd_chi_nhanh(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p when 'HT' then 'Đồ thờ Hiền Thủy' when 'CT' then 'Đồ Thờ Chánh Tâm' when 'CTY' then 'Tổng kho sỉ Shidai' when 'SD' then 'Tổng kho sỉ Shidai' end;   -- 12/10: Shidai = công ty THT
$function$;

CREATE OR REPLACE FUNCTION public.kt_chua_kiot(c kt_chi)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select not c.da_xoa and c.trang_thai = 'da_tt' and c.nguon <> 'kiot' and c.kiot = 'khong' and c.ngay_tt >= date '2026-09-01'
     and exists (select 1 from kt_tai_khoan t where t.id = c.tai_khoan_id and coalesce(array_length(t.kiot_ma, 1), 0) > 0);
$function$;

CREATE OR REPLACE FUNCTION public.kt_luu_thu_muc(p_phien text, p_ncc bigint, p_ten text, p_cha text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung; v_id bigint;
begin
  u := kt_chan(p_phien, 'ncc', true);
  if nullif(trim(p_ten), '') is null then raise exception 'Nhập tên thư mục'; end if;
  insert into kt_ncc_thu_muc (ncc_id, ten, cha, tao_boi) values (p_ncc, trim(p_ten), nullif(trim(p_cha), ''), u.ho_ten) returning id into v_id;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_ncc_thu_muc', v_id, 'them', jsonb_build_object('ncc_id', p_ncc, 'ten', p_ten, 'cha', p_cha));
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_luu_nhan_su(p_phien text, p_dong jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung := kt_chan(p_phien, 'phan_quyen', true); v_id int := (p_dong->>'id')::int; v_ten text := btrim(regexp_replace(coalesce(p_dong->>'ten', ''), '\s+', ' ', 'g'));
  v_kt text[] := coalesce(array(select btrim(x) from jsonb_array_elements_text(coalesce(p_dong->'ten_kiot', '[]'::jsonb)) x where btrim(x) <> ''), '{}');
begin
  if length(v_ten) < 2 then raise exception 'Nhập họ tên'; end if;
  if (p_dong->>'bo_phan_id') is not null and not exists (select 1 from kt_don_vi where id = (p_dong->>'bo_phan_id')::int and la_bo_phan) then raise exception 'Bộ phận không hợp lệ'; end if;
  if exists (select 1 from kt_nhan_su where lower(ten) = lower(v_ten) and id is distinct from v_id) then raise exception 'Đã có "%" trong danh sách', v_ten; end if;
  if v_id is null then
    insert into kt_nhan_su (ten, bo_phan_id, ten_kiot, ghi_chu, tao_boi) values (v_ten, (p_dong->>'bo_phan_id')::int, v_kt, nullif(btrim(p_dong->>'ghi_chu'), ''), u.ho_ten) returning id into v_id;
  else
    update kt_nhan_su set ten = v_ten, bo_phan_id = (p_dong->>'bo_phan_id')::int, ten_kiot = v_kt, ghi_chu = nullif(btrim(p_dong->>'ghi_chu'), ''),
      dang_lam = coalesce((p_dong->>'dang_lam')::boolean, dang_lam) where id = v_id;
  end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_nhan_su', v_id, case when p_dong->>'id' is null then 'them' else 'sua' end, p_dong);
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_hh_doi_chieu(p_phien text, p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_kq jsonb;
begin
  perform kt_chan(p_phien, 'pl');
  with
    sq as materialized (select q.ma, q.chi_nhanh cn, q.so_tien, q.doi_tac, (q.ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay,
                   case when q.ma ~ '^TTHD' then 'hd' when q.ma ~ '^TTDH' then 'coc' else 'cuc' end kieu
              from kt_kiot_so_quy q where q.la_thu and q.trang_thai = '0' and q.nhom = 'Tiền khách trả'),
    q as (select * from sq where ngay between p_tu and p_den),
    -- mọi khoản Kiot chia vào hoá đơn 2026 còn hiệu lực
    d as materialized (select h.id, h.ma, (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay_hd, h.chi_nhanh cn, coalesce(nullif(trim(h.nv_ban), ''), '(không ghi)') nv, h.khach_ten khach,
                   x->>'ma' phieu, (x->>'ngay')::date ngay, (x->>'tien')::numeric tien, x->>'pt' pt, s.ma is not null co_quy
              from kt_kiot_hd_thu t join kt_kiot_hoa_don h on h.id = t.id and h.trang_thai in (1, 3) cross join lateral jsonb_array_elements(t.ds) x left join sq s on s.ma = x->>'ma'),
    k as (select id, sum(tien) filter (where co_quy) quy, sum(tien) filter (where pt = 'Point') diem, string_agg(phieu, ' · ') phieu from d group by 1),
    dg as (select phieu, sum(tien) tien from d group by 1),
    cd as (select regexp_replace(substr(ma, 3), '-[0-9]+$', '') dh, sum(so_tien) tien from sq where kieu = 'coc' group by 1),
    -- phiếu thu cục khách chưa đánh vào hoá đơn trên Kiot (mọi ngày): app đang phân bổ theo khách
    cl as (select sq.doi_tac khach, sum(sq.so_tien - coalesce(dg.tien, 0)) con from sq left join dg on dg.phieu = sq.ma where sq.kieu <> 'coc' and sq.so_tien - coalesce(dg.tien, 0) > 1 group by 1),
    h as (select h.id, h.ma, (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay, h.chi_nhanh cn, coalesce(nullif(trim(h.nv_ban), ''), '(không ghi)') nv, h.khach_ten khach, h.tong,
                 coalesce(t.tong_thu, 0) app,
                 coalesce(k.quy, 0) + coalesce(cd.tien, 0) quy, coalesce(k.diem, 0) diem, t.id is null thieu, k.phieu, dn.ma don
            from kt_kiot_hoa_don h left join kt_kiot_hd_thu t on t.id = h.id
            left join lateral (select o.ma from kt_kiot_dat_hang o where o.id = h.dat_hang_id or (h.dat_hang_id is null and o.ma = nullif(h.ma_dat_hang, '')) limit 1) dn on true
            left join cd on cd.dh = dn.ma
            left join k on k.id = h.id
           where h.trang_thai in (1, 3) and h.tong > 0 and (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date between p_tu and p_den),
    hl as (select h.*, app - diem - quy lech, sum(app - diem - quy) over (partition by h.khach) lech_kh, coalesce(cl.con, 0) con_kh from h left join cl on cl.khach = h.khach where not thieu and abs(app - diem - quy) > 1)
  select jsonb_build_object(
      'quy', (select coalesce(jsonb_agg(jsonb_build_object('cn', cn, 'hd', hd, 'cuc', cuc, 'coc', coc) order by cn), '[]') from (
          select cn, coalesce(sum(so_tien) filter (where kieu = 'hd'), 0) hd, coalesce(sum(so_tien) filter (where kieu = 'cuc'), 0) cuc, coalesce(sum(so_tien) filter (where kieu = 'coc'), 0) coc from q group by 1) x),
      -- sổ quỹ có tiền, chưa vào hoá đơn 2026 (hoá đơn trước 2026, hoặc chưa gắn hoá đơn)
      'chua_hd', (select coalesce(jsonb_agg(jsonb_build_object('ma', q.ma, 'ngay', q.ngay, 'cn', q.cn, 'khach', q.doi_tac, 'tien', q.so_tien, 'vao', coalesce(dg.tien, 0), 'con', q.so_tien - coalesce(dg.tien, 0), 'ghep', false) order by q.ngay desc, q.ma), '[]')
                    from q left join dg on dg.phieu = q.ma where q.kieu <> 'coc' and q.so_tien - coalesce(dg.tien, 0) > 1),
      -- cọc đơn đã huỷ / không thấy đơn: không tính hoa hồng
      'coc_le', (select coalesce(jsonb_agg(jsonb_build_object('ma', q.ma, 'ngay', q.ngay, 'cn', q.cn, 'khach', q.doi_tac, 'tien', q.so_tien, 'huy', o.ma is not null) order by q.ngay desc), '[]')
                   from q left join kt_kiot_dat_hang o on o.ma = regexp_replace(substr(q.ma, 3), '-[0-9]+$', '') where q.kieu = 'coc' and (o.ma is null or o.trang_thai = 4)),
      -- tiền về trong kỳ cho hoá đơn tháng trước: hoa hồng đang tính ở tháng hoá đơn
      'truoc', (select coalesce(jsonb_agg(jsonb_build_object('ma', ma, 'ngay_hd', ngay_hd, 'cn', cn, 'nv', nv, 'khach', khach, 'phieu', phieu, 'ngay', ngay, 'tien', tien) order by ngay desc, ma), '[]')
                  from d where ngay between p_tu and p_den and ngay_hd < p_tu and coalesce(pt, '') <> 'Point'),
      'hd', (select jsonb_build_object('so', count(*), 'tong', coalesce(sum(tong), 0), 'app', coalesce(sum(app), 0), 'quy', coalesce(sum(quy), 0), 'diem', coalesce(sum(diem), 0),
                    'so_diem', count(*) filter (where diem > 0), 'thieu', count(*) filter (where thieu)) from h),
      -- thực thu app khác tiền sổ quỹ (điểm thưởng tách riêng, không tính là lệch)
      'lech', (select coalesce(jsonb_agg(jsonb_build_object('ma', ma, 'ngay', ngay, 'cn', cn, 'nv', nv, 'khach', khach, 'tong', tong, 'app', app, 'quy', quy, 'diem', diem, 'lech', lech, 'phieu', phieu, 'don', don,
                 'ghep', false) order by abs(lech) desc), '[]') from hl),
      'diem_ds', (select coalesce(jsonb_agg(jsonb_build_object('ma', ma, 'ngay', ngay, 'khach', khach, 'nv', nv, 'tong', tong, 'diem', diem) order by ngay desc), '[]') from h where diem > 0),
      'luc', (select max(keo_luc) from kt_kiot_hd_thu)) into v_kq;
  return v_kq;
end $function$;

CREATE OR REPLACE FUNCTION public.kt_kiem_sao_luu()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare ok_luc timestamptz; cuoi kt_nhat_ky; v_tieu text; v_nd text; nhan int[];
begin
  select max(luc) into ok_luc from kt_nhat_ky where bang = 'kt_chung_tu' and hanh_dong = 'sao_luu_drive';
  select * into cuoi from kt_nhat_ky where bang = 'kt_chung_tu' and hanh_dong in ('sao_luu_drive', 'sao_luu_drive_loi') order by id desc limit 1;
  if cuoi.id is not null and cuoi.hanh_dong = 'sao_luu_drive_loi' then
    v_tieu := 'Sao lưu chứng từ bị lỗi';
    v_nd := 'Lần chạy ' || to_char(cuoi.luc at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM') || ' lỗi: ' || left(coalesce(cuoi.du_lieu->>'loi_cuoi', cuoi.du_lieu->>'loi', '?'), 160);
  elsif ok_luc is null or ok_luc < now() - interval '3 days' then
    v_tieu := 'Sao lưu chứng từ không chạy hơn 3 ngày';
    v_nd := 'Lần sao lưu Drive thành công gần nhất: ' || coalesce(to_char(ok_luc at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM/YYYY'), 'chưa có') || ' — kiểm tra máy anh có bật lúc 15:30 và lịch Windows kt-sao-luu-chung-tu';
  else
    return jsonb_build_object('ok', true, 'lan_ok_cuoi', ok_luc);
  end if;
  if exists (select 1 from kt_thong_bao where loai = 'sao_luu' and tieu_de = v_tieu and tao_luc > now() - interval '24 hours') then
    return jsonb_build_object('ok', false, 'da_bao', true, 'tieu_de', v_tieu);
  end if;
  select array_agg(id) into nhan from kt_nguoi_dung where hoat_dong and vi_tri = 'supreme';
  perform kt_bao(nhan, 'Hệ thống', 'sao_luu', v_tieu, v_nd, null, null);
  return jsonb_build_object('ok', false, 'bao', v_tieu, 'nd', v_nd);
end $function$;

CREATE OR REPLACE FUNCTION public.kt_dm_de_xuat()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(ten order by ten), '[]') from kt_ncc where not da_xoa;
$function$;

CREATE OR REPLACE FUNCTION public.kt_kd_kiot(p_phien text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'ncc');
  return coalesce((select jsonb_agg(jsonb_build_object('ma', o.ma, 'ngay', (o.ngay at time zone 'Asia/Ho_Chi_Minh')::date, 'nv', o.nv_ban, 'khach', o.khach_ten, 'khach_ma', o.khach_ma,
      'cn', o.chi_nhanh, 'tong', o.tong, 'so_mh', o.so_mh, 'gc', o.ghi_chu, 'tt', o.trang_thai_ten,
      'coc', greatest(coalesce(o.da_tra, 0), coalesce(c.t, 0) + coalesce(ct.t, 0)), 'phieu', concat_ws(', ', c.ds, ct.ds),
      'ct', (select jsonb_agg(jsonb_build_object('ma', e->>'ma', 'ten', e->>'ten', 'sl', (e->>'sl')::numeric, 'ton', h.tong_ton,
                 'tcn', (select jsonb_agg(jsonb_build_object('cn', z->>'cn', 'ton', (z->>'ton')::numeric)) from jsonb_array_elements(coalesce(h.ton, '[]')) z where coalesce((z->>'ton')::numeric, 0) <> 0)) order by n)
               from jsonb_array_elements(o.chi_tiet) with ordinality d(e, n)
               left join lateral (select h.tong_ton, h.ton from kt_kiot_hang h where upper(h.ma) = upper(e->>'ma') limit 1) h on true)) order by o.ngay desc)
    from kt_kiot_dat_hang o
    left join lateral (select sum(q.so_tien) t, string_agg(q.ma, ', ') ds from kt_kiot_so_quy q
                        where q.ma like 'TT' || o.ma || '%' and q.la_thu and q.trang_thai = '0') c on true
    left join lateral (select sum(q.so_tien) t, string_agg(q.ma, ', ') ds from kt_coc_tt() x join kt_kiot_so_quy q on q.ma = x.ma where x.dat_id = o.id) ct on true
   where o.trang_thai not in (3, 4) and o.ngay >= timestamptz '2026-09-01 00:00+07'
     and greatest(coalesce(o.da_tra, 0), coalesce(c.t, 0) + coalesce(ct.t, 0)) > 0), '[]');
end $function$;
===== */

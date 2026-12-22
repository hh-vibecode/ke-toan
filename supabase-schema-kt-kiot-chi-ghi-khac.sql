-- 22/12/2026 — anh: "tối ưu lại luồng csdl, luồng nào kéo trùng / chồng chéo thì clear hoặc gộp". VIEC 516. Monsieur Claude
-- (1) Kéo Kiot ghi đè cả dòng KHÔNG đổi (sổ quỹ ~45 lần / dòng, hàng ~33 lần / dòng) → chỉ ghi dòng thật sự khác. Giờ kéo gần nhất giữ ở bảng mốc kt_kiot_moc.
--     kt_kiot_hd_thu KHÔNG áp: từng dòng cần keo_luc (kt_thu_hd_dong_bo_da_tra, kt_canh_bao_kiot, kt_thu_hd_can_keo).
create table if not exists kt_kiot_moc (bang text primary key, keo_luc timestamptz not null);
alter table kt_kiot_moc enable row level security;
revoke all on kt_kiot_moc from anon, authenticated;
insert into kt_kiot_moc select 'kt_kiot_so_quy', max(keo_luc) from kt_kiot_so_quy on conflict (bang) do nothing;
insert into kt_kiot_moc select 'kt_kiot_hang', max(keo_luc) from kt_kiot_hang on conflict (bang) do nothing;
create or replace function kt_tg_kiot_bo_trung() returns trigger language plpgsql set search_path to 'public' as $function$
declare v timestamptz := new.keo_luc;
begin
  new.keo_luc := old.keo_luc;
  if new is not distinct from old then return null; end if;   -- không đổi gì ngoài giờ kéo → bỏ qua
  new.keo_luc := v; return new;
end $function$;
create or replace function kt_tg_kiot_moc() returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  insert into kt_kiot_moc values (tg_table_name, now()) on conflict (bang) do update set keo_luc = excluded.keo_luc;
  return null;
end $function$;
drop trigger if exists kt_kiot_bo_trung on kt_kiot_so_quy; create trigger kt_kiot_bo_trung before update on kt_kiot_so_quy for each row execute function kt_tg_kiot_bo_trung();
drop trigger if exists kt_kiot_moc on kt_kiot_so_quy; create trigger kt_kiot_moc after insert on kt_kiot_so_quy for each statement execute function kt_tg_kiot_moc();
drop trigger if exists kt_kiot_bo_trung on kt_kiot_hang; create trigger kt_kiot_bo_trung before update on kt_kiot_hang for each row execute function kt_tg_kiot_bo_trung();
drop trigger if exists kt_kiot_moc on kt_kiot_hang; create trigger kt_kiot_moc after insert on kt_kiot_hang for each statement execute function kt_tg_kiot_moc();
CREATE OR REPLACE FUNCTION public.kt_bao_cao(p_phien text, p_tu date, p_den date, p_chi_theo text DEFAULT 'ngay_tt'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r jsonb;
begin
  perform kt_chan(p_phien, 'tong_quan');
  with
  bd as (select b.*, tk.ngay_ton_dau from kt_v_bien_dong b join kt_tai_khoan tk on tk.id = b.tai_khoan_id
          where b.ngay >= tk.ngay_ton_dau),
  ton as (
    select tk.id, tk.ten, tk.loai, tk.hoat_dong, tk.thu_tu,
      tk.ton_dau + coalesce(sum(b.vao - b.ra) filter (where b.ngay < p_tu), 0) as dau_ky,
      coalesce(sum(b.vao) filter (where b.ngay between p_tu and p_den and b.kieu = 'thu'), 0) as thu,
      coalesce(sum(b.ra)  filter (where b.ngay between p_tu and p_den and b.kieu = 'chi'), 0) as chi,
      coalesce(sum(b.vao - b.ra) filter (where b.ngay between p_tu and p_den and b.kieu = 'dc'), 0) as dc,
      tk.ton_dau + coalesce(sum(b.vao - b.ra) filter (where b.ngay <= p_den), 0) as cuoi_ky
    from kt_tai_khoan tk left join bd b on b.tai_khoan_id = tk.id
    group by tk.id),
  -- 22/12: thu / chi trong kỳ lấy cùng nguồn Sổ quỹ (kt_v_bien_dong) — trước đây tự cộng kt_thu / kt_chi có loại nên sót tiền trả qua trung gian + phiếu không hạch toán
  ky as (select coalesce(sum(vao) filter (where kieu = 'thu'), 0) vao, coalesce(sum(ra) filter (where kieu = 'chi'), 0) ra from kt_v_bien_dong where ngay between p_tu and p_den)
  select jsonb_build_object(
    'tu', p_tu, 'den', p_den,
    'tien_vao', (select vao from ky),
    'tien_ra',  (select ra from ky),
    'dieu_chuyen', (select coalesce(sum(so_tien), 0) from kt_dieu_chuyen where not da_xoa and ngay between p_tu and p_den),
    'ton_dau_ky', (select coalesce(sum(dau_ky), 0) from ton),
    'ton_cuoi_ky', (select coalesce(sum(cuoi_ky), 0) from ton),
    'tai_khoan', (select coalesce(jsonb_agg(to_jsonb(ton) order by thu_tu, id), '[]') from ton
                   where hoat_dong or dau_ky <> 0 or cuoi_ky <> 0 or thu <> 0 or chi <> 0 or dc <> 0),
    'dem', jsonb_build_object(
       'cho_duyet', (select count(*) from kt_chi where not da_xoa and trang_thai = 'cho_duyet'),
       'cho_gd',    (select count(*) from kt_chi where not da_xoa and trang_thai = 'cho_gd'),
       'nghi_trung', (select count(*) from kt_chi where not da_xoa and nghi_trung is not null and trang_thai <> 'tu_choi'),
       'nghi_loai', (select count(*) from kt_chi c where not c.da_xoa and kt_nghi_loai(c) is not null),   -- 09/10: loại chi khác luật từ ngày áp dụng app
       'cho_tt',    (select count(*) from kt_chi where not da_xoa and trang_thai = 'cho_tt'),
       'hd_do_chua_nhan', (select count(*) from kt_chi where not da_xoa and trang_thai = 'da_tt' and co_hd_do and not hd_do_nhan and ngay_tt >= date '2026-09-01'),   -- trước T9 không theo dõi nhận HĐ (anh 09/10: trước T9 phiên phiến)
       'chi_thieu_unc', (select count(*) from kt_chi c where c.trang_thai = 'da_tt' and kt_thieu_unc(c)),
       'dc_chua_xac_nhan', (select count(*) from kt_dieu_chuyen where not da_xoa and not da_xac_nhan),
       'thu_cho_duyet', (select count(*) from kt_thu where not da_xoa and trang_thai = 'cho_duyet'),
       'tk_am', (select count(*) from ton where cuoi_ky < 0)),
    'kiot_keo_luc', (select m.keo_luc from kt_kiot_moc m where m.bang = 'kt_kiot_so_quy')
  ) into r;
  -- Ô kiểu Xero (anh chốt 05/10): số dư sao kê mới nhất / khoản phải trả / tuổi nợ phải thu
  r := r || jsonb_build_object(
    'thuc_te', (select coalesce(jsonb_agg(jsonb_build_object('tk', tai_khoan_id, 'ngay', ngay, 'so_tien', so_tien)), '[]') from (
       select distinct on (tai_khoan_id) tai_khoan_id, ngay, so_tien from kt_ton_thuc_te where ngay <= p_den
        order by tai_khoan_id, ngay desc) x),
    'phai_tra', (select jsonb_build_object(
       'cho_duyet_tien', coalesce(sum(so_tien) filter (where trang_thai = 'cho_duyet'), 0),
       'cho_gd_tien', coalesce(sum(so_tien) filter (where trang_thai = 'cho_gd'), 0),
       'cho_tt_tien', coalesce(sum(so_tien) filter (where trang_thai = 'cho_tt'), 0),
       'qua_han', count(*) filter (where han_tt < (now() at time zone 'Asia/Ho_Chi_Minh')::date),
       'qua_han_tien', coalesce(sum(so_tien) filter (where han_tt < (now() at time zone 'Asia/Ho_Chi_Minh')::date), 0))
       from kt_chi where not da_xoa and trang_thai in ('cho_duyet','cho_gd','cho_tt')));
  return r;
end $function$;
CREATE OR REPLACE FUNCTION public.kt_doi_soat(p_phien text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
-- 17/11/2026 (anh "xem lại đối soát lỗi cái nào chưa chuẩn so với quy tắc mới nhất"): bỏ trả thẻ tín dụng + phiếu đã gắn HĐ khỏi HĐ đỏ, bỏ hoàn hàng đã có trả hàng Kiot khỏi 4A,
-- bỏ trùng quá hạn / thiếu TK; thêm nhóm phiếu thu gắn thiếu từ 01/11. — Monsieur Claude
declare u kt_nguoi_dung; moc date := date '2026-09-01'; hom date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; r jsonb := '[]';
  dong jsonb; v_keo timestamptz; v_bo int;
begin
  u := kt_chan(p_phien);
  if not (kt_co_quyen(u, 'chi') or kt_co_quyen(u, 'tong_quan')) then raise exception 'Tài khoản chưa được cấp quyền xem đối soát' using errcode = '42501'; end if;
  -- chi: mô tả chung 1 dòng
  -- 1. Nghi trùng
  select coalesce(jsonb_agg(jsonb_build_object('bang','chi','id',id,'ngay',coalesce(ngay_tt,ngay_de_nghi),'so_tien',so_tien,'mo_ta',left(noi_dung,90),'chi_tiet','Trùng số tiền với '||nghi_trung) order by id desc), '[]')
    into dong from kt_chi where not da_xoa and nghi_trung is not null and trang_thai <> 'tu_choi';
  r := r || jsonb_build_object('ma','nghi_trung','ten','Phiếu Kiot nghi trùng phiếu đã có','ai','ke_toan','huong_dan','Mở phiếu → "Cùng 1 khoản — gộp" hoặc "2 khoản khác nhau"','ds',dong);
  -- 2. Nghi sai loại chi
  select coalesce(jsonb_agg(jsonb_build_object('bang','chi','id',c.id,'ngay',coalesce(c.ngay_tt,c.ngay_de_nghi),'so_tien',c.so_tien,'mo_ta',left(c.noi_dung,90),
      'chi_tiet',(select ten from kt_loai where id=c.loai_id)||' → nên là '||(kt_nghi_loai(c)->>'loai')) order by c.id desc), '[]')
    into dong from kt_chi c where not c.da_xoa and kt_nghi_loai(c) is not null;
  r := r || jsonb_build_object('ma','nghi_loai','ten','Phiếu chi nghi chọn sai loại','ai','ke_toan','huong_dan','Mở phiếu → "Đổi sang loại theo luật" hoặc "Giữ loại hiện tại"','ds',dong);
  -- 3. Đã thanh toán nhưng thiếu TK / loại (ghi chú gắn lúc chép sheet)
  select coalesce(jsonb_agg(jsonb_build_object('bang','chi','id',id,'ngay',coalesce(ngay_tt,ngay_de_nghi),'so_tien',so_tien,'mo_ta',left(noi_dung,90),
      'chi_tiet',substring(ghi_chu from 'thiếu ([^—\]]+)')) order by id desc), '[]')
    into dong from kt_chi where not da_xoa and trang_thai = 'cho_tt' and ghi_chu like '[Sheet%ghi Đã thanh toán nhưng thiếu%'   /* 21/10 anh: kéo đủ từ đầu năm — gồm cả trước T9, cả ghi chú đồng bộ mới */;
  r := r || jsonb_build_object('ma','thieu_tt','ten','Sheet ghi đã thanh toán nhưng thiếu tài khoản / loại chi','ai','ke_toan','huong_dan','Mở phiếu → chọn tài khoản chi, loại chi → "Đã thanh toán"','ds',dong);
  -- 4. Kéo từ sheet cũ, chưa ai bổ sung
  select coalesce(jsonb_agg(jsonb_build_object('bang','chi','id',id,'ngay',coalesce(ngay_tt,ngay_de_nghi),'so_tien',so_tien,'mo_ta',left(noi_dung,90),'chi_tiet','Người đề nghị: '||nguoi_de_nghi) order by id desc), '[]')
    into dong from kt_chi where not da_xoa and sua_boi is null and ghi_chu like '[Kéo từ sheet cũ%' and coalesce(ngay_tt,ngay_de_nghi) >= moc;
  r := r || jsonb_build_object('ma','bo_sung','ten','Phiếu kéo từ sheet cũ cần bổ sung (người đề nghị, chứng từ)','ai','ke_toan','huong_dan','Mở phiếu → "Sửa đề nghị", điền người đề nghị → Lưu (nhãn tự mất)','ds',dong);
  -- 5. HĐ đỏ chưa nhận quá 30 ngày
  select coalesce(jsonb_agg(jsonb_build_object('bang','chi','id',id,'ngay',ngay_tt,'so_tien',so_tien,'mo_ta',left(noi_dung,90),'chi_tiet','Đã trả '||(hom-ngay_tt)||' ngày, chưa nhận HĐ đỏ') order by ngay_tt), '[]')
    into dong from kt_chi c0 where not da_xoa and trang_thai = 'da_tt' and co_hd_do and not hd_do_nhan and ngay_tt >= moc and ngay_tt < hom - 30
      and coalesce(so_hd_do, '') = '' and not exists (select 1 from kt_chi_hd h where h.chi_id = c0.id)
      and coalesce((select ten from kt_loai where id = c0.loai_id), '') not ilike '%thẻ tín dụng%';   -- 17/11: HĐ đi theo từng khoản quẹt thẻ, không theo lần trả thẻ
  r := r || jsonb_build_object('ma','hd_do','ten','Hoá đơn đỏ chưa nhận quá 30 ngày','ai','ke_toan','huong_dan','Đòi HĐ nhà cung cấp; nhận rồi thì mở phiếu tick "Đã nhận hoá đơn đỏ"','ds',dong);
  -- 5b. (13/10) "Phiếu chi đã thanh toán chưa thấy trên Kiot" — BỎ 19/11/2026 theo anh: "bỏ dash này đi, không cần thiết nữa" (Monsieur Claude)
  -- 6. Điều chuyển chưa xác nhận
  select coalesce(jsonb_agg(jsonb_build_object('bang','dieu_chuyen','id',d.id,'ngay',d.ngay,'so_tien',d.so_tien,'mo_ta',left(d.noi_dung,90),
      'chi_tiet',coalesce((select ten from kt_tai_khoan where id=d.tk_di_id),'?')||' → '||coalesce((select ten from kt_tai_khoan where id=d.tk_nhan_id),'?')) order by d.ngay), '[]')
    into dong from kt_dieu_chuyen d where not d.da_xoa and not d.da_xac_nhan and d.ngay >= moc;
  r := r || jsonb_build_object('ma','dc','ten','Điều chuyển chưa xác nhận','ai','ke_toan','huong_dan','Mở điều chuyển → tick "Kế toán đã xác nhận"','ds',dong);
  -- 7. Chi quá hạn mong muốn trả
  select coalesce(jsonb_agg(jsonb_build_object('bang','chi','id',id,'ngay',han_tt,'so_tien',so_tien,'mo_ta',left(noi_dung,90),'chi_tiet','Quá hạn '||(hom-han_tt)||' ngày · '||kt_ten_tt_chi(trang_thai)) order by han_tt), '[]')
    into dong from kt_chi where not da_xoa and trang_thai in ('cho_duyet','cho_gd','cho_tt') and han_tt < hom
      and not (trang_thai = 'cho_tt' and coalesce(ghi_chu, '') like '[Sheet%ghi Đã thanh toán nhưng thiếu%');   -- 17/11: đã ở nhóm "Sheet ghi đã thanh toán nhưng thiếu TK"
  r := r || jsonb_build_object('ma','qua_han','ten','Chi quá hạn mong muốn trả','ai','ke_toan','huong_dan','Duyệt / thanh toán hoặc từ chối','ds',dong);
  -- 7b. (17/11 anh) Phiếu thu Kiot gắn thiếu từ 01/11: "Tiền khách trả" không chọn khách, hoặc không gắn hoá đơn / đơn đặt (không phải TTHD / TTDH, Kiot chưa chia vào HĐ)
  --     → app phải tự đoán (đơn đặt mới nhất của khách / HĐ còn nợ / HĐ gần nhất). Ghi rõ app đang gắn vào đâu để kế toán soát.
  with chia as (select distinct x->>'ma' ma from kt_kiot_hd_thu t, jsonb_array_elements(t.ds) x),
       ctt as (select c.ma, c.dh, o.nv_ban from kt_coc_tt() c join kt_kiot_dat_hang o on o.id = c.dat_id)
  select coalesce(jsonb_agg(jsonb_build_object('bang','kiot_sq','id',q.id,'ngay',(q.ngay at time zone 'Asia/Ho_Chi_Minh')::date,'so_tien',q.so_tien,
      'mo_ta', q.ma || ' · ' || coalesce(nullif(q.doi_tac, ''), 'không chọn khách') || coalesce(' · lập: ' || nullif(q.goc->>'user', ''), ''),
      'chi_tiet', case when coalesce(q.goc->>'partnerType', '') <> 'C' or coalesce(q.goc->>'partnerId', '') !~ '^[0-9]+$' then 'Không chọn khách — không vào công nợ khách nào, không tính doanh thu / hoa hồng'
                       when ctt.ma is not null then 'Không gắn đơn — app tự gắn vào đơn mới nhất của khách: ' || ctt.dh || coalesce(' (' || ctt.nv_ban || ')', '')
                       else 'Không gắn đơn / hoá đơn — app tự chia vào HĐ còn nợ của khách, không có thì tính cho người bán HĐ gần nhất' end)
      order by q.ngay desc), '[]')
    into dong from kt_kiot_so_quy q left join ctt on ctt.ma = q.ma
   where q.la_thu and q.trang_thai = '0' and q.nhom = 'Tiền khách trả' and q.ngay >= timestamptz '2026-11-01 00:00+07'
     and q.ma !~ '^TT(HD|DH)' and q.ma not in (select ma from chia);
  r := r || jsonb_build_object('ma','thu_gan_thieu','ten','Phiếu thu Kiot gắn thiếu khách / hoá đơn / đơn đặt','ai','ke_toan','huong_dan','Trên Kiot: thu tiền ngay trên hoá đơn / phiếu đặt hàng (ra phiếu TTHD / TTDH), hoặc mở phiếu thu chọn đúng khách. Cột Chi tiết = app đang tự gắn vào đâu — sai thì sửa trên Kiot, lần kéo sau (15 phút) tự cập nhật','ds',dong);
  -- 8 + 9. Tài khoản: tồn âm · lệch số dư thực tế (sao kê / đếm két) với sổ sách
  with so as (select tk.id, tk.ten, tk.ton_dau + coalesce((select sum(b.vao-b.ra) from kt_v_bien_dong b where b.tai_khoan_id=tk.id and b.ngay>=tk.ngay_ton_dau),0) cuoi
                from kt_tai_khoan tk where tk.hoat_dong)
  select coalesce(jsonb_agg(jsonb_build_object('bang','tai_khoan','id',id,'ngay',hom,'so_tien',cuoi,'mo_ta',ten,'chi_tiet','Số dư sổ sách âm') order by cuoi), '[]')
    into dong from so where cuoi < 0 and not exists (select 1 from kt_tai_khoan t where t.id = so.id and t.loai in ('vay', 'the_tin_dung'));   -- 21/10: tài khoản vay âm là bình thường
  r := r || jsonb_build_object('ma','tk_am','ten','Tài khoản số dư sổ sách bị âm','ai','ke_toan','huong_dan','Thường do thiếu phiếu thu / điều chuyển vào, hoặc chi ghi nhầm tài khoản — đối chiếu sao kê','ds',dong);
  with tt as (select distinct on (t.tai_khoan_id) t.tai_khoan_id, t.ngay, t.so_tien from kt_ton_thuc_te t where t.ngay >= moc order by t.tai_khoan_id, t.ngay desc),
   so as (select tt.*, tk.ten, tk.ton_dau + coalesce((select sum(b.vao-b.ra) from kt_v_bien_dong b where b.tai_khoan_id=tk.id and b.ngay>=tk.ngay_ton_dau and b.ngay<=tt.ngay),0) so_sach
            from tt join kt_tai_khoan tk on tk.id = tt.tai_khoan_id)
  select coalesce(jsonb_agg(jsonb_build_object('bang','tai_khoan','id',tai_khoan_id,'ngay',ngay,'so_tien',so_sach-so_tien,'mo_ta',ten,
      'chi_tiet','Sổ sách '||replace(to_char(so_sach,'FM999G999G999G990'),',','.')||' · thực tế '||replace(to_char(so_tien,'FM999G999G999G990'),',','.')) order by abs(so_sach-so_tien) desc), '[]')
    into dong from so where so_sach <> so_tien;
  r := r || jsonb_build_object('ma','lech_so_du','ten','Số dư sổ sách lệch số dư thực tế (sao kê / đếm két)','ai','ke_toan','huong_dan','Mở Dòng tiền → tài khoản đó → tìm ngày bắt đầu lệch','ds',dong);
  -- 9b. Hoá đơn (3TShop / meInvoice) ngày sai năm (ngoài 01/01/2025 → hôm nay) — kế toán sửa trên file xuất 3TShop
  select coalesce(jsonb_agg(jsonb_build_object('bang','thue','id',id,'ngay',ngay,'so_tien',thanh_tien,'mo_ta',case hkd when 'HT' then 'Hiền Thủy' when 'CT' then 'Chánh Tâm' when 'CTY' then 'Công ty THT (Shidai)' else 'Shidai' end||' · '||case chieu when 'ra' then 'HĐ bán' else 'nhập' end||' '||coalesce(so_hd,'')||' · '||left(coalesce(ten,''),50),
      'chi_tiet','Ngày '||coalesce(to_char(ngay,'DD/MM/YYYY'),'trống')||' — sai năm?') order by kt_thue_hd.hkd, kt_thue_hd.dong), '[]')   -- 12/10: ghi rõ bảng (biến dong trùng tên cột → lỗi ambiguous)
    into dong from kt_thue_hd where false;   -- 16/10 anh: không theo dõi ngày sai năm nữa
  -- (16/10) bỏ nhóm ngày sai năm — anh không theo dõi nữa
  -- 10–12. Lỗi hệ thống
  select m.keo_luc into v_keo from kt_kiot_moc m where m.bang = 'kt_kiot_so_quy';
  select coalesce(jsonb_agg(jsonb_build_object('bang','nhat_ky','id',id,'ngay',(luc at time zone 'Asia/Ho_Chi_Minh')::date,'mo_ta','Job kéo Kiot lỗi','chi_tiet',left(du_lieu->>'loi',120)) order by id desc), '[]')
    into dong from kt_nhat_ky where hanh_dong = 'keo_kiot_loi' and luc > now() - interval '3 days'
      and id > (select coalesce(max(id), 0) from kt_nhat_ky where hanh_dong = 'keo_kiot');   -- lỗi đã có lần chạy thành công sau đó = đã hết
  if v_keo is null or v_keo < now() - interval '6 hours' then
    dong := dong || jsonb_build_array(jsonb_build_object('bang','he_thong','id',0,'ngay',hom,'mo_ta','Kiot quá 6 giờ chưa kéo được','chi_tiet','Lần kéo gần nhất: '||coalesce(to_char(v_keo at time zone 'Asia/Ho_Chi_Minh','HH24:MI DD/MM'),'chưa có')));
  end if;
  select (du_lieu->'so_quy'->'dong_bo'->>'bo_qua_khong_ghep_tk')::int into v_bo from kt_nhat_ky where hanh_dong = 'keo_kiot' order by id desc limit 1;
  if coalesce(v_bo,0) > 0 then dong := dong || jsonb_build_array(jsonb_build_object('bang','he_thong','id',0,'ngay',hom,'mo_ta','Phiếu thu Kiot không ghép được tài khoản','chi_tiet',v_bo||' phiếu bị bỏ qua — tài khoản Kiot mới chưa có trong danh mục app')); end if;
  if not exists (select 1 from kt_ton_kho_ngay where ngay >= hom - 1) and extract(hour from now() at time zone 'Asia/Ho_Chi_Minh') >= 1 then
    dong := dong || jsonb_build_array(jsonb_build_object('bang','he_thong','id',0,'ngay',hom,'mo_ta','Chụp tồn kho cuối ngày bị lỡ','chi_tiet','Không có bản chụp tồn kho hôm qua'));
  end if;
  r := r || jsonb_build_object('ma','he_thong','ten','Lỗi hệ thống (job Kiot, tồn kho)','ai','he_thong','huong_dan','Không phải lỗi nhập liệu — báo Claude / người làm app','ds',dong);
  return kt_doi_soat_gan_bp(r);   -- 19/11: gắn bộ phận + người cho từng dòng (lọc trên trang)
end $function$;
CREATE OR REPLACE FUNCTION public.kt_gia_ds(p_phien text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform kt_chan(p_phien, 'dinh_gia');
  return jsonb_build_object(
    -- [mã, tên, nhóm, giá bán Kiot, tồn, giá vốn bình quân tồn, giá vốn Kiot (chi nhánh cao nhất), giá nhập gần nhất (đã trừ giảm giá), ngày phiếu nhập, NCC, mã phiếu nhập]
    -- 12/11 kế toán: "toàn bộ giá vốn đối chiếu từ phiếu nhập hàng của các NCC trước mắt" → trang dùng giá nhập gần nhất làm giá vốn
    'hang', coalesce((with nh as (select distinct on (e->>'ma') e->>'ma' ma, (e->>'gia')::numeric - coalesce((e->>'giam')::numeric, 0) gia, (n.ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay, n.ncc_ten, n.ma pn,
                                     exists (select 1 from kt_ncc c where c.kiot_id = n.ncc_id and c.loai = 'nuoc_ngoai' and not c.da_xoa) nk from kt_kiot_nhap_hang n, jsonb_array_elements(coalesce(n.chi_tiet, '[]')) e
                                   where n.trang_thai is distinct from 4 order by e->>'ma', n.ngay desc)
      select jsonb_agg(jsonb_build_array(h.ma, h.ten, h.nhom, h.gia_ban, h.tong_ton,
        case when h.tong_ton > 0 and h.gia_tri_ton > 0 then round(h.gia_tri_ton / h.tong_ton) end,
        (select max((t->>'gia_von')::numeric) from jsonb_array_elements(case when jsonb_typeof(h.ton) = 'array' then h.ton else '[]' end) t), nh.gia, nh.ngay, nh.ncc_ten, nh.pn, coalesce(nh.nk, false)))   -- [11] phiếu nhập gần nhất của NCC nước ngoài (12/11: giá vốn chưa gồm chi phí nhập khẩu)
      from kt_kiot_hang h left join nh on nh.ma = h.ma where h.hoat_dong), '[]'),
    'quy_tac', coalesce((select jsonb_agg(to_jsonb(q) order by q.nhom) from kt_gia_quy_tac q), '[]'),
    'sp', coalesce((select jsonb_agg(to_jsonb(s)) from kt_gia_sp s), '[]'),
    'cai_dat', (select gia_tri from kt_cai_dat where khoa = 'gia_cai_dat'),
    'keo_luc', (select m.keo_luc from kt_kiot_moc m where m.bang = 'kt_kiot_hang'));
end $function$;
-- (2) Phân nguồn đơn online / offline: chỉ ghi dòng khác
CREATE OR REPLACE FUNCTION public.kt_don_nguon_lam_moi()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v jsonb;
begin
  create temp table _p on commit drop as
    with kh as (select k.id, k.ma, coalesce(nullif(right(regexp_replace(coalesce(k.sdt, ''), '\D', '', 'g'), 9), ''), 'id' || k.id) khoa from kt_kiot_khach k),
         ph as (select 'dh' loai, o.id, o.ma, (o.ngay at time zone 'Asia/Ho_Chi_Minh')::date ngay, o.khach_id, o.chi_nhanh, kn.ten kenh,
                       (coalesce(o.da_tra, 0) > 0) co_tien
                  from kt_kiot_dat_hang o left join kt_kiot_kenh kn on kn.id = o.kenh_id where o.trang_thai is distinct from 4
                union all
                select 'hd', h.id, h.ma, (h.ngay at time zone 'Asia/Ho_Chi_Minh')::date, h.khach_id, h.chi_nhanh, kn.ten, true
                  from kt_kiot_hoa_don h left join kt_kiot_kenh kn on kn.id = h.kenh_id
                 where h.trang_thai in (1, 3) and h.dat_hang_id is null and nullif(h.ma_dat_hang, '') is null)
    select ph.*, kh.khoa, ph.chi_nhanh ilike '%shidai%' si from ph left join kh on kh.id = ph.khach_id;
  -- dấu vết tiền (đơn đặt): đã trả trên phiếu / khách có hoá đơn hoàn thành / khách đang có cọc
  update _p set co_tien = true where loai = 'dh' and not co_tien and (khach_id in (select khach_id from kt_kiot_hoa_don where trang_thai = 1 and khach_id is not null)
                                                                   or khach_id in (select id from kt_kiot_khach where cong_no < 0));
  -- khách Pancake / lead Online (app MKT) và lần nhắn trang cuối, quy về khoá người (trùng SĐT = 1 người)
  create temp table _kk on commit drop as
    select k.id, k.ma, coalesce(nullif(right(regexp_replace(coalesce(k.sdt, ''), '\D', '', 'g'), 9), ''), 'id' || k.id) khoa from kt_kiot_khach k;
  create temp table _pc on commit drop as
    select kk.khoa, max((d.last_chat_at at time zone 'Asia/Ho_Chi_Minh')::date) chat
      from v_saleretail_orders v join _kk kk on kk.ma = v.kiot_customer_code left join datahub_orders d on d.shop_id = v.shop_id and d.order_id = v.order_id
     where v.kiot_customer_code is not null group by kk.khoa
    union all select kk.khoa, null from datahub_manual dm join _kk kk on kk.ma = dm.kiot_code where dm.nguon = 'Online';
  create temp table _k on commit drop as
    select p.khoa,
           bool_or(kt_kenh_mkt_on(p.kenh)) or p.khoa in (select khoa from _pc) kh_on,
           bool_or(coalesce(p.kenh, '') ~* '^shopee') shopee,
           min(p.ngay) filter (where p.co_tien and not p.si and p.ngay >= '2026-06-01') dau_le,
           min(p.ngay) filter (where p.co_tien and p.si) dau_si,
           (select max(chat) from _pc where _pc.khoa = p.khoa) chat
      from _p p where p.khoa is not null group by p.khoa;
  -- 22/12: chỉ ghi dòng khác (trước: xoá + ghi lại cả bảng mỗi giờ). Monsieur Claude
  create temp table _moi on commit drop as
  select p.loai, p.id, p.ma, p.ngay, p.khach_id,
         coalesce(r.ly_do in ('thang_dau', 'nhan_trang', 'shopee'), false) online, r.ly_do
    from _p p left join _k k on k.khoa = p.khoa
    cross join lateral (select case
        when p.khach_id is null then 'vang_lai'
        when not coalesce(k.kh_on, false) then 'khach_offline'
        when p.ngay < '2026-06-01' then 'truoc_t6'
        when k.shopee then 'shopee'
        when p.ngay < (case when p.si then k.dau_si else k.dau_le end) + interval '1 month' then 'thang_dau'
        when k.chat is not null and p.ngay <= k.chat + 30 then 'nhan_trang'
        else 'mua_lai' end ly_do) r;
  delete from kt_don_nguon t where not exists (select 1 from _moi m where m.loai = t.loai and m.id = t.id);
  insert into kt_don_nguon as t (loai, id, ma, ngay, khach_id, online, ly_do) select loai, id, ma, ngay, khach_id, online, ly_do from _moi
    on conflict (loai, id) do update set ma = excluded.ma, ngay = excluded.ngay, khach_id = excluded.khach_id, online = excluded.online, ly_do = excluded.ly_do, cap_nhat = now()
    where (t.ma, t.ngay, t.khach_id, t.online, t.ly_do) is distinct from (excluded.ma, excluded.ngay, excluded.khach_id, excluded.online, excluded.ly_do);
  select jsonb_build_object('phieu', count(*), 'online', count(*) filter (where online)) into v from kt_don_nguon;
  return v;
end $function$;

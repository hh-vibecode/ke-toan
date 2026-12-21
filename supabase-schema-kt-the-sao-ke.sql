-- GHI CHI PHÍ THẺ TÍN DỤNG TỪ SAO KÊ (21/12/2026). Monsieur Claude
-- Kế toán đồng ý đề xuất (anh chuyển 21/12): "được c, up riêng ra xong phân loại lại chi phí 1 lần cho n nhớ là đc".
--  1. Cuối tháng nạp sao kê thẻ vào Kho sao kê (đã có).
--  2. Mỗi dòng tiêu thẻ = 1 phiếu chi ĐÃ THANH TOÁN từ TK thẻ của kỳ (không qua đề nghị / duyệt), bấm 1 nút ghi cả kỳ.
--  3. Loại chi + đơn vị chịu + "không hạch toán" gợi ý theo nơi bán (kt_the_goi_y); kế toán sửa 1 lần, lần ghi sau tự nhớ.
--     FACEBK / META mặc định "Chi phí chạy ads" + KHÔNG hạch toán: P&L quảng cáo lấy số chốt app MKT (VIEC 473), tránh tính 2 lần.
--  4. Khoản trả sao kê (tiền từ ngân hàng sang thẻ) không phải chi phí: phiếu chi bên ngân hàng khớp số tiền → loại
--     "Trả nợ thẻ visa trả sau" (128) + không hạch toán (như kế toán đang làm với PC001913 / 1914 / 2330), bỏ chia chi phí cũ.
--  5. Lịch thanh toán: khoản "Trả bằng thẻ" (kt_lich_tt.tra_the) không có nút Tạo phiếu; dòng sao kê gắn khoản đó → tự ghi Đã thanh toán.
-- Luật 24/10 (supabase-schema-kt-tach-chi-the.sql): tiêu bằng thẻ = phiếu chi từ TK thẻ; trả thẻ không phải chi phí.

alter table public.kt_chi drop constraint if exists kt_chi_nguon_check;
alter table public.kt_chi add constraint kt_chi_nguon_check check (nguon = any (array['app', 'sheet_cu', 'kiot', 'phieu', 'sao_ke_the']));

create table if not exists public.kt_the_goi_y (
  khoa text primary key,               -- nơi bán đã chuẩn hoá (FACEBOOK, OPENAI, PETROLIMEX, PHI XLGD NUOC NGOAI, EVN, …)
  loai_id int references public.kt_loai(id),
  don_vi_id int references public.kt_don_vi(id),
  khong_hach_toan boolean not null default false,
  lich_id bigint references public.kt_lich_tt(id),
  sua_boi text, sua_luc timestamptz not null default now()
);
alter table public.kt_the_goi_y enable row level security;
revoke all on public.kt_the_goi_y from anon, authenticated;
insert into public.kt_the_goi_y (khoa, loai_id, don_vi_id, khong_hach_toan, sua_boi) values
  ('FACEBOOK', 92, 1, true, 'Hệ thống'),
  ('OPENAI', 77, 1, false, 'Hệ thống'),
  ('PETROLIMEX', 76, 1, false, 'Hệ thống'),
  ('PHI XLGD NUOC NGOAI', 79, 1, false, 'Hệ thống'),
  ('EVN', 96, 1, false, 'Hệ thống')
on conflict (khoa) do nothing;

alter table public.kt_lich_tt add column if not exists tra_the int references public.kt_tai_khoan(id);

-- Lưu khoản định kỳ: thêm ô Trả bằng thẻ
CREATE OR REPLACE FUNCTION public.kt_lich_tt_luu(p_phien text, p jsonb)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung; v_id bigint := nullif(p->>'id', '')::bigint;
begin
  u := kt_chan(p_phien, 'sap_tra', true);
  if coalesce(trim(p->>'khoan'), '') = '' then raise exception 'Ghi tên khoản'; end if;
  if nullif(p->>'han_tu', '') is null then raise exception 'Chọn hạn kỳ tới'; end if;
  if v_id is null then
    insert into kt_lich_tt (khoan, co_so, nguoi_nhan, thu_huong_ten, thu_huong_stk, thu_huong_nh, thong_tin, chu_ky, han_tu, han_den, han_mo_ta, so_tien, so_tien_ghi, nhac_truoc, ghi_chu, tra_the, tao_boi)
    values (trim(p->>'khoan'), nullif(p->>'co_so', ''), nullif(p->>'nguoi_nhan', ''), nullif(p->>'thu_huong_ten', ''), nullif(p->>'thu_huong_stk', ''), nullif(p->>'thu_huong_nh', ''),
            nullif(p->>'thong_tin', ''), coalesce((p->>'chu_ky')::int, 1), (p->>'han_tu')::date, coalesce(nullif(p->>'han_den', '')::date, (p->>'han_tu')::date),
            nullif(p->>'han_mo_ta', ''), nullif(p->>'so_tien', '')::numeric, nullif(p->>'so_tien_ghi', ''), coalesce((p->>'nhac_truoc')::int, 3), nullif(p->>'ghi_chu', ''),
            nullif(p->>'tra_the', '')::int, u.ho_ten)
    returning id into v_id;
  else
    update kt_lich_tt set khoan = trim(p->>'khoan'), co_so = nullif(p->>'co_so', ''), nguoi_nhan = nullif(p->>'nguoi_nhan', ''), thu_huong_ten = nullif(p->>'thu_huong_ten', ''),
           thu_huong_stk = nullif(p->>'thu_huong_stk', ''), thu_huong_nh = nullif(p->>'thu_huong_nh', ''), thong_tin = nullif(p->>'thong_tin', ''),
           chu_ky = coalesce((p->>'chu_ky')::int, chu_ky), han_tu = (p->>'han_tu')::date, han_den = coalesce(nullif(p->>'han_den', '')::date, (p->>'han_tu')::date),
           han_mo_ta = nullif(p->>'han_mo_ta', ''), so_tien = nullif(p->>'so_tien', '')::numeric, so_tien_ghi = nullif(p->>'so_tien_ghi', ''),
           nhac_truoc = coalesce((p->>'nhac_truoc')::int, nhac_truoc), ghi_chu = nullif(p->>'ghi_chu', ''), tra_the = nullif(p->>'tra_the', '')::int,
           da_nhac_sap = null, da_nhac_qua = null, sua_boi = u.ho_ten, sua_luc = now() where id = v_id and not da_xoa;
  end if;
  insert into kt_nhat_ky (nguoi, bang, hanh_dong, du_lieu) values (u.ho_ten, 'kt_lich_tt', case when p->>'id' is null then 'them' else 'sua' end, jsonb_build_object('id', v_id, 'khoan', p->>'khoan', 'tra_the', p->>'tra_the'));
  return v_id;
end $function$;

-- Dữ liệu cửa sổ "Ghi chi phí thẻ" của 1 kỳ sao kê thẻ (chỉ đọc). Ghép / gợi ý làm ở trang.
create or replace function public.kt_ds_the_sao_ke(p_phien text, p_ky bigint) returns jsonb
 language plpgsql stable security definer set search_path = public as $f$
declare u kt_nguoi_dung; k kt_sao_ke_ky; v_so text; v_the int[];
begin
  u := kt_chan(p_phien);
  if not (kt_co_quyen(u, 'chi') or kt_co_quyen(u, 'hoa_don_thue')) then raise exception 'Tài khoản chưa được cấp quyền' using errcode = '42501'; end if;
  select * into k from kt_sao_ke_ky where id = p_ky;
  if k.id is null then raise exception 'Không thấy kỳ sao kê'; end if;
  v_so := nullif(regexp_replace(coalesce(k.thong_tin->>'so_tk', ''), '\D', '', 'g'), '');
  -- mọi TK thẻ cùng số thẻ (kế toán có thể đã tạo trùng TK cho cùng 1 thẻ)
  select array_agg(id) into v_the from kt_tai_khoan t
   where t.id = k.tk_id or (t.loai = 'the_tin_dung' and v_so is not null and length(v_so) >= 6 and regexp_replace(t.ten, '\D', '', 'g') like '%' || v_so || '%');
  return jsonb_build_object(
    'ky', jsonb_build_object('id', k.id, 'tk_id', k.tk_id, 'tu', k.tu, 'den', k.den, 'so_tk', v_so, 'the', (k.thong_tin->>'the') is not null,
            'tk', (select ten from kt_tai_khoan where id = k.tk_id)),
    'dong', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'stt', s.stt, 'ngay', s.ngay, 'no', s.no, 'co', s.co, 'nd', s.noi_dung) order by s.ngay, s.stt), '[]')
               from kt_sao_ke s where s.ky_id = k.id),
    -- phiếu chi trên TK thẻ quanh kỳ (đã ghi từ sao kê hoặc kế toán tự lập)
    'chi_the', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'tk', c.tai_khoan_id, 'ngay', c.ngay_tt, 'so_tien', c.so_tien, 'nd', c.noi_dung, 'ma', c.ma_nguon)), '[]')
                  from kt_chi c where c.tai_khoan_id = any(v_the) and not c.da_xoa and c.trang_thai = 'da_tt'
                   and (c.ngay_tt between k.tu - 10 and k.den + 10 or c.ma_nguon like 'the:%')),
    -- phiếu chi bên ngân hàng có thể là khoản trả thẻ: cùng số tiền với dòng trả sao kê, hoặc nội dung nhắc thẻ / sao kê
    'chi_tra', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'tk', t.ten, 'ngay', c.ngay_tt, 'so_tien', c.so_tien, 'nd', c.noi_dung,
                  'loai', (select ten from kt_loai where id = coalesce(c.loai_con_id, c.loai_id)), 'loai_id', c.loai_id, 'kht', c.khong_hach_toan, 'cp', c.chia_cp is not null)), '[]')
                  from kt_chi c join kt_tai_khoan t on t.id = c.tai_khoan_id
                 where not c.da_xoa and c.trang_thai = 'da_tt' and t.loai <> 'the_tin_dung' and c.ngay_tt between k.tu - 15 and k.den + 45
                   and (c.so_tien in (select s.co from kt_sao_ke s where s.ky_id = k.id and s.co > 0)
                        or (v_so is not null and c.noi_dung like '%' || v_so || '%')
                        or c.noi_dung ~* '(visa|thẻ tín dụng|the tin dung|sao kê thẻ|thanh toán thẻ|thanh toan the|thanh toán sk|thanh toan sk)')),
    'goi_y', (select coalesce(jsonb_agg(to_jsonb(g)), '[]') from kt_the_goi_y g),
    'lich', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'khoan', l.khoan, 'co_so', l.co_so, 'han_tu', l.han_tu, 'han_den', l.han_den, 'so_tien', l.so_tien, 'tra_the', l.tra_the)
               order by l.khoan), '[]') from kt_lich_tt l where not l.da_xoa and l.tra_the is not null));
end $f$;

-- Ghi cả kỳ: p = {chi: [{sk_id, loai_id, don_vi_id, kht, lich_id, khoa}], tra: [chi_id …]}
create or replace function public.kt_the_ghi(p_phien text, p_ky bigint, p jsonb) returns jsonb
 language plpgsql security definer set search_path = public as $f$
declare u kt_nguoi_dung; k kt_sao_ke_ky; r jsonb; s kt_sao_ke; c kt_chi; l kt_lich_tt; v_id bigint; v_dv int; v_loai int;
        n_chi int := 0; n_tra int := 0; n_lich int := 0; v_ky text; v_da_lich bigint[] := '{}';
begin
  u := kt_chan(p_phien, 'chi', true);
  if coalesce(current_setting('kt.chi_xem', true), '') = '1' then raise exception 'Đang ở chế độ Xem như — chỉ xem'; end if;
  if not kt_co_quyen(u, 'chi_duyet') then raise exception 'Chỉ kế toán ghi chi phí từ sao kê thẻ' using errcode = '42501'; end if;
  select * into k from kt_sao_ke_ky where id = p_ky;
  if k.id is null then raise exception 'Không thấy kỳ sao kê'; end if;
  if (k.thong_tin->>'the') is null then raise exception 'Kỳ này không phải sao kê thẻ tín dụng'; end if;
  perform set_config('kt.nguoi', u.ho_ten, true);
  v_ky := to_char(k.tu, 'DD/MM') || '–' || to_char(k.den, 'DD/MM/YYYY');

  for r in select * from jsonb_array_elements(coalesce(p->'chi', '[]')) loop
    select * into s from kt_sao_ke where id = (r->>'sk_id')::bigint and ky_id = k.id;
    if s.id is null or coalesce(s.no, 0) <= 0 then raise exception 'Dòng sao kê % không phải khoản tiêu thẻ của kỳ này', r->>'sk_id'; end if;
    if exists (select 1 from kt_chi where ma_nguon = 'the:' || s.id and not da_xoa) then continue; end if;   -- đã ghi rồi (bấm 2 lần)
    v_loai := nullif(r->>'loai_id', '')::int; v_dv := nullif(r->>'don_vi_id', '')::int;
    if v_loai is null then raise exception 'Dòng % (%): chưa chọn loại chi', s.stt, left(s.noi_dung, 40); end if;
    insert into kt_chi (nguoi_de_nghi, noi_dung, so_tien, ngay_de_nghi, ngay_su_dung, ngay_tt, tai_khoan_id, loai_id, phan_bo, trang_thai,
                        nguon, ma_nguon, tao_boi, khong_hach_toan, ghi_chu)
    values (u.ho_ten, coalesce(nullif(trim(s.noi_dung), ''), 'Tiêu thẻ'), s.no, s.ngay, s.ngay, s.ngay, k.tk_id, v_loai,
            case when v_dv is null then '[]'::jsonb else jsonb_build_array(jsonb_build_object('don_vi_id', v_dv, 'so_tien', s.no)) end, 'da_tt',
            'sao_ke_the', 'the:' || s.id, u.ho_ten, coalesce((r->>'kht')::boolean, false), 'Ghi từ sao kê thẻ kỳ ' || v_ky)
    returning id into v_id;
    n_chi := n_chi + 1;
    perform kt_ghi_nhat_ky(u.ho_ten, 'kt_chi', v_id, 'them', jsonb_build_object('nguon', 'sao_ke_the', 'ky', k.id, 'sk_id', s.id));
    -- nhớ cách phân loại theo nơi bán
    if nullif(r->>'khoa', '') is not null then
      insert into kt_the_goi_y (khoa, loai_id, don_vi_id, khong_hach_toan, lich_id, sua_boi, sua_luc)
      values (r->>'khoa', v_loai, v_dv, coalesce((r->>'kht')::boolean, false), nullif(r->>'lich_id', '')::bigint, u.ho_ten, now())
      on conflict (khoa) do update set loai_id = excluded.loai_id, don_vi_id = excluded.don_vi_id, khong_hach_toan = excluded.khong_hach_toan,
             lich_id = excluded.lich_id, sua_boi = excluded.sua_boi, sua_luc = excluded.sua_luc;
    end if;
    -- lịch thanh toán trả bằng thẻ: ghi Đã thanh toán kỳ đang chờ (chỉ khi hạn kỳ đó không quá xa ngày tiêu thẻ)
    if nullif(r->>'lich_id', '') is not null then
      select * into l from kt_lich_tt where id = (r->>'lich_id')::bigint and not da_xoa for update;
      if l.id is not null and not (l.id = any(v_da_lich)) and l.han_tu <= s.ngay + 45 then   -- 1 lần ghi chỉ tick 1 kỳ / khoản (2 dòng cùng nơi bán không đẩy 2 kỳ)
        v_da_lich := v_da_lich || l.id;
        insert into kt_lich_tt_tra (lich_id, ky_tu, ky_den, ngay, so_tien, chi_id, boi) values (l.id, l.han_tu, l.han_den, s.ngay, s.no, v_id, u.ho_ten);
        update kt_lich_tt set han_tu = (han_tu + make_interval(months => chu_ky))::date, han_den = (han_den + make_interval(months => chu_ky))::date,
               da_nhac_sap = null, da_nhac_qua = null, sua_boi = u.ho_ten, sua_luc = now() where id = l.id;
        insert into kt_nhat_ky (nguoi, bang, hanh_dong, du_lieu) values (u.ho_ten, 'kt_lich_tt', 'da_tra', jsonb_build_object('id', l.id, 'ky', l.han_tu, 'so_tien', s.no, 'chi_id', v_id, 'nguon', 'sao_ke_the'));
        n_lich := n_lich + 1;
      end if;
    end if;
  end loop;

  -- khoản trả sao kê bên ngân hàng → không phải chi phí
  for r in select * from jsonb_array_elements(coalesce(p->'tra', '[]')) loop
    select * into c from kt_chi where id = (r #>> '{}')::bigint and not da_xoa for update;
    if c.id is null or c.trang_thai <> 'da_tt' then raise exception 'Phiếu chi % không còn / chưa thanh toán', r #>> '{}'; end if;
    if exists (select 1 from kt_tai_khoan where id = c.tai_khoan_id and loai = 'the_tin_dung') then raise exception 'PC% là phiếu trên TK thẻ, không phải khoản trả thẻ', lpad(c.id::text, 6, '0'); end if;
    if c.loai_id = 128 and c.khong_hach_toan and c.chia_cp is null then continue; end if;
    update kt_chi set loai_id = 128, khong_hach_toan = true, chia_cp = null, sua_boi = u.ho_ten, sua_luc = now() where id = c.id;
    perform kt_ghi_nhat_ky(u.ho_ten, 'kt_chi', c.id, 'sua', jsonb_build_object('tra_no_the', true, 'ky', k.id,
            'cu', jsonb_build_object('loai_id', c.loai_id, 'loai_con_id', c.loai_con_id, 'khong_hach_toan', c.khong_hach_toan, 'chia_cp', c.chia_cp)));
    n_tra := n_tra + 1;
  end loop;
  return jsonb_build_object('chi', n_chi, 'tra', n_tra, 'lich', n_lich);
end $f$;

revoke all on function public.kt_ds_the_sao_ke(text, bigint) from public;
revoke all on function public.kt_the_ghi(text, bigint, jsonb) from public;
grant execute on function public.kt_ds_the_sao_ke(text, bigint) to anon, authenticated;
grant execute on function public.kt_the_ghi(text, bigint, jsonb) to anon, authenticated;

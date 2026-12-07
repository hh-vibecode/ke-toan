-- ════════════════════════════════════════════════════════════════════════════
-- TÁCH VAT KHỎI P&L + SỔ VAT CÔNG TY (VIEC 464 / 467 — 07/12/2026)
-- Kế toán 05/12: "phần báo cáo P&L, chị muốn tách phần VAT ra quản lí VAT đầu ra đầu vào riêng, 1 số chi phí thực tế lại bao gồm cả VAT đầu vào
-- => lên báo cáo hơi sai" — anh: "báo mr Mon lên phương án". Kế toán trả lời 07/12: VAT đầu vào tính theo THÁNG XUẤT HOÁ ĐƠN; công ty khai GTGT THEO QUÝ;
-- giá nhập Kiot hàng nhập khẩu đã tách VAT (hàng nội địa còn gồm VAT, ít, tách sau).
-- (1) kt_chi.tien_vat: tiền VAT đầu vào của phiếu — trống = tự tính từ HĐ MISA đã gắn (số tiền phiếu × thuế / tổng của các HĐ gắn), kế toán sửa tay được.
--     Chỉ công ty có HĐ MISA (2 HKD không khấu trừ VAT → không có HĐ gắn, giữ nguyên).
-- (2) kt_v_chi_ht (chi phí theo kỳ hạch toán — P&L, báo cáo quản trị, chi phí, drill, khoản định kỳ): từ T9/2026 tien = phần TRƯỚC VAT, thêm cột vat.
--     Phiếu nộp thuế GTGT công ty (loại "Thuế VAT đã khấu trừ", chi từ TK công ty "CTY") không còn là chi phí → ra khỏi view (không cần tick tay).
-- (3) kt_so_vat(năm): dữ liệu trang Sổ VAT — đầu ra meInvoice · đầu vào MISA (đã / chưa gắn phiếu) · VAT nhập tay trên phiếu không có HĐ · đã nộp.
-- Monsieur Claude
-- ════════════════════════════════════════════════════════════════════════════

alter table public.kt_chi add column if not exists tien_vat numeric;   -- null = tự tính từ HĐ đã gắn

-- tỷ lệ VAT của 1 phiếu (0..1): sửa tay → tien_vat / số tiền; không thì Σ thuế / Σ tổng của HĐ MISA đã gắn
create or replace function public.kt_chi_vat_tl(p_id bigint, p_so numeric, p_tay numeric) returns numeric
language sql stable security definer set search_path = public as $$
  select case when p_tay is not null then least(greatest(p_tay / nullif(p_so, 0), 0), 1)
              else coalesce((select least(greatest(sum(t.tien_thue) / nullif(sum(t.tong), 0), 0), 1)
                               from kt_chi_hd g join kt_thue_hd t on t.ma_ngoai = g.hd_ma and t.nguon like 'misabot:%' where g.chi_id = p_id), 0) end
$$;
revoke all on function public.kt_chi_vat_tl(bigint, numeric, numeric) from public, anon, authenticated;

-- phiếu nộp thuế GTGT của công ty (không phải chi phí)
create or replace function public.kt_chi_nop_gtgt(p_loai int, p_loai_con int, p_tk int) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(p_loai_con, p_loai) = (select id from kt_loai where nhom = 'chi' and ten = 'Thuế VAT đã khấu trừ' limit 1)
     and exists (select 1 from kt_tai_khoan k where k.id = p_tk and k.ten ~ '\mCTY\M')
$$;
revoke all on function public.kt_chi_nop_gtgt(int, int, int) from public, anon, authenticated;

create or replace view public.kt_v_chi_ht as
 select z.chi_id, z.loai_id, z.thang, z.don_vi_id, z.tien * (1 - z.tl) as tien, z.tien * z.tl as vat
   from (
 select c.id as chi_id, coalesce(c.loai_con_id, c.loai_id) as loai_id, m.thang, ((pb.value ->> 'don_vi_id'))::integer as don_vi_id,
        coalesce(((pt.value ->> 'so_tien'))::numeric, c.so_tien) * coalesce(((pb.value ->> 'so_tien'))::numeric / nullif(c.so_tien, 0), 1) as tien,
        case when m.thang >= '2026-09' then kt_chi_vat_tl(c.id, c.so_tien, c.tien_vat) else 0 end as tl
   from kt_chi c
   left join lateral jsonb_array_elements(case when jsonb_typeof(c.phan_bo_thang) = 'array' and jsonb_array_length(c.phan_bo_thang) > 0 then c.phan_bo_thang else null end) pt(value) on true
   left join lateral jsonb_array_elements(case when jsonb_typeof(c.phan_bo) = 'array' and jsonb_array_length(c.phan_bo) > 0 then c.phan_bo else null end) pb(value) on true
   cross join lateral (select coalesce(pt.value ->> 'thang', c.thang_ht, to_char(coalesce(c.ngay_su_dung, c.ngay_de_nghi, c.ngay_tt)::timestamptz, 'YYYY-MM')) as thang) m
  where not c.da_xoa and c.trang_thai = any (array['cho_tt', 'da_tt']) and not c.la_tam_ung and not c.khong_hach_toan and c.loai_dn = 'thanh_toan'
    and not kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id)
    and not (c.chia_cp is not null and (select coalesce(sum((g.value ->> 'so_tien')::numeric), 0) from jsonb_array_elements(c.chia_cp -> 'nhom') g(value)) = c.so_tien)
 union all
 select c.id, ((g.value ->> 'loai_id'))::integer, m.thang, ((x.value ->> 'don_vi_id'))::integer, ((x.value ->> 'so_tien'))::numeric,
        case when m.thang >= '2026-09' then kt_chi_vat_tl(c.id, c.so_tien, c.tien_vat) else 0 end
   from kt_chi c
   cross join lateral jsonb_array_elements(c.chia_cp -> 'nhom') g(value)
   cross join lateral jsonb_array_elements(g.value -> 'phan_bo') x(value)
   cross join lateral (select coalesce(c.chia_cp ->> 'thang', c.thang_ht) as thang) m
  where not c.da_xoa and c.trang_thai = any (array['cho_tt', 'da_tt']) and not c.la_tam_ung and not c.khong_hach_toan and c.loai_dn = 'thanh_toan'
    and not kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id)
    and c.chia_cp is not null and (select coalesce(sum((g2.value ->> 'so_tien')::numeric), 0) from jsonb_array_elements(c.chia_cp -> 'nhom') g2(value)) = c.so_tien
 ) z;

-- kế toán sửa tay tiền VAT của phiếu (null = về tự tính từ HĐ đã gắn)
create or replace function public.kt_chi_dat_vat(p_phien text, p_id bigint, p_vat numeric) returns void
language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; v_so numeric;
begin
  u := kt_chan(p_phien, 'chi', true);
  select so_tien into v_so from kt_chi where id = p_id and not da_xoa;
  if v_so is null then raise exception 'Không thấy phiếu chi'; end if;
  if p_vat is not null and (p_vat < 0 or p_vat > v_so) then raise exception 'Tiền VAT phải từ 0 đến số tiền phiếu'; end if;
  update kt_chi set tien_vat = p_vat, sua_boi = u.ho_ten, sua_luc = now() where id = p_id;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_chi', p_id, 'tien_vat', jsonb_build_object('tien_vat', p_vat));
end $$;
revoke all on function public.kt_chi_dat_vat(text, bigint, numeric) from public;
grant execute on function public.kt_chi_dat_vat(text, bigint, numeric) to anon, authenticated;

-- dữ liệu trang Sổ VAT công ty (1 năm)
create or replace function public.kt_so_vat(p_phien text, p_nam int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare d0 date := make_date(p_nam, 1, 1); d1 date := make_date(p_nam, 12, 31);
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  return jsonb_build_object(
    -- đầu ra: HĐ công ty meInvoice (bỏ HĐ huỷ, HĐ đã bị thay thế — cùng luật P&L kt_vat_599)
    'ra', (select coalesce(jsonb_agg(jsonb_build_object('so', x.so_hd, 'kh', x.ky_hieu, 'ngay', x.ngay, 'mst', x.mst, 'ten', x.nguoi_mua,
              'tien', x.thanh_tien, 'vat', x.tien_thue) order by x.ngay, x.so_hd), '[]')
             from kt_thue_hd x where x.hkd = 'CTY' and x.chieu = 'ra' and x.nguon like 'meinvoice:%' and x.so_hd is not null and x.ngay between d0 and d1
              and coalesce((x.misa->>'EInvoiceStatus')::int, 1) <> 2
              and not (coalesce((x.misa->>'RefInvoiceStatus')::int, 0) = 3 and coalesce((x.misa->>'EInvoiceStatus')::int, 1) = 1)),
    -- đầu vào: HĐ MISA "Xử lý hoá đơn" theo NGÀY HOÁ ĐƠN + phiếu chi đã gắn
    'vao', (select coalesce(jsonb_agg(jsonb_build_object('ma', x.ma_ngoai, 'so', x.so_hd, 'kh', x.ky_hieu, 'ngay', x.ngay, 'mst', x.mst, 'ten', x.nguoi_mua,
              'tien', x.thanh_tien, 'vat', x.tien_thue, 'tong', x.tong,
              'pc', (select jsonb_agg(g.chi_id order by g.chi_id) from kt_chi_hd g join kt_chi c on c.id = g.chi_id and not c.da_xoa where g.hd_ma = x.ma_ngoai)) order by x.ngay, x.so_hd), '[]')
             from kt_thue_hd x where x.nguon like 'misabot:%' and x.ngay between d0 and d1),
    -- VAT nhập tay trên phiếu chi không gắn HĐ MISA (vd VAT hàng nhập khẩu theo tờ khai) — tính theo ngày phiếu
    'khac', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'nd', c.noi_dung, 'so_tien', c.so_tien, 'vat', c.tien_vat)
              order by coalesce(c.ngay_tt, c.ngay_de_nghi)), '[]')
             from kt_chi c where not c.da_xoa and c.trang_thai in ('cho_tt', 'da_tt') and coalesce(c.tien_vat, 0) > 0
              and not exists (select 1 from kt_chi_hd g where g.chi_id = c.id) and coalesce(c.ngay_tt, c.ngay_de_nghi) between d0 and d1),
    -- đã nộp: phiếu nộp thuế GTGT công ty (cả năm sau, để nộp quý 4 năm nay vào tháng 1 năm sau)
    'nop', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'nd', c.noi_dung, 'so_tien', c.so_tien, 'thang_ht', c.thang_ht, 'tt', c.trang_thai)
              order by coalesce(c.ngay_tt, c.ngay_de_nghi)), '[]')
             from kt_chi c where not c.da_xoa and c.trang_thai in ('cho_tt', 'da_tt') and kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id)
              and coalesce(c.ngay_tt, c.ngay_de_nghi) between d0 and d1 + 120),
    -- VAT đã tách khỏi chi phí P&L theo tháng hạch toán (để đối chiếu)
    'pl', (select coalesce(jsonb_agg(jsonb_build_object('thang', thang, 'vat', vat) order by thang), '[]') from (
             select h.thang, round(sum(h.vat)) vat from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id
              where l.nhom_bc = 'Chi vận hành & quản lí' and h.thang like p_nam || '-%' and h.vat <> 0 group by 1) y));
end $$;
revoke all on function public.kt_so_vat(text, int) from public;
grant execute on function public.kt_so_vat(text, int) to anon, authenticated;

-- kt_hd_vao_goi_y: da_ghep thêm 'thue' (tiền thuế HĐ) để trang phiếu chi hiện VAT tự tính
CREATE OR REPLACE FUNCTION public.kt_hd_vao_goi_y(p_phien text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d kt_hd_goi_y_dem; v jsonb;
begin
  perform kt_chan(p_phien, 'chi');
  select * into d from kt_hd_goi_y_dem where id = 1;
  if d.ban_tinh is not null and d.ban_tinh = d.ban then
    v := d.du_lieu;
  else
    v := (select coalesce(jsonb_agg(to_jsonb(z) order by z.chi_id, z.diem desc), '[]') from (
            select chi_id, hd_ma, so_hd, ky_hieu, ngay_hd ngay, ncc, mst, tong, diem, ly_do from kt_ung_vien_hd_vao2()) z);
    -- chỉ ghi khi chưa ai đổi dữ liệu trong lúc tính (so phiên bản đã đọc lúc đầu)
    update kt_hd_goi_y_dem set du_lieu = v, ban_tinh = d.ban, tinh_luc = now() where id = 1 and ban = d.ban;
  end if;
  return jsonb_build_object(
    'goi_y', v,
    'da_ghep', (select coalesce(jsonb_agg(jsonb_build_object('chi_id', chi_id, 'hd_ma', hd_ma, 'so_hd', so_hd, 'ky_hieu', ky_hieu, 'ngay', ngay_hd,
        'ncc', ncc, 'mst', mst, 'tong', tong, 'thue', (select t.tien_thue from kt_thue_hd t where t.ma_ngoai = kt_chi_hd.hd_ma and t.nguon like 'misabot:%' limit 1), 'cach', cach, 'boi', boi, 'luc', luc, 'ly_do', ly_do)), '[]') from kt_chi_hd),
    'keo_luc', (select max(keo_luc) from kt_thue_hd where nguon like 'misabot:%'));
end $function$
;

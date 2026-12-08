-- Sổ VAT: thêm nguồn VAT chi phí hồ sơ nhập khẩu (08/12/2026). Monsieur Claude
CREATE OR REPLACE FUNCTION public.kt_so_vat(p_phien text, p_nam integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    -- 07/12/2026 anh: "đẩy VAT vào sổ VAT" — VAT quảng cáo Meta theo biên lai (số chốt tháng app MKT, bảng mkt_ads_chot_thang — CHỈ ĐỌC, chỉ tháng trang_thai 'du'), theo tháng chi tiêu. — Monsieur Claude
    'ads', (select coalesce(jsonb_agg(jsonb_build_object('thang', a.thang, 'th', a.thuong_hieu, 'tk', a.ten_tai_khoan, 'nt', a.nen_tang, 'chi', a.chi_truoc_vat, 'vat', a.vat, 'tong', a.tong)
              order by a.thang, a.thuong_hieu), '[]')
             from mkt_ads_chot_thang a where a.trang_thai = 'du' and coalesce(a.vat, 0) <> 0 and a.thang like p_nam || '-%'),
    -- 08/12/2026 kế toán: VAT chi phí hồ sơ nhập khẩu (bảng kê forwarder: cột VAT từng khoản · khoản 'vat_nk' = VAT hàng NK theo tờ khai) — theo ngày khoản, trống thì ngày hàng về.
    -- trung: 'pc' = khoản đã nối phiếu chi có VAT / HĐ MISA (đã ở khac / vao) · 'hd' = số HĐ trùng HĐ MISA đầu vào (đã ở vao) → trang không cộng. — Monsieur Claude
    'nk', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'lo', l.id, 'ma', l.ma, 'ngay', z.ngay, 'nd', c.noi_dung, 'loai', c.loai, 'tien', case when c.loai = 'vat_nk' then null else c.so_tien end,
              'vat', z.vat, 'hd', c.so_hd, 'trung', z.trung) order by z.ngay, c.id), '[]')
             from kt_lo_nk_cp c join kt_lo_nk l on l.id = c.lo_id and not l.da_xoa
             cross join lateral (select coalesce(c.ngay, l.ngay_ve, l.ngay_kh, c.tao_luc::date) ngay, case when c.loai = 'vat_nk' then c.so_tien else c.tien_vat end vat,
                    case when c.chi_id is not null and exists (select 1 from kt_chi k where k.id = c.chi_id and not k.da_xoa and (coalesce(k.tien_vat, 0) > 0 or exists (select 1 from kt_chi_hd g where g.chi_id = k.id))) then 'pc'
                         when nullif(regexp_replace(coalesce(c.so_hd, ''), '\D', '', 'g'), '') is not null and exists (select 1 from kt_thue_hd x where x.nguon like 'misabot:%'
                              and ltrim(regexp_replace(coalesce(x.so_hd, ''), '\D', '', 'g'), '0') = ltrim(regexp_replace(c.so_hd, '\D', '', 'g'), '0')) then 'hd' end trung) z
            where not c.da_xoa and coalesce(z.vat, 0) > 0 and z.ngay between d0 and d1),
    -- đã nộp: phiếu nộp thuế GTGT công ty (cả năm sau, để nộp quý 4 năm nay vào tháng 1 năm sau)
    'nop', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ngay', coalesce(c.ngay_tt, c.ngay_de_nghi), 'nd', c.noi_dung, 'so_tien', c.so_tien, 'thang_ht', c.thang_ht, 'tt', c.trang_thai)
              order by coalesce(c.ngay_tt, c.ngay_de_nghi)), '[]')
             from kt_chi c where not c.da_xoa and c.trang_thai in ('cho_tt', 'da_tt') and kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id)
              and coalesce(c.ngay_tt, c.ngay_de_nghi) between d0 and d1 + 120),
    -- VAT đã tách khỏi chi phí P&L theo tháng hạch toán (để đối chiếu)
    'pl', (select coalesce(jsonb_agg(jsonb_build_object('thang', thang, 'vat', vat) order by thang), '[]') from (
             select h.thang, round(sum(h.vat)) vat from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id
              where l.nhom_bc = 'Chi vận hành & quản lí' and h.thang like p_nam || '-%' and h.vat <> 0 group by 1) y));
end $function$;

-- 08/12/2026 (kiểm bộ lọc Phiếu chi, skill kt-kiem-thu): trang lọc phiếu chi theo NGÀY SỬ DỤNG nhưng kt_ds chỉ tải theo ngày đề nghị / ngày chi →
-- phiếu đề nghị trễ > 4 tháng (vd #705, #715: sử dụng 11/02, đề nghị 06, chi 07) không hiện ở tháng sử dụng. Thêm điều kiện ngày sử dụng (chỉ nhánh chi). — Monsieur Claude
CREATE OR REPLACE FUNCTION public.kt_ds(p_phien text, p_bang text, p_tu date, p_den date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u kt_nguoi_dung; v_tat boolean;
begin
  if p_bang = 'chi' then
    u := kt_chan(p_phien);
    v_tat := kt_co_quyen(u, 'chi');
    if not v_tat and not kt_co_quyen(u, 'chi_de_nghi') and not kt_co_quyen(u, 'chi_tt') then
      raise exception 'Tài khoản chưa được cấp quyền xem trang này' using errcode = '42501';
    end if;
    return coalesce((select jsonb_agg(to_jsonb(c) || jsonb_build_object('so_ct', (select count(*) from kt_chung_tu k
        where k.bang = 'chi' and k.dong_id = c.id and not k.da_xoa), 'nghi_loai', kt_nghi_loai(c), 'thieu_unc', kt_thieu_unc(c), 'nhac_mo', kt_nhac_mo('chi', c.id)) order by coalesce(c.ngay_tt, c.ngay_de_nghi) desc, c.id desc) from kt_chi c
      where not da_xoa and not kt_an_thu(u, c.noi_dung) and (v_tat or c.tao_boi = u.ho_ten
          or (kt_co_quyen(u, 'chi_tt') and c.trang_thai in ('cho_tt','da_tt') and exists (select 1 from kt_tai_khoan t where t.id = c.tai_khoan_id and t.thu_quy_chi))
          or (kt_co_quyen(u, 'chi_tt') and c.trang_thai = 'da_tt' and c.co_hd_do)) and (ngay_de_nghi between p_tu and p_den or ngay_tt between p_tu and p_den or ngay_su_dung between p_tu and p_den
        or trang_thai in ('cho_duyet','cho_gd','cho_tt'))), '[]');
  end if;
  u := kt_chan(p_phien, p_bang);
  if p_bang = 'thu' then
    return coalesce((select jsonb_agg(to_jsonb(t) || jsonb_build_object('so_ct', (select count(*) from kt_chung_tu k
        where k.bang = 'thu' and k.dong_id = t.id and not k.da_xoa), 'nhac_mo', kt_nhac_mo('thu', t.id)) order by t.ngay desc, t.id desc) from kt_thu t
      where not da_xoa and not kt_an_thu(u, t.noi_dung) and ngay between p_tu and p_den), '[]');
  elsif p_bang = 'dieu_chuyen' then
    return coalesce((select jsonb_agg(to_jsonb(d) || jsonb_build_object('so_ct', (select count(*) from kt_chung_tu k
        where k.bang = 'dieu_chuyen' and k.dong_id = d.id and not k.da_xoa)) order by d.ngay desc, d.id desc) from kt_dieu_chuyen d
      where not da_xoa and not kt_an_thu(u, d.noi_dung) and ngay between p_tu and p_den), '[]');
  elsif p_bang = 'cong_no' then
    return coalesce((select jsonb_agg(x order by x->>'ngay' desc) from (
      select to_jsonb(n) || jsonb_build_object('da_thu', coalesce(t.da_thu, 0), 'lan_thu', coalesce(t.lan, '[]'::jsonb),
        'con_no', n.so_tien - n.tra_hang - coalesce(t.da_thu, 0)) x
      from kt_cong_no n
      left join lateral (select sum(so_tien) da_thu, jsonb_agg(jsonb_build_object('id', id, 'ngay', ngay, 'so_tien', so_tien,
          'ghi_chu', ghi_chu) order by ngay) lan from kt_cong_no_thu where cong_no_id = n.id and not da_xoa) t on true
      where not n.da_xoa and (n.ngay between p_tu and p_den or n.so_tien - n.tra_hang - coalesce(t.da_thu, 0) <> 0)) s), '[]');
  elsif p_bang = 'sap_tra' then
    return coalesce((select jsonb_agg(to_jsonb(s) order by s.da_tra, s.han nulls last) from kt_sap_tra s where not da_xoa), '[]');
  end if;
  raise exception 'Bảng không hợp lệ';
end $function$;

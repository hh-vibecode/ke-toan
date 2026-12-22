-- 22/12/2026 (VIEC 514) — kế toán (anh chuyển): "bổ sung xem chi tiết phần chi phí lãi vay & phí tài chính, để xem hệ thống đang tính chi phí lãi vay chuẩn không".
-- CHỈ ĐỌC. Trả nguyên liệu cho cửa sổ P&L → Lãi vay & phí tài chính: từng khoản vay (lần nhận, lần trả đã trả) + phí qua phiếu chi. Điều kiện lấy lãi / phí = đúng kt_bc_pl2 'lai_vay'
-- nên cộng lại đúng số P&L; phần "lãi tính lại" (dư nợ từng ngày × lãi suất / 365) do trang tính. Quyền: trang P&L. — Monsieur Claude
create or replace function public.kt_pl_lai_ct(p_phien text, p_tu date, p_den date)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform kt_chan(p_phien, 'pl');
  return jsonb_build_object(
    'vay', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'ten', v.ten, 'ben', v.ben_cho_vay, 'ls', v.lai_suat, 'npl', v.ngoai_pl, 'xong', v.da_tat_toan, 'dh', v.ngay_dao_han,
        'nhan', (select coalesce(jsonb_agg(jsonb_build_array(n.ngay, n.so_tien) order by n.ngay), '[]') from kt_vay_nhan n where n.vay_id = v.id and not n.da_xoa and n.ngay <= p_den),
        'tra', (select coalesce(jsonb_agg(jsonb_build_array(t.id, t.ngay, t.goc, t.lai, t.ghi_chu, t.tao_boi) order by t.ngay, t.id), '[]') from kt_vay_tra t
                 where t.vay_id = v.id and not t.da_xoa and t.da_tra and t.ngay <= p_den)) order by v.id), '[]')
      from kt_vay v where not v.da_xoa or exists (select 1 from kt_vay_tra t where t.vay_id = v.id and not t.da_xoa and t.da_tra and t.lai <> 0 and t.ngay between p_tu and p_den)),
    'phi', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'so', so, 'ngay', ngay, 'nd', nd, 'tien', tien, 'thang', thang, 'bo', bo) order by ngay desc nulls last, id desc), '[]') from (
        select c.id, coalesce(c.kiot_ma, 'PC' || lpad(c.id::text, 6, '0')) so, coalesce(c.ngay_tt, c.ngay_de_nghi) ngay, c.noi_dung nd, h.thang, c.bo_qua_vay bo, sum(h.tien) tien
          from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id join kt_chi c on c.id = h.chi_id
         where l.ten = 'FINANCE - Lãi vay & phí tài chính' and h.thang between to_char(p_tu, 'YYYY-MM') and to_char(p_den, 'YYYY-MM') group by 1, 2, 3, 4, 5, 6) x));
end $$;
grant execute on function public.kt_pl_lai_ct(text, date, date) to anon, authenticated;

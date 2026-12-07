-- 07/12/2026 tối — app MKT ghi bù số chốt T10 → chi phí ads P&L theo số chốt MKT từ T10, bỏ hẳn 3 khoản định kỳ ads (9, 17, 18). TTV (Tự Tại Viên: page Nến Bơ + Shopee) chưa có đơn vị → không phân bổ. ĐÃ CHẠY. VIEC 474. Monsieur Claude
create or replace view kt_v_chi_ht as
SELECT chi_id,
    loai_id,
    thang,
    don_vi_id,
    tien * (1::numeric - tl) AS tien,
    tien * tl AS vat
   FROM ( SELECT c.id AS chi_id,
            COALESCE(c.loai_con_id, c.loai_id) AS loai_id,
            m.thang,
            (pb.value ->> 'don_vi_id'::text)::integer AS don_vi_id,
            COALESCE((pt.value ->> 'so_tien'::text)::numeric, c.so_tien) * COALESCE(((pb.value ->> 'so_tien'::text)::numeric) / NULLIF(c.so_tien, 0::numeric), 1::numeric) AS tien,
                CASE
                    WHEN m.thang >= '2026-09'::text THEN kt_chi_vat_tl(c.id, c.so_tien, c.tien_vat)
                    ELSE 0::numeric
                END AS tl
           FROM kt_chi c
             LEFT JOIN LATERAL jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(c.phan_bo_thang) = 'array'::text AND jsonb_array_length(c.phan_bo_thang) > 0 THEN c.phan_bo_thang
                    ELSE NULL::jsonb
                END) pt(value) ON true
             LEFT JOIN LATERAL jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(c.phan_bo) = 'array'::text AND jsonb_array_length(c.phan_bo) > 0 THEN c.phan_bo
                    ELSE NULL::jsonb
                END) pb(value) ON true
             CROSS JOIN LATERAL ( SELECT COALESCE(pt.value ->> 'thang'::text, c.thang_ht, to_char(COALESCE(c.ngay_su_dung, c.ngay_de_nghi, c.ngay_tt)::timestamp with time zone, 'YYYY-MM'::text)) AS thang) m
          WHERE NOT c.da_xoa AND (c.trang_thai = ANY (ARRAY['cho_tt'::text, 'da_tt'::text])) AND NOT c.la_tam_ung AND NOT c.khong_hach_toan AND c.loai_dn = 'thanh_toan'::text AND NOT kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id) AND NOT (c.chia_cp IS NOT NULL AND (( SELECT COALESCE(sum((g.value ->> 'so_tien'::text)::numeric), 0::numeric) AS "coalesce"
                   FROM jsonb_array_elements(c.chia_cp -> 'nhom'::text) g(value))) = c.so_tien)
        UNION ALL
         SELECT c.id,
            (g.value ->> 'loai_id'::text)::integer AS int4,
            m.thang,
            (x.value ->> 'don_vi_id'::text)::integer AS int4,
            (x.value ->> 'so_tien'::text)::numeric AS "numeric",
                CASE
                    WHEN m.thang >= '2026-09'::text THEN kt_chi_vat_tl(c.id, c.so_tien, c.tien_vat)
                    ELSE 0::numeric
                END AS "case"
           FROM kt_chi c
             CROSS JOIN LATERAL jsonb_array_elements(c.chia_cp -> 'nhom'::text) g(value)
             CROSS JOIN LATERAL jsonb_array_elements(g.value -> 'phan_bo'::text) x(value)
             CROSS JOIN LATERAL ( SELECT COALESCE(c.chia_cp ->> 'thang'::text, c.thang_ht) AS thang) m
          WHERE NOT c.da_xoa AND (c.trang_thai = ANY (ARRAY['cho_tt'::text, 'da_tt'::text])) AND NOT c.la_tam_ung AND NOT c.khong_hach_toan AND c.loai_dn = 'thanh_toan'::text AND NOT kt_chi_nop_gtgt(c.loai_id, c.loai_con_id, c.tai_khoan_id) AND c.chia_cp IS NOT NULL AND (( SELECT COALESCE(sum((g2.value ->> 'so_tien'::text)::numeric), 0::numeric) AS "coalesce"
                   FROM jsonb_array_elements(c.chia_cp -> 'nhom'::text) g2(value))) = c.so_tien
        UNION ALL
         SELECT NULL::bigint AS chi_id,
            92 AS loai_id,
            a.thang,
                CASE a.thuong_hieu
                    WHEN 'HT'::text THEN 2
                    WHEN 'CT'::text THEN 3
                    WHEN 'Shidai'::text THEN 4
                    WHEN 'Tuyển dụng'::text THEN 12
                    ELSE NULL::integer
                END AS don_vi_id,
            a.tong AS tien,
            COALESCE(a.vat / NULLIF(a.tong, 0::numeric), 0::numeric) AS tl
           FROM mkt_ads_chot_thang a
          WHERE a.trang_thai = 'du'::text AND a.tong IS NOT NULL AND a.thang >= '2026-10'::text) z;
update kt_pl_dinh_ky set da_xoa = true, sua_boi = 'Hệ thống', sua_luc = now(), ghi_chu = trim(coalesce(ghi_chu, '') || ' [07/12/2026: bỏ — chi phí ads lấy theo số chốt tháng app MKT từ T10]') where id in (9, 17, 18) and not da_xoa;

-- 16/12/2026 anh: "khớp lại tờ khai VAT đầu ra đầu vào đã nộp từ quý 1 đến quý 3" (3 file PDF tờ khai 01/GTGT ở Desktop).
-- Sổ VAT công ty trước đây chỉ có số app tự tính (nhãn "Tạm tính · chưa đối chiếu tờ khai", câu hỏi kế toán #69).
-- Thêm bảng tờ khai GTGT đã nộp theo quý (chỉ tiêu chính của mẫu 01/GTGT) → trang Sổ VAT:
--   · Quyết toán quý có tờ khai lấy theo tờ khai: [22] kỳ trước chuyển sang · [40] phải nộp · [43] chuyển kỳ sau.
--   · Tab "Tờ khai đã nộp": tờ khai ↔ sổ app ↔ lệch từng chỉ tiêu + ghi chú giải thích lệch. Thêm · Sửa · Xoá.
-- Tờ khai bổ sung: thêm dòng lần = 1, 2… → trang lấy lần mới nhất của quý.
-- Số liệu Q1–Q3 nạp bằng file .local (không commit — repo công khai). — Monsieur Claude

create table if not exists public.kt_gtgt_to_khai (
  id bigserial primary key,
  nam int not null, quy int not null check (quy between 1 and 4),
  lan int not null default 0,                 -- 0 lần đầu · n bổ sung lần thứ n
  ngay_nop date,
  c22 numeric default 0,                      -- thuế còn được khấu trừ kỳ trước chuyển sang
  c23 numeric default 0, c24 numeric default 0,     -- HHDV mua vào: giá trị · thuế
  c23a numeric default 0, c24a numeric default 0,   -- trong đó nhập khẩu
  c25 numeric default 0,                      -- thuế mua vào được khấu trừ
  c34 numeric default 0, c35 numeric default 0,     -- tổng doanh thu · thuế bán ra
  c36 numeric default 0,                      -- thuế phát sinh trong kỳ
  c40 numeric default 0,                      -- thuế còn phải nộp
  c43 numeric default 0,                      -- còn được khấu trừ chuyển kỳ sau
  nh_dt numeric default 0,                    -- trong [34]: doanh thu 2 nhà hàng (phụ lục 01-6) — app không theo dõi nhà hàng
  ghi_chu text,
  tao_boi text, tao_luc timestamptz default now(), sua_boi text, sua_luc timestamptz,
  da_xoa boolean not null default false
);
create unique index if not exists kt_gtgt_to_khai_ky on public.kt_gtgt_to_khai (nam, quy, lan) where not da_xoa;
alter table public.kt_gtgt_to_khai enable row level security;
revoke all on public.kt_gtgt_to_khai from anon, authenticated;

create or replace function public.kt_gtgt_tk_luu(p_phien text, p jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung; v_id bigint := nullif(p->>'id', '')::bigint;
  n numeric[]; k text; c text[] := array['c22','c23','c24','c23a','c24a','c25','c34','c35','c36','c40','c43','nh_dt'];
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  if coalesce((p->>'nam')::int, 0) < 2026 or coalesce((p->>'quy')::int, 0) not between 1 and 4 then raise exception 'Chọn năm và quý'; end if;
  foreach k in array c loop
    if coalesce(nullif(p->>k, ''), '0') !~ '^-?\d+(\.\d+)?$' then raise exception 'Ô [%] phải là số', k; end if;
  end loop;
  if exists (select 1 from kt_gtgt_to_khai t where not t.da_xoa and t.nam = (p->>'nam')::int and t.quy = (p->>'quy')::int
              and t.lan = coalesce(nullif(p->>'lan', '')::int, 0) and t.id is distinct from v_id) then
    raise exception 'Quý này đã có tờ khai lần %', case when coalesce(nullif(p->>'lan', '')::int, 0) = 0 then 'đầu' else 'bổ sung ' || (p->>'lan') end;
  end if;
  if v_id is null then
    insert into kt_gtgt_to_khai (nam, quy, lan, tao_boi) values ((p->>'nam')::int, (p->>'quy')::int, coalesce(nullif(p->>'lan', '')::int, 0), u.ho_ten) returning id into v_id;
  elsif not exists (select 1 from kt_gtgt_to_khai where id = v_id and not da_xoa) then raise exception 'Không thấy tờ khai';
  end if;
  update kt_gtgt_to_khai set nam = (p->>'nam')::int, quy = (p->>'quy')::int, lan = coalesce(nullif(p->>'lan', '')::int, 0),
         ngay_nop = nullif(p->>'ngay_nop', '')::date,
         c22 = coalesce(nullif(p->>'c22', '')::numeric, 0), c23 = coalesce(nullif(p->>'c23', '')::numeric, 0), c24 = coalesce(nullif(p->>'c24', '')::numeric, 0),
         c23a = coalesce(nullif(p->>'c23a', '')::numeric, 0), c24a = coalesce(nullif(p->>'c24a', '')::numeric, 0), c25 = coalesce(nullif(p->>'c25', '')::numeric, 0),
         c34 = coalesce(nullif(p->>'c34', '')::numeric, 0), c35 = coalesce(nullif(p->>'c35', '')::numeric, 0), c36 = coalesce(nullif(p->>'c36', '')::numeric, 0),
         c40 = coalesce(nullif(p->>'c40', '')::numeric, 0), c43 = coalesce(nullif(p->>'c43', '')::numeric, 0), nh_dt = coalesce(nullif(p->>'nh_dt', '')::numeric, 0),
         ghi_chu = nullif(trim(coalesce(p->>'ghi_chu', '')), ''), sua_boi = u.ho_ten, sua_luc = now()
   where id = v_id;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_gtgt_to_khai', v_id, case when p->>'id' is null or p->>'id' = '' then 'them' else 'sua' end, p);
  return v_id;
end $$;
revoke all on function public.kt_gtgt_tk_luu(text, jsonb) from public;
grant execute on function public.kt_gtgt_tk_luu(text, jsonb) to anon, authenticated;

create or replace function public.kt_gtgt_tk_xoa(p_phien text, p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare u kt_nguoi_dung;
begin
  u := kt_chan(p_phien, 'hoa_don_thue', true);
  update kt_gtgt_to_khai set da_xoa = true, sua_boi = u.ho_ten, sua_luc = now() where id = p_id and not da_xoa;
  if not found then raise exception 'Không thấy tờ khai'; end if;
  perform kt_ghi_nhat_ky(u.ho_ten, 'kt_gtgt_to_khai', p_id, 'xoa', null);
end $$;
revoke all on function public.kt_gtgt_tk_xoa(text, bigint) from public;
grant execute on function public.kt_gtgt_tk_xoa(text, bigint) to anon, authenticated;

-- kt_so_vat: thêm 'tk' (tờ khai đã nộp của năm, mọi lần — trang lấy lần mới nhất mỗi quý). Phần còn lại giữ nguyên bản 16/12 (kt-hd-thay-the).
create or replace function public.kt_so_vat(p_phien text, p_nam integer) returns jsonb
language plpgsql stable security definer set search_path = public as $function$
declare d0 date := make_date(p_nam, 1, 1); d1 date := make_date(p_nam, 12, 31);
begin
  perform kt_chan(p_phien, 'hoa_don_thue');
  return jsonb_build_object(
    -- đầu ra: HĐ công ty meInvoice (bỏ HĐ huỷ, HĐ đã bị thay thế — cùng luật P&L kt_vat_599)
    'ra', (select coalesce(jsonb_agg(jsonb_build_object('so', x.so_hd, 'kh', x.ky_hieu, 'ngay', x.ngay, 'mst', x.mst, 'ten', x.nguoi_mua,
              'tien', x.thanh_tien, 'vat', x.tien_thue) order by x.ngay, x.so_hd), '[]')
             from kt_thue_hd x where x.hkd = 'CTY' and x.chieu = 'ra' and x.nguon like 'meinvoice:%' and x.so_hd is not null and x.ngay between d0 and d1
              and coalesce((x.misa->>'EInvoiceStatus')::int, 1) <> 2
              and not (coalesce((x.misa->>'RefInvoiceStatus')::int, 0) = 3 and coalesce((x.misa->>'EInvoiceStatus')::int, 1) = 1)
              -- 16/12 bỏ HĐ đã bị THAY THẾ (TCHDon = 1 trong XML HĐ thay thế, kt_thue_hd_bi_thay) — Monsieur Claude
              and not exists (select 1 from kt_thue_hd_bi_thay() b where b.kh = x.ky_hieu and b.so = x.so_hd)),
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
    -- 16/12/2026: tờ khai GTGT đã nộp (kt_gtgt_to_khai) — Monsieur Claude
    'tk', (select coalesce(jsonb_agg(to_jsonb(t) - 'da_xoa' - 'tao_luc' order by t.quy, t.lan), '[]') from kt_gtgt_to_khai t where t.nam = p_nam and not t.da_xoa),
    -- VAT đã tách khỏi chi phí P&L theo tháng hạch toán (để đối chiếu)
    'pl', (select coalesce(jsonb_agg(jsonb_build_object('thang', thang, 'vat', vat) order by thang), '[]') from (
             select h.thang, round(sum(h.vat)) vat from kt_v_chi_ht h join kt_loai l on l.id = h.loai_id
              where l.nhom_bc = 'Chi vận hành & quản lí' and h.thang like p_nam || '-%' and h.vat <> 0 group by 1) y));
end $function$;

notify pgrst, 'reload schema';

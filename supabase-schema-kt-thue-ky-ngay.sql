-- Kỳ tồn sổ thuế theo NGÀY ('YYYY-MM-DD') — 2 HKD nạp file tồn lần cuối đến 03/12/2026, sau đó tồn theo đơn app (anh 03/12). — Monsieur Claude
create or replace function kt_thue_ky_den(p_ky text) returns date language sql immutable as $$
  select case when p_ky ~ '^\d{4}-Q[1-4]$' then (make_date(left(p_ky, 4)::int, right(p_ky, 1)::int * 3, 1) + interval '1 month' - interval '1 day')::date
              when p_ky ~ '^\d{4}-\d{2}$' then ((p_ky || '-01')::date + interval '1 month' - interval '1 day')::date
              when p_ky ~ '^\d{4}-\d{2}-\d{2}$' then p_ky::date end
$$;

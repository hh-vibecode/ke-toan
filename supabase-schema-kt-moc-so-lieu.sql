-- MỐC SỐ LIỆU (08/12/2026, anh: "lưu số liệu trước rồi hãy làm, để sau khi làm có thay đổi gì về số liệu khác với luồng cũ còn biết đường đối chiếu,
-- là có bị sửa sai hay không"). Mỗi lần chụp = 1 nhãn; mỗi dòng = kết quả nguyên văn 1 hàm báo cáo cho 1 kỳ.
-- Chụp / so bằng scripts/chup-so-lieu.js (chạy trên máy, khoá quản trị). Số liệu tài chính → chỉ nằm trong CSDL, không lên GitHub.
-- Bảng khoá kín: bật RLS, không policy, không quyền cho anon / authenticated. Monsieur Claude
create table if not exists kt_moc_so_lieu (
  id bigserial primary key,
  nhan text not null,              -- vd 'truoc-chuan-hoa-08-12'
  luc timestamptz not null default now(),
  ham text not null,               -- tên hàm (+ biến thể, vd kt_bc_qt:cs)
  ky text not null,                -- 'YYYY-MM' hoặc '-' (hàm không theo kỳ)
  tham_so jsonb,
  ket_qua jsonb,
  ms int,                          -- thời gian chạy hàm (đo tốc độ trước / sau)
  loi text,
  unique (nhan, ham, ky)
);
alter table kt_moc_so_lieu enable row level security;
revoke all on kt_moc_so_lieu from anon, authenticated;
revoke all on sequence kt_moc_so_lieu_id_seq from anon, authenticated;

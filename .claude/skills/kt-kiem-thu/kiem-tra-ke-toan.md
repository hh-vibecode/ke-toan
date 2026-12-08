# Phép thử kế toán (dùng khi test / đánh giá)

Mỗi phép thử: điều phải đúng → cách kiểm. Đã tự động: đánh dấu [cheo] (trong `chup-so-lieu.js cheo`).

## Cân đối & nối kỳ
- [cheo] Số dư cuối kỳ: Số dư TK = `kt_bao_cao` = Dòng tiền (đầu + ròng).
- [cheo] Số dư đầu kỳ: Số dư TK = Sổ quỹ = Dòng tiền = `kt_bao_cao`.
- [cheo] Nối kỳ: cuối tháng n = đầu tháng n+1.
- Số dư TK app = số dư sao kê ngân hàng cùng ngày (trang Đối chiếu sao kê) — lệch phải có giải thích từng giao dịch.
- Két tiền mặt cửa hàng: số app = số Kiot cuối ngày (Log so khớp).

## Doanh thu, giá vốn
- [cheo] DT gộp / trả hàng / giá vốn / giá vốn trả theo cơ sở: P&L = Bán hàng = Hiệu quả cơ sở = P&L nhóm khách.
- [cheo] DT thuần chia lương = DT gộp − trả.
- Tổng DT tháng = báo cáo doanh thu Kiot cùng tháng (đối chiếu nguồn gốc, không chỉ đối chéo nội bộ).
- Phiếu không có tiền thu (đơn đặt / phiếu tạm / đã xoá) không vào doanh thu, không vào so khớp.

## Chi phí
- [cheo] Chi phí hạch toán: Tổng quan = Ngân sách (thực) = Hiệu quả cơ sở (+ không phân bổ).
- Không lọt khoản ngoài P&L: trả gốc vay, tạm ứng, nộp GTGT công ty, điều chuyển nội bộ, chi cá nhân, trả nợ thẻ (phần Meta đã lấy số chốt MKT).
- Phiếu có khoản định kỳ: có phiếu thật > 0 → dùng phiếu thật, chưa có → ước tính (không cộng cả hai).
- Chi phí trả trước nhiều tháng chia theo `phan_bo_thang`, tổng các tháng = số tiền phiếu.

## Thuế
- Công ty: VAT đầu ra (meInvoice) − đầu vào (MISA + nhập khẩu + ads) theo quý = số tờ khai (khi có tờ khai; chưa có → "Tạm tính").
- 2 HKD: không khấu trừ VAT, VAT mua vào là chi phí; tồn sổ thuế không âm cuối kỳ.

## Công nợ, tồn kho
- Báo cáo theo tháng phải dùng số CUỐI THÁNG (không phải hôm nay) hoặc ghi rõ "tại hôm nay".
- Công nợ KH / NCC = số Kiot; tuổi nợ cộng lại = tổng nợ.

## Hoa hồng
- Theo tiền thực nhận (không theo giá trị HĐ); 3 nguyên tắc VIEC mục 3 (VAT theo TK nhận tiền + ngành hàng, online theo kênh Kiot, cọc chưa HĐ tính tháng nhận cọc).
- Đối chiếu Kiot trên trang Hoa hồng = "Khớp"; số Edge `kt-so-hh` = số trang.

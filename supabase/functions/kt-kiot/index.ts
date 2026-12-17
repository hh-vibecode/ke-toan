// Edge Function kt-kiot — LUỒNG KÉO KIOT RIÊNG của app kế toán (anh chốt 05/10/2026: không dùng chung MKT/Sale, 3 tiếng / lần).
// pg_cron 'kt-kiot' gọi hàm này (header x-kt-cron = secret KT_CRON_KEY). CHỈ ĐỌC Kiot (GET).
// Mỗi lần (mặc định):
//   1. Sổ quỹ 10 ngày gần nhất → kt_kiot_so_quy → kt_dong_bo_kiot() chép phiếu thu sang kt_thu.
//   2. (luồng mới 08/10) Khách · NCC · hàng hoá + tồn kho · hoá đơn · trả hàng · nhập hàng: chỉ phần Kiot SỬA từ lần trước
//      (lastModifiedFrom = mốc sửa mới nhất trong bảng − 2 giờ). Bảng trống → kéo đầy đủ.
//   3. kt_tinh_gia_von() cho hoá đơn mới. Ghi nhật ký.
// Body {"day_du":["khach","hang",...]} = kéo ĐẦY ĐỦ các loại đó (nạp ban đầu); {"chi":[...]} = chỉ chạy các loại đó.
// Kéo DỮ LIỆU CŨ theo khoảng (09/10/2026, anh: xử lý cả năm 2026): {"tu":"2026-01-01","den":"2026-02-01","chi":["so_quy","hoa_don",...],
//   "day_du":["hoa_don",...], "thu_tu":"2026-05-01"} — den KHÔNG gồm; phiếu thu Kiot chỉ chép sang kt_thu từ thu_tu (mặc định = tu).
// SO KHỚP VỚI KIOT (14/10/2026, anh: "làm log lịch sử kéo + dash so sánh khớp Kiot từng tháng"):
//   {"doi_chieu":{"thang":["2026-09"]}} (bỏ trống = tháng này + tháng trước) → kéo LẠI toàn bộ hoá đơn + trả hàng của tháng từ Kiot,
//   so từng mã với bảng app (thiếu / thừa / lệch trạng thái-tiền) + tổng theo chi nhánh → ghi kt_kiot_doi_chieu → tự ghi bù phần thiếu / lệch.
//   (14/10 tối) so thêm SỔ QUỸ, PHIẾU NHẬP, ĐƠN ĐẶT cùng tháng (thiếu / lệch → ghi bù, sổ quỹ chép lại sang kt_thu) + CÔNG NỢ KH / NCC (lịch đêm) → loại 'cong_no'.
//   Kéo đầy đủ hàng hoá (lịch đêm, hoặc {"day_du":["hang"]}) → so tồn kho app với Kiot TRƯỚC khi ghi đè → ghi kt_kiot_doi_chieu loại 'ton'.
//   Trang web gọi được (Cài đặt → Nhật ký kéo Kiot) bằng {"phien": ...} — hàm kt_quyen_keo kiểm phiên + quyền nhat_ky (sửa).
// Đơn vị quy đổi (14/10/2026): Kiot trả mỗi đơn vị phụ (thùng, tập...) thành 1 dòng hàng riêng có masterUnitId, tồn = tồn gốc ÷ quy đổi
//   → app từng cộng 2 lần vào giá trị tồn. Lưu dv_goc_id / quy_doi; báo cáo tồn chỉ cộng dòng đơn vị gốc (dv_goc_id null).
// Tồn kho giữa ngày (14/10/2026): Kiot không đổi "ngày sửa" hàng khi bán / nhập → lần kéo 3 tiếng lấy lại tồn từng mặt hàng
//   có trong hoá đơn / trả hàng / nhập hàng vừa kéo (kèm dòng đơn vị gốc). Chuyển kho / kiểm kho vẫn chờ lần kéo đầy đủ ban đêm.
// Cảnh báo (14/10/2026): cuối mỗi lần chạy gọi kt_canh_bao_kiot() → lỗi / lệch báo vào chuông app (kèm lịch kt-kiot-canh-bao mỗi giờ).
// Secrets (tiền tố KT_): KT_KIOT_CLIENT_ID, KT_KIOT_CLIENT_SECRET, KT_KIOT_RETAILER, KT_CRON_KEY. Monsieur Claude
const SB = Deno.env.get('SUPABASE_URL')!, SK = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const MOC = '2026-09-01', SO_NGAY = 10, NAM = '2026-01-01';
const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'content-type, apikey, authorization, x-kt-cron', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const MAI = () => new Date(Date.now() + 31 * 3600e3).toISOString().slice(0, 10);   // ngày mai giờ VN — Kiot cần đủ cặp từ / đến ngày
let tok = '';

// 31/10/2026: đứt mạng tới Kiot ("http2 error: connection error", ~2% lần chạy — 32 / 1.445 trong 15 ngày) làm fetch NÉM lỗi → trước đây
// dừng cả lần kéo (lần sau 15 phút tự kéo bù). Giờ mọi lệnh gọi Kiot thử lại tối đa 4 lần, cả lỗi mạng lẫn 429 / 5xx. — Monsieur Claude
// 22/11/2026: đêm 22/11 lúc 00:10–00:57 Kiot TREO các lệnh nặng (không trả, không lỗi) → fetch chờ mãi, Edge bị cắt 150 giây (504 IDLE_TIMEOUT),
// không ghi nhật ký (đối chiếu tháng cũ + công nợ, thu hoá đơn 1–3). Nay: mỗi lần gọi tự huỷ sau 20 giây rồi thử lại; tổng quá 125 giây
// thì DỪNG có lỗi rõ (ghi nhật ký + chuông) thay vì bị cắt câm. — Monsieur Claude
let batDauGoi = 0;
async function kf(url: string, init?: RequestInit): Promise<Response> {
  for (let lan = 0; ; lan++) {
    const con = batDauGoi ? 125e3 - (Date.now() - batDauGoi) : 125e3;
    if (con < 3e3) throw new Error('Kiot trả chậm — quá 125 giây, dừng để Edge không bị cắt (lần sau chạy lại)');
    try {
      const r = await fetch(url, { ...init, signal: AbortSignal.timeout(Math.min(20e3, con)) });
      if ((r.status !== 429 && r.status < 500) || lan === 3) return r;
    } catch (e) { if (lan === 3) throw e; }
    await new Promise(s => setTimeout(s, 1500 * (lan + 1)));
  }
}
async function kiotToken() {
  const r = await kf('https://id.kiotviet.vn/connect/token', { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ scopes: 'PublicApi.Access', grant_type: 'client_credentials',
      client_id: Deno.env.get('KT_KIOT_CLIENT_ID')!, client_secret: Deno.env.get('KT_KIOT_CLIENT_SECRET')! }) });
  if (!r.ok) throw new Error('Kiot token lỗi ' + r.status);
  return (await r.json()).access_token as string;
}
async function kiotHet(duong: string, tham: Record<string, string>) {
  const all: any[] = []; let off = 0, total = Infinity;
  while (off < total) {
    const qs = new URLSearchParams({ ...tham, pageSize: '100', currentItem: String(off) });
    const r = await kf(`https://public.kiotapi.com/${duong}?${qs}`, { headers: { Retailer: Deno.env.get('KT_KIOT_RETAILER')!, Authorization: 'Bearer ' + tok } });
    if (!r.ok) throw new Error(`Kiot ${duong} lỗi ${r.status}`);
    const j = await r.json(); total = j.total || 0; const d = j.data || [];
    all.push(...d); if (!d.length) break; off += d.length;
  }
  return all;
}
async function kiotMot(duong: string) {   // 1 bản ghi (vd products/{id}); 404 → null
  const r = await kf(`https://public.kiotapi.com/${duong}`, { headers: { Retailer: Deno.env.get('KT_KIOT_RETAILER')!, Authorization: 'Bearer ' + tok } });
  if (r.status === 404) return null;
  if (r.ok) return await r.json();
  throw new Error(`Kiot ${duong} lỗi ${r.status}`);
}
// 04/12/2026 (luồng tồn sổ thuế 2 HKD anh chốt): phát hành HĐĐT trên Kiot KHÔNG đổi modifiedDate (thử HD061072) → lệnh kéo phần sửa không thấy.
// Mỗi lượt: đọc HĐ 2 hộ (Chánh Tâm 1000000112, Hiền Thủy 1304441) theo ngày bán mới nhất — 3 ngày (02:00 VN: 45 ngày) — ghi trạng thái HĐĐT;
// rồi đọc từng HĐ đang "Đã chuyển" / đã phát hành chưa có số (tối đa 40) để lấy số + ngày phát hành. Chỉ GET. — Monsieur Claude
async function soatHddt() {
  const gioVN = new Date(Date.now() + 7 * 36e5), soNgay = gioVN.getUTCHours() === 2 && gioVN.getUTCMinutes() < 15 ? 45 : 3;
  const tu = new Date(gioVN.getTime() - soNgay * 864e5).toISOString().slice(0, 10), ds: any[] = [];
  for (const br of ['1000000112', '1304441']) {
    let off = 0;
    for (;;) {
      const qs = new URLSearchParams({ branchIds: br, orderBy: 'purchaseDate', orderDirection: 'Desc', pageSize: '100', currentItem: String(off) });
      const r = await kf(`https://public.kiotapi.com/invoices?${qs}`, { headers: { Retailer: Deno.env.get('KT_KIOT_RETAILER')!, Authorization: 'Bearer ' + tok } });
      if (!r.ok) throw new Error('Kiot invoices (HĐĐT) lỗi ' + r.status);
      const j = await r.json(), d = j.data || []; let het = !d.length;
      for (const x of d) { if (String(x.purchaseDate).slice(0, 10) < tu) { het = true; break; } ds.push({ id: x.id, e_tt: x.eInvoiceStatus ?? null }); }
      off += d.length; if (het || off >= (j.total || 0)) break;
    }
  }
  const g1 = await sb('rpc/kt_kiot_e_ghi', { p_ds: ds }, 'return=representation');
  const c = await sb('rpc/kt_kiot_e_can_so', { p_toi_da: 40 }, 'return=representation');
  const ids: number[] = c.ok ? await c.json() : [], ct: any[] = [];
  for (const id of ids) { const x = await kiotMot('invoices/' + id); if (x) ct.push({ id, e_tt: x.eInvoiceStatus ?? null, e_so: x.eInvoiceNumber ?? null, e_ngay: vn(x.eInvoicePublishedDate) }); }
  const g2 = ct.length ? await sb('rpc/kt_kiot_e_ghi', { p_ds: ct }, 'return=representation') : null;
  return { so_ngay: soNgay, doc: ds.length, doi: g1.ok ? await g1.json() : 'lỗi ' + g1.status, chi_tiet: ct.length, doi_so: g2 ? (g2.ok ? await g2.json() : 'lỗi ' + g2.status) : 0 };
}
// 09/11/2026 anh ("phiếu bị xoá ở Kiot trong T10 — phiếu nào"): phiếu app có mà Kiot không trả trong tháng → hỏi Kiot theo id.
// "không còn tồn tại" = ĐÃ XOÁ trên Kiot; còn trả về = đổi ngày / trạng thái (ghi ngày mới). Sổ quỹ không có API xem 1 phiếu → không rõ.
// Kiot API không cho biết AI xoá (chỉ có ở Lịch sử thao tác trên web Kiot). Tối đa 10 phiếu / nhóm / lần so.
async function kiemThua(ds: any[], duong: string | null, ngay: (x: any) => string) {
  const out: any[] = [];
  for (const r of ds.slice(0, 10)) {
    const id = r[0], ma = r[r.length - 1];
    if (!duong) { out.push({ ma, tt: 'khong_ro' }); continue; }
    try {
      const res = await kf(`https://public.kiotapi.com/${duong}/${id}`, { headers: { Retailer: Deno.env.get('KT_KIOT_RETAILER')!, Authorization: 'Bearer ' + tok } });
      const t = await res.text();
      if (res.ok) { const x = JSON.parse(t); out.push({ ma, tt: 'doi', ngay: String(ngay(x) || '').slice(0, 10), trang_thai: x.statusValue ?? x.status }); }
      else out.push({ ma, tt: res.status === 404 || /không còn tồn tại|not exist/i.test(t) ? 'xoa' : 'khong_ro' });
    } catch (_) { out.push({ ma, tt: 'khong_ro' }); }
  }
  return out;
}
const sbH = { apikey: SK, Authorization: 'Bearer ' + SK, 'Content-Type': 'application/json' };
const sb = (duong: string, body: unknown, prefer = 'return=minimal') => fetch(SB + '/rest/v1/' + duong, { method: 'POST', headers: { ...sbH, Prefer: prefer }, body: JSON.stringify(body) });
async function ghi(bang: string, rows0: any[]) {
  // Kiot có lúc trả 1 dòng ở 2 trang (dữ liệu đổi khi đang phân trang) → bỏ trùng theo id, giữ bản sau cùng
  const rows = [...new Map(rows0.map(r => [r.id, r])).values()];
  for (let i = 0; i < rows.length; i += 500) {
    const r = await sb(bang + '?on_conflict=id', rows.slice(i, i + 500), 'resolution=merge-duplicates,return=minimal');
    if (!r.ok) throw new Error(`Ghi ${bang} lỗi ${r.status} ${(await r.text()).slice(0, 200)}`);
  }
}
// 02/12/2026 (VIEC 445): phiếu trả có hoá đơn gốc chưa có trong app (bán trước 01/01/2026) hoặc trả nhanh không hoá đơn → hoa hồng không biết
// người bán, phiếu trả rơi mất. Hỏi Kiot: HĐ gốc → người bán / mã / khách của HĐ; không HĐ → người bán / khách trên phiếu trả. Tối đa 15 phiếu / lần,
// lỗi không làm hỏng lần kéo. Monsieur Claude
async function traGoc() {
  const r = await sb('rpc/kt_tra_can_goc', {}, 'return=representation'); if (!r.ok) return 'lỗi ' + r.status;
  const ds: any[] = await r.json(); let n = 0;
  for (const t of ds) {
    try {
      let nv = null, ma = null, kh = null;
      if (t.hoa_don_id) { const h = await kiotMot('invoices/' + t.hoa_don_id); if (h) { nv = h.soldByName ?? null; ma = h.code ?? null; kh = h.customerName ?? null; } }
      if (!nv) { const x = await kiotMot('returns/' + t.id); if (x) { nv = x.soldByName ?? null; kh = kh ?? x.customerName ?? null; } }
      await fetch(SB + '/rest/v1/kt_kiot_tra_hang?id=eq.' + t.id, { method: 'PATCH', headers: { ...sbH, Prefer: 'return=minimal' },
        body: JSON.stringify({ goc_ma: ma, goc_nv: nv, goc_khach: kh, goc_luc: new Date().toISOString() }) });
      n++;
    } catch (_) { /* lần sau thử lại */ }
  }
  return n;
}
// 14/10/2026: danh mục nhóm hàng (cha / con) + kênh bán — vài chục dòng, kéo đầy đủ
async function danhMuc() {
  const nhom = await kiotHet('categories', { hierachicalData: 'false' });
  await ghi('kt_kiot_nhom', nhom.map((c: any) => ({ id: c.categoryId, ten: c.categoryName, cha_id: c.parentId ?? null, sua_kiot: vn(c.modifiedDate ?? c.createdDate), keo_luc: new Date().toISOString() })));
  const r = await kf('https://public.kiotapi.com/salechannel', { headers: { Retailer: Deno.env.get('KT_KIOT_RETAILER')!, Authorization: 'Bearer ' + tok } });
  const kenh = r.ok ? ((await r.json()).data || []) : [];
  if (kenh.length) await ghi('kt_kiot_kenh', kenh.map((k: any) => ({ id: k.id, ten: k.name, keo_luc: new Date().toISOString() })));
  return { nhom: nhom.length, kenh: kenh.length };
}
async function mocSua(bang: string) {   // mốc Kiot sửa mới nhất đã có trong bảng (giờ VN, dạng Kiot nhận)
  const r = await fetch(`${SB}/rest/v1/${bang}?select=sua_kiot&sua_kiot=not.is.null&order=sua_kiot.desc&limit=1`, { headers: sbH });
  const j = await r.json(); if (!j.length) return null;
  return new Date(new Date(j[0].sua_kiot).getTime() + 7 * 3600e3 - 2 * 3600e3).toISOString().slice(0, 19);
}
const vn = (s: any) => s ? String(s).slice(0, 19) + '+07:00' : null;
const n0 = (x: any) => x == null ? null : Math.round(Number(x));

// Mỗi loại: đường Kiot · tham số · cách lọc khi kéo đầy đủ · cách đổi sang dòng bảng
const LOAI: Record<string, { bang: string, duong: string, tham: Record<string, string>, dayDu?: (tu: string, den: string) => Record<string, string>, moc?: (x: any, tu: string) => boolean, doi: (x: any) => any }> = {
  khach: { bang: 'kt_kiot_khach', duong: 'customers', tham: { includeTotal: 'true' },
    doi: x => ({ id: x.id, ma: x.code, ten: x.name, sdt: x.contactNumber ?? null, loai: x.type ?? null, chi_nhanh_id: x.branchId ?? null,
      cong_no: n0(x.debt), tong_mua: n0(x.totalInvoiced), tong_mua_tru_tra: n0(x.totalRevenue), tao_kiot: vn(x.createdDate), sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }) },
  ncc: { bang: 'kt_kiot_ncc', duong: 'suppliers', tham: {},
    doi: x => ({ id: x.id, ma: x.code, ten: x.name, sdt: x.contactNumber ?? null, dia_chi: x.address ?? null, hoat_dong: x.isActive ?? true, cong_no: n0(x.debt),   // 30/10: + địa chỉ (kế toán: sửa NCC trên Kiot app tự theo)
   
      tong_nhap: n0(x.totalInvoiced), tong_nhap_tru_tra: n0(x.totalInvoicedWithoutReturn), tao_kiot: vn(x.createdDate), sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }) },
  hang: { bang: 'kt_kiot_hang', duong: 'products', tham: { includeInventory: 'true' },
    doi: x => { const ton = (x.inventories || []).map((i: any) => ({ cn: i.branchName, ton: i.onHand, gia_von: n0(i.cost) }));
      return { id: x.id, ma: x.code, ten: x.fullName || x.name, nhom_id: x.categoryId ?? null, nhom: x.categoryName ?? null, don_vi: x.unit ?? null,
        dv_goc_id: x.masterUnitId ?? null, quy_doi: x.conversionValue ?? 1,
        gia_ban: n0(x.basePrice), hoat_dong: x.isActive ?? true, ton,
        anh: (Array.isArray(x.images) && x.images.length ? String(x.images[0]) : null),   // 17/11: ảnh đầu tiên của mã → PO tạo từ đơn khách đặt có ảnh sản phẩm
        tong_ton: ton.reduce((s: number, t: any) => s + (Number(t.ton) || 0), 0),
        gia_tri_ton: n0(ton.reduce((s: number, t: any) => s + (Number(t.ton) || 0) * (Number(t.gia_von) || 0), 0)),
        tao_kiot: vn(x.createdDate), sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }; } },
  hoa_don: { bang: 'kt_kiot_hoa_don', duong: 'invoices', tham: {}, dayDu: (tu, den) => ({ fromPurchaseDate: tu, toPurchaseDate: den }), moc: (x, tu) => String(x.purchaseDate) >= tu,
    doi: x => ({ id: x.id, ma: x.code, ngay: vn(x.purchaseDate), chi_nhanh: x.branchName ?? null, nv_ban: x.soldByName ?? null,
      khach_id: x.customerId ?? null, khach_ma: x.customerCode ?? null, khach_ten: x.customerName ?? null, ma_dat_hang: x.orderCode ?? null,
      tong: n0(x.total), da_tra: n0(x.totalPayment), trang_thai: x.status ?? null, trang_thai_ten: x.statusValue ?? null,
      // 14/10/2026 (kế toán): kênh bán · ghi chú đơn (sales ghi đơn vị vận chuyển / thu COD) · ô COD · đơn đặt hàng gốc
      kenh_id: x.saleChannelId ?? null, ghi_chu: x.description ?? null, cod: x.usingCod ?? null, dat_hang_id: x.orderId ?? null,
      e_tt: x.eInvoiceStatus ?? null,   // 04/12/2026: trạng thái hoá đơn điện tử (Chưa phát hành / Đã chuyển / Đã phát hành) — số / ngày HĐĐT ghi ở soatHddt
      chi_tiet: (x.invoiceDetails || []).map((d: any) => ({ sp: d.productId, ma: d.productCode, ten: d.productName, nhom: d.categoryName ?? null,
        sl: d.quantity, gia: n0(d.price), giam: n0(d.discount), tien: n0(d.subTotal), sl_tra: d.returnQuantity ?? 0 })),
      gia_von: null, sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }) },
  // 14/10/2026: ĐƠN ĐẶT HÀNG — "doanh thu đã đánh đơn" + "khách đã cọc chưa đi hàng" (Tổng quan)
  dat_hang: { bang: 'kt_kiot_dat_hang', duong: 'orders', tham: {}, dayDu: (tu, den) => ({ fromPurchaseDate: tu, toPurchaseDate: den }), moc: (x, tu) => String(x.purchaseDate) >= tu,
    doi: x => ({ id: x.id, ma: x.code, ngay: vn(x.purchaseDate), chi_nhanh: x.branchName ?? null, nv_ban: x.soldByName ?? null,
      khach_id: x.customerId ?? null, khach_ma: x.customerCode ?? null, khach_ten: x.customerName ?? null, tong: n0(x.total), da_tra: n0(x.totalPayment),
      trang_thai: x.status ?? null, trang_thai_ten: x.statusValue ?? null, kenh_id: x.SaleChannelId ?? x.saleChannelId ?? null, ghi_chu: x.description ?? null,
      cod: x.usingCod ?? null, so_mh: (x.orderDetails || []).length,
      // 26/11 kế toán: đơn Kiot giữ hàng có sẵn không phải đơn cần đặt NCC → lưu từng dòng hàng để app so tồn. Monsieur Claude
      chi_tiet: (x.orderDetails || []).map((d: any) => ({ ma: d.productCode, ten: d.productName, sl: d.quantity, gia: n0(d.price) })),
      sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }) },
  tra_hang: { bang: 'kt_kiot_tra_hang', duong: 'returns', tham: {}, dayDu: (tu, den) => ({ fromReturnDate: tu, toReturnDate: den }), moc: (x, tu) => String(x.returnDate) >= tu,
    doi: x => ({ id: x.id, ma: x.code, hoa_don_id: x.invoiceId ?? null, ngay: vn(x.returnDate), chi_nhanh: x.branchName ?? null,
      tong_tra: n0(x.returnTotal), phi_tra: n0(x.returnFee), da_tra: n0(x.totalPayment), trang_thai: x.status ?? null, trang_thai_ten: x.statusValue ?? null,
      chi_tiet: (x.returnDetails || []).map((d: any) => ({ sp: d.productId, ma: d.productCode, ten: d.productName, sl: d.quantity, gia: n0(d.price), tien: n0(d.subTotal) })),
      sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }) },
  nhap_hang: { bang: 'kt_kiot_nhap_hang', duong: 'purchaseorders', tham: {}, dayDu: (tu, den) => ({ fromPurchaseDate: tu, toPurchaseDate: den }), moc: (x, tu) => String(x.purchaseDate) >= tu,
    doi: x => ({ id: x.id, ma: x.code, ngay: vn(x.purchaseDate), chi_nhanh: x.branchName ?? null, ncc_id: x.supplierId ?? null, ncc_ma: x.supplierCode ?? null,
      ncc_ten: x.supplierName ?? null, tong: n0(x.total), da_tra: n0(x.totalPayment), giam_gia: n0(x.discount), trang_thai: x.status ?? null, mo_ta: x.description ?? null,
      chi_tiet: (x.purchaseOrderDetails || []).map((d: any) => ({ sp: d.productId, ma: d.productCode, ten: d.productName, sl: d.quantity, gia: n0(d.price), giam: n0(d.discount) })),
      sua_kiot: vn(x.modifiedDate ?? x.createdDate), keo_luc: new Date().toISOString() }) },
};

const doiSQ = (x: any) => ({ id: x.id, ma: x.code, ngay: vn(x.transDate), chi_nhanh: x.branch ?? null, la_thu: x.amount > 0,
  so_tien: Math.abs(Math.round(x.amount)), phuong_thuc: x.method ?? null, tai_khoan: x.accountId ? String(x.accountId) : null, doi_tac: x.partnerName ?? null,
  nhom: x.cashGroup ?? null, noi_dung: x.description ?? null, chung_tu_goc: x.origin ?? null, trang_thai: String(x.status), goc: x, keo_luc: new Date().toISOString() });
async function soQuy(khoang?: { tu: string, den: string, thu_tu: string }) {
  const vnNow = new Date(Date.now() + 7 * 3600e3);
  // endDate của Kiot KHÔNG gồm chính ngày đó → lấy tới ngày mai để có phiếu hôm nay
  const den = new Date(vnNow.getTime() + 864e5).toISOString().slice(0, 10), tuD = new Date(vnNow.getTime() - SO_NGAY * 864e5).toISOString().slice(0, 10);
  const tu = khoang ? khoang.tu : (tuD < MOC ? MOC : tuD);
  const cf = await kiotHet('cashflow', { startDate: tu, endDate: khoang ? khoang.den : den, includeAccount: 'true', includeBranch: 'true', includeUser: 'true' });
  await ghi('kt_kiot_so_quy', cf.map(doiSQ));
  const d = await sb('rpc/kt_dong_bo_kiot', { p_tu: khoang ? khoang.thu_tu : tu }, 'return=representation');
  // 20/11/2026: trước đây lỗi ở đây chỉ ghi chữ 'lỗi 400' trong kết quả, lượt kéo vẫn tính "thành công" → chuông không báo,
  // phiếu thu Kiot không vào app suốt ~25 tiếng (4A trùng khoá). Nay ghi rõ lỗi, cuối lượt ghi keo_kiot_loi để chuông báo. — Monsieur Claude
  return { tu, den: khoang ? khoang.den : den, so_phieu: cf.length, dong_bo: d.ok ? await d.json() : 'lỗi ' + d.status + ' ' + (await d.text()).slice(0, 300) };
}

// ── SO KHỚP VỚI KIOT ──────────────────────────────────────────────────────────
const rpcJ = async (fn: string, body: unknown) => { const r = await sb('rpc/' + fn, body, 'return=representation');
  if (!r.ok) throw new Error(`${fn} lỗi ${r.status} ${(await r.text()).slice(0, 200)}`); return await r.json(); };
const thangSau = (m: string) => { const d = new Date(m + '-01T00:00:00Z'); d.setUTCMonth(d.getUTCMonth() + 1); return d.toISOString().slice(0, 7); };
const cong = (o: any, cn: string, k: string, v: number) => { o[cn] = o[cn] || {}; o[cn][k] = (o[cn][k] || 0) + v; };

// 17/12/2026 (VIEC 501): phiếu sổ quỹ SỬA NGÀY / TÀI KHOẢN trên Kiot sau khi qua cửa sổ kéo (TT011684: 08/09 → 06/09) không ai bắt, vì trước đây
// chỉ so trạng thái + số tiền. Nay so thêm ngày, TK, phương thức, chi nhánh, nhóm. Trả [cột, app, Kiot] của từng chỗ khác. Monsieur Claude
// r = [id, trạng thái, tiền, là thu, chi nhánh, ngày, TK, phương thức, nhóm, mã]
const khacSQ = (x: any, r: any[]) => { const k = doiSQ(x);
  return ([['trang_thai', r[1], k.trang_thai], ['tien', Number(r[2]), k.so_tien], ['thu', !!r[3], k.la_thu], ['chi_nhanh', r[4], k.chi_nhanh], ['ngay', r[5], String(x.transDate).slice(0, 10)],
    ['tk', r[6], k.tai_khoan], ['phuong_thuc', r[7], k.phuong_thuc], ['nhom', r[8], k.nhom]] as any[]).filter(([, a, b]) => (a ?? '') !== (b ?? '')); };
// Chỉ soát sổ quỹ, KHÔNG ghi: {"soat_sq":{"thang":["2026-09"]}}
async function soatSoQuy(m: string) {
  const tu = m + '-01', den = thangSau(m) + '-01';
  const K = (await kiotHet('cashflow', { startDate: tu, endDate: den, includeAccount: 'true', includeBranch: 'true', includeUser: 'true' })).filter(x => { const d = String(x.transDate).slice(0, 10); return d >= tu && d < den; });
  const A: any[] = (await rpcJ('kt_kiot_dc_db2', { p_tu: tu, p_den: den })).sq || [], mA = new Map(A.map(r => [Number(r[0]), r])), mK = new Set(K.map(x => Number(x.id)));
  return { thang: m, kiot: K.length, app: A.length, thieu: K.filter(x => !mA.has(Number(x.id))).map(x => [x.code, String(x.transDate).slice(0, 10), x.amount]),
    thua: A.filter(r => !mK.has(Number(r[0]))).map(r => [r[r.length - 1], r[5], r[2]]),
    khac: K.filter(x => mA.has(Number(x.id))).map(x => ({ ma: x.code, tien: x.amount, khac: khacSQ(x, mA.get(Number(x.id))) })).filter(z => z.khac.length) };
}

// Tháng m ('YYYY-MM'): hoá đơn + trả hàng Kiot (kéo lại toàn bộ) so với bảng app. Chỉ số cùng cách tính báo cáo app:
//   hoá đơn Hoàn thành (trạng thái 1): tiền hàng (Σ dòng) − giảm giá hoá đơn = doanh thu; trả hàng trạng thái 1; doanh thu thuần = doanh thu − trả.
async function doiChieuThang(m: string, nguoi: string) {
  const tu = m + '-01', den = thangSau(m) + '-01', trong = (s: any) => { const x = String(s || '').slice(0, 10); return x >= tu && x < den; };
  const hdK = (await kiotHet('invoices', { fromPurchaseDate: tu, toPurchaseDate: den })).filter(x => trong(x.purchaseDate));
  const thK = (await kiotHet('returns', { fromReturnDate: tu, toReturnDate: den })).filter(x => trong(x.returnDate));
  const db = await rpcJ('kt_kiot_dc_db', { p_tu: tu, p_den: den });   // hd: [id, trạng thái, tổng, tiền hàng, chi nhánh, mã] · th: [id, trạng thái, tổng trả, chi nhánh, mã]
  const kiot: any = {}, app: any = {};
  for (const x of hdK) if (x.status === 1 || x.status === 3) {   // 16/10: như Kiot — Hoàn thành + Đang xử lý (đang giao)
    const th = (x.invoiceDetails || []).reduce((s: number, d: any) => s + Math.round(d.subTotal || 0), 0);
    cong(kiot, x.branchName, 'so_hd', 1); cong(kiot, x.branchName, 'tien_hang', th); cong(kiot, x.branchName, 'doanh_thu', Math.round(x.total)); }
  for (const x of thK) if (x.status === 1) { cong(kiot, x.branchName, 'so_tra', 1); cong(kiot, x.branchName, 'tra_hang', Math.round(x.returnTotal || 0)); }
  for (const [, tt, tong, th, cn] of (db.hd || [])) if (tt === 1 || tt === 3) { cong(app, cn, 'so_hd', 1); cong(app, cn, 'tien_hang', Number(th)); cong(app, cn, 'doanh_thu', Number(tong)); }
  for (const [, tt, tra, cn] of (db.th || [])) if ((tt ?? 1) === 1) { cong(app, cn, 'so_tra', 1); cong(app, cn, 'tra_hang', Number(tra)); }
  // so từng mã
  const soMa = (dsK: any[], dsA: any[], tienK: (x: any) => number) => {
    const mA = new Map(dsA.map((r: any) => [Number(r[0]), r])), mK = new Map(dsK.map(x => [Number(x.id), x]));
    const thieu = dsK.filter(x => !mA.has(Number(x.id))), thua = dsA.filter((r: any) => !mK.has(Number(r[0])));
    const lech = dsK.filter(x => { const r: any = mA.get(Number(x.id)); return r && (Number(r[1] ?? 1) !== x.status || Number(r[2]) !== tienK(x)); });
    return { thieu, thua, lech };
  };
  const h = soMa(hdK, db.hd || [], x => Math.round(x.total)), t = soMa(thK, db.th || [], x => Math.round(x.returnTotal || 0));
  const ma = (ds: any[]) => ds.slice(0, 50).map((x: any) => Array.isArray(x) ? x[x.length - 1] : x.code);
  // 14/10/2026 (anh: so khớp thêm sổ quỹ, phiếu nhập, đơn đặt, đếm số dòng): kéo lại cả tháng từ Kiot, so từng mã, tự ghi bù phần thiếu / lệch.
  // Chạy thử 14/10: sổ quỹ T9 thiếu 4 phiếu ghi lùi ngày + 1 phiếu huỷ muộn (lần kéo 15 phút chỉ lấy 10 ngày); phiếu nhập chưa từng sửa bị lọt.
  const sqK = (await kiotHet('cashflow', { startDate: tu, endDate: den, includeAccount: 'true', includeBranch: 'true', includeUser: 'true' })).filter(x => trong(x.transDate));
  const nhK = (await kiotHet('purchaseorders', { fromPurchaseDate: tu, toPurchaseDate: den })).filter(x => trong(x.purchaseDate));
  const dhK = (await kiotHet('orders', { fromPurchaseDate: tu, toPurchaseDate: den })).filter(x => trong(x.purchaseDate));
  const db2 = await rpcJ('kt_kiot_dc_db2', { p_tu: tu, p_den: den });   // sq: [id, trạng thái, tiền, là thu, chi nhánh, ngày, TK, phương thức, nhóm, mã] · nh / dh: [id, trạng thái, tổng, chi nhánh, mã]
  const s = soMa(sqK, db2.sq || [], x => Math.abs(Math.round(x.amount))), n = soMa(nhK, db2.nh || [], x => Math.round(x.total)), dd = soMa(dhK, db2.dh || [], x => Math.round(x.total));
  // 09/11 anh: đơn đặt bị xoá chỉ quan tâm khi khách đã cọc / trả — đơn không tiền (báo giá) ghi riêng thua_bo, không tính lệch, không báo
  let dhBo: any[] = [];
  if (dd.thua.length) { const coTien: string[] = await rpcJ('kt_kiot_dh_co_tien', { p_ma: dd.thua.map((r: any) => r[r.length - 1]) }) || [];
    dhBo = dd.thua.filter((r: any) => !coTien.includes(r[r.length - 1])); dd.thua = dd.thua.filter((r: any) => coTien.includes(r[r.length - 1])); }
  // 17/12: sổ quỹ so đủ ngày / TK / phương thức / chi nhánh / nhóm, ghi rõ chỗ đổi vào nhật ký so khớp
  const sqA = new Map((db2.sq || []).map((r: any) => [Number(r[0]), r])), sqDoi: any[] = [];
  s.lech = sqK.filter(x => { const r: any = sqA.get(Number(x.id)), k = r ? khacSQ(x, r) : []; if (k.length) sqDoi.push({ ma: x.code, khac: k }); return k.length > 0; });
  const sqTien = (ds: any[], thu: boolean) => ds.filter(x => String(x.status) === '0' && (x.amount > 0) === thu).reduce((t, x) => t + Math.abs(Math.round(x.amount)), 0);
  const sqTienA = (ds: any[], thu: boolean) => ds.filter((r: any) => String(r[1]) === '0' && !!r[3] === thu).reduce((t: number, r: any) => t + Number(r[2]), 0);
  const tong = (ds: any[], f: (x: any) => number) => ds.reduce((t, x) => t + f(x), 0);
  const suaS = [...s.thieu, ...s.lech], suaN = [...n.thieu, ...n.lech], suaD = [...dd.thieu, ...dd.lech];
  if (suaS.length) { await ghi('kt_kiot_so_quy', suaS.map(doiSQ)); await rpcJ('kt_dong_bo_kiot', { p_tu: tu }); }   // chép lại phiếu thu sang kt_thu (ghi đè theo mã, không trùng)
  if (suaN.length) await ghi('kt_kiot_nhap_hang', suaN.map(LOAI.nhap_hang.doi));
  if (suaD.length) await ghi('kt_kiot_dat_hang', suaD.map(LOAI.dat_hang.doi));
  const nhom = (x: any, dsA: any[], kiot: number, app: number) => ({ kiot: x.k, app: dsA.length, thieu: ma(x.thieu), thua: ma(x.thua), lech: ma(x.lech), tien_kiot: kiot, tien_app: app });
  const lech2 = s.thieu.length + s.thua.length + s.lech.length + n.thieu.length + n.thua.length + n.lech.length + dd.thieu.length + dd.thua.length + dd.lech.length;
  const sua2 = suaS.length + suaN.length + suaD.length;
  const them2 = {
    sq: { ...nhom({ ...s, k: sqK.length }, db2.sq || [], sqTien(sqK, true), sqTienA(db2.sq || [], true)), chi_kiot: sqTien(sqK, false), chi_app: sqTienA(db2.sq || [], false), ...(sqDoi.length ? { doi: sqDoi.slice(0, 50) } : {}) },
    nh: nhom({ ...n, k: nhK.length }, db2.nh || [], tong(nhK.filter(x => x.status === 3), x => Math.round(x.total)), tong((db2.nh || []).filter((r: any) => Number(r[1]) === 3), (r: any) => Number(r[2]))),
    dh: { ...nhom({ ...dd, k: dhK.length }, db2.dh || [], tong(dhK, x => Math.round(x.total)), tong(db2.dh || [], (r: any) => Number(r[2]))), ...(dhBo.length ? { thua_bo: ma(dhBo) } : {}) } };
  const so_lech = h.thieu.length + h.thua.length + h.lech.length + t.thieu.length + t.thua.length + t.lech.length + lech2;
  // tự ghi bù phiếu thiếu / lệch (đúng như lần kéo đầy đủ) — phiếu app thừa KHÔNG xoá, chỉ báo
  const suaH = [...h.thieu, ...h.lech], suaT = [...t.thieu, ...t.lech];
  if (suaH.length) await ghi('kt_kiot_hoa_don', suaH.map(LOAI.hoa_don.doi));
  if (suaT.length) await ghi('kt_kiot_tra_hang', suaT.map(LOAI.tra_hang.doi));
  if (suaH.length) await rpcJ('kt_tinh_gia_von', { p_tat_ca: false });
  const kt = async (ds: any[], duong: string | null, ngay: (x: any) => string) => ds.length ? { thua_kt: await kiemThua(ds, duong, ngay) } : {};
  Object.assign(them2.sq, await kt(s.thua, null, x => x.transDate));
  Object.assign(them2.nh, await kt(n.thua, 'purchaseorders', x => x.purchaseDate));
  Object.assign(them2.dh, await kt(dd.thua, 'orders', x => x.purchaseDate));
  const ket_qua = { tu, den, kiot, app, hd: { kiot: hdK.length, app: (db.hd || []).length, thieu: ma(h.thieu), thua: ma(h.thua), lech: ma(h.lech), ...(await kt(h.thua, 'invoices', x => x.purchaseDate)) },
    th: { kiot: thK.length, app: (db.th || []).length, thieu: ma(t.thieu), thua: ma(t.thua), lech: ma(t.lech), ...(await kt(t.thua, 'returns', x => x.returnDate)) }, ...them2 };
  // 10/11/2026 (app MKT báo "kế toán còn giữ mã Kiot đã xoá"): phiếu app thừa mà Kiot trả 404 (đã xoá — kể cả đơn báo giá không tiền)
  // → đánh dấu "Đã xoá trên Kiot" (đơn đặt = 4, hoá đơn = 2), giữ dòng; phiếu chỉ đổi ngày ('doi') không đụng. Monsieur Claude
  const daXoa = (o: any) => ((o && o.thua_kt) || []).filter((z: any) => z.tt === 'xoa').map((z: any) => String(z.ma));
  const boX = dhBo.length ? (await kiemThua(dhBo, 'orders', x => x.purchaseDate)).filter((z: any) => z.tt === 'xoa').map((z: any) => String(z.ma)) : [];
  const dhX = [...daXoa(them2.dh), ...boX], hdX = daXoa(ket_qua.hd);
  if (dhX.length) ket_qua.dh.da_danh_dau = await rpcJ('kt_kiot_danh_dau_xoa', { p_loai: 'dh', p_ma: dhX });
  if (hdX.length) (ket_qua.hd as any).da_danh_dau = await rpcJ('kt_kiot_danh_dau_xoa', { p_loai: 'hd', p_ma: hdX });
  await sb('kt_kiot_doi_chieu', { nguoi, loai: 'thang', thang: m, khop: so_lech === 0, so_lech, so_sua: suaH.length + suaT.length + sua2, ket_qua });
  return { thang: m, khop: so_lech === 0, so_lech, so_sua: suaH.length + suaT.length + sua2 };
}

// Công nợ (14/10/2026): kéo lại toàn bộ khách + NCC, so công nợ từng người với app — Kiot không đổi "ngày sửa" khách khi nợ đổi
//   nên lần kéo 15 phút có thể sót. Lệch / thiếu → ghi đè theo Kiot. Chỉ chạy ở lịch đêm (hoặc bấm "So lại" có cong_no).
async function doiChieuCongNo(nguoi: string) {
  const db = await rpcJ('kt_kiot_cn_db', {});   // kh / ncc: [id, công nợ, mã]
  const kq: any = {}; let so_lech = 0, so_sua = 0;
  for (const [k, duong, L] of [['kh', 'customers', LOAI.khach], ['ncc', 'suppliers', LOAI.ncc]] as const) {
    const dsK = await kiotHet(duong, L.tham), mA = new Map((db[k] || []).map((r: any) => [Number(r[0]), r]));
    const thieu = dsK.filter(x => !mA.has(Number(x.id))), lech = dsK.filter(x => { const r: any = mA.get(Number(x.id)); return r && Number(r[1]) !== (n0(x.debt) ?? 0); });
    const mK = new Set(dsK.map(x => Number(x.id))), thua = (db[k] || []).filter((r: any) => !mK.has(Number(r[0])));
    const sua = [...thieu, ...lech]; if (sua.length) await ghi(L.bang, sua.map(L.doi));
    kq[k] = { kiot: dsK.length, app: (db[k] || []).length, no_kiot: dsK.reduce((t, x) => t + (n0(x.debt) ?? 0), 0), no_app: (db[k] || []).reduce((t: number, r: any) => t + Number(r[1]), 0),
      thieu: thieu.slice(0, 50).map(x => x.code), thua: thua.slice(0, 50).map((r: any) => r[2]), lech: lech.slice(0, 50).map(x => ({ ma: x.code, kiot: n0(x.debt), app: Number((mA.get(Number(x.id)) as any)[1]) })) };
    so_lech += thieu.length + lech.length + thua.length; so_sua += sua.length;
  }
  const ngay = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 10);
  await sb('kt_kiot_doi_chieu', { nguoi, loai: 'cong_no', thang: ngay, khop: so_lech === 0, so_lech, so_sua, ket_qua: kq });
  return { so_lech, so_sua };
}

// Tồn kho: ds = toàn bộ hàng Kiot vừa kéo; so với bảng app TRƯỚC khi ghi đè. Giá trị tồn = Σ tồn > 0 × giá vốn, chỉ dòng đơn vị gốc.
async function doiChieuTon(ds: any[], nguoi: string) {
  const db: any[] = await rpcJ('kt_kiot_ton_db', {});   // [id, dv_goc_id, ton jsonb]
  const kiot: any = {}, app: any = {}, mK = new Map(ds.map(x => [Number(x.id), x]));
  for (const x of ds) if (!x.masterUnitId) for (const i of (x.inventories || [])) {
    const sl = Number(i.onHand) || 0, gt = sl * (Number(i.cost) || 0);
    if (sl > 0) { cong(kiot, i.branchName, 'sl', sl); cong(kiot, i.branchName, 'gt', gt); cong(kiot, i.branchName, 'so_ma', 1); } else if (sl < 0) cong(kiot, i.branchName, 'am', gt); }
  let dvPhu = 0; const lech: any[] = []; const coDB = new Set<number>();
  for (const [id, dvg, ton] of db) {
    coDB.add(Number(id)); const k = mK.get(Number(id)), phu = dvg != null || (k && k.masterUnitId);
    for (const t of (ton || [])) {
      const sl = Number(t.ton) || 0, gt = sl * (Number(t.gia_von) || 0);
      if (dvg == null) { if (sl > 0) { cong(app, t.cn, 'sl', sl); cong(app, t.cn, 'gt', gt); cong(app, t.cn, 'so_ma', 1); } else if (sl < 0) cong(app, t.cn, 'am', gt);
        if (phu && sl > 0) dvPhu += gt; }   // app đang cộng cả dòng đơn vị phụ (trước khi có cột dv_goc_id)
      if (k && !k.masterUnitId) { const i = (k.inventories || []).find((z: any) => z.branchName === t.cn);
        if (i && (Number(i.onHand) !== sl || Math.round(Number(i.cost) || 0) !== Math.round(Number(t.gia_von) || 0)))
          lech.push({ ma: k.code, cn: t.cn, app: sl, kiot: Number(i.onHand), gt: Math.round(Number(i.onHand) * (Number(i.cost) || 0) - gt) }); }
    }
  }
  const thieu = ds.filter(x => !coDB.has(Number(x.id))).length;
  for (const o of [kiot, app]) for (const cn in o) for (const k in o[cn]) o[cn][k] = Math.round(o[cn][k] * 1000) / 1000;
  lech.sort((a, b) => Math.abs(b.gt) - Math.abs(a.gt));
  const so_lech = lech.length + thieu, ngay = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 10);
  await sb('kt_kiot_doi_chieu', { nguoi, loai: 'ton', thang: ngay, khop: so_lech === 0 && Math.round(dvPhu) === 0, so_lech, so_sua: so_lech,
    ket_qua: { kiot, app, dv_phu: Math.round(dvPhu), thieu, lech: lech.slice(0, 50), so_dong_lech: lech.length } });
  return { so_lech, dv_phu: Math.round(dvPhu) };
}

// Lần kéo 3 tiếng: lấy lại tồn từng mặt hàng vừa có phát sinh (bán / trả / nhập) + dòng đơn vị gốc của nó
async function tonGiuaNgay(ids: Set<number>) {
  const ds: any[] = [], xong = new Set<number>(); let hang = [...ids].slice(0, 300);
  for (let vong = 0; vong < 2 && hang.length; vong++) {
    const goc = new Set<number>();
    for (let i = 0; i < hang.length; i += 5) {
      const lo = await Promise.all(hang.slice(i, i + 5).map(id => kiotMot('products/' + id)));
      for (const x of lo) if (x) { ds.push(x); xong.add(Number(x.id)); if (x.masterUnitId && !xong.has(Number(x.masterUnitId)) && !ids.has(Number(x.masterUnitId))) goc.add(Number(x.masterUnitId)); }
    }
    hang = [...goc];
  }
  if (ds.length) await ghi('kt_kiot_hang', ds.map(LOAI.hang.doi));
  return ds.length;
}

Deno.serve(async req => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
  const tra = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });
  const batDau = Date.now(); batDauGoi = batDau; let body: any = {};
  try { body = await req.json(); } catch (_) { /* cron gửi {} */ }
  let nguoi = 'Kiot (tự kéo)';
  if (req.headers.get('x-kt-cron') !== Deno.env.get('KT_CRON_KEY')) {
    // trang web bấm "Kéo ngay" / "So lại": kiểm phiên + quyền (Nhật ký, sửa)
    if (!body.phien) return tra({ loi: 'không có quyền' }, 401);
    const q = await sb('rpc/kt_quyen_keo', { p_phien: String(body.phien) }, 'return=representation');
    if (!q.ok) { const j = await q.json().catch(() => ({})); return tra({ loi: j.message || 'Không có quyền' }, 403); }
    nguoi = 'Bấm tay: ' + (await q.json());
  }
  const kq: any = {};
  try {
    tok = await kiotToken();
    if (body.doi_chieu) {   // so khớp theo tháng (mặc định tháng này + tháng trước)
      const nay = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 7), d = new Date(nay + '-01T00:00:00Z'); d.setUTCMonth(d.getUTCMonth() - 1);
      const ds: string[] = (body.doi_chieu.thang || (body.doi_chieu.chi_cu ? [] : [d.toISOString().slice(0, 7), nay])).filter((m: string) => /^\d{4}-\d{2}$/.test(m)).slice(0, 3);
      // 10/11/2026 (anh: "sửa lại cái đối chiếu Kiot"): lịch đêm soát thêm XOAY VÒNG 1 tháng cũ của năm (mỗi đêm 1 tháng, ~10 đêm hết vòng)
      // → số Kiot các tháng cũ trong log so khớp 3 bên luôn mới; phiếu Kiot sửa / huỷ / lập lùi ngày tháng cũ được bù. Monsieur Claude
      // 21/11/2026: 1 lượt (3 tháng + công nợ) đã 102–129 giây, sắp chạm 150 giây (Edge bị cắt 504, không ghi nhật ký — như lỗi kéo thu hoá đơn)
      // → lịch tách 2 lượt: {"doi_chieu":{"lich":"thang"}} = tháng này + tháng trước; {"doi_chieu":{"chi_cu":true,"cong_no":true}} = tháng cũ xoay vòng + công nợ.
      //   Body cũ của lịch ({"doi_chieu":{}}) vẫn chạy như trước. Quá 95 giây thì không mở tháng / công nợ tiếp (ghi lại phần bỏ). — Monsieur Claude
      const tuKeo = nguoi === 'Kiot (tự kéo)', tach = !!(body.doi_chieu.lich || body.doi_chieu.chi_cu);
      if (!body.doi_chieu.thang && tuKeo && (body.doi_chieu.chi_cu || !tach)) {
        const cu: string[] = []; for (let m = '2026-01'; m < (ds[0] || d.toISOString().slice(0, 7)); m = thangSau(m)) cu.push(m);
        if (cu.length) ds.unshift(cu[Math.floor(Date.now() / 864e5) % cu.length]);
      }
      kq.doi_chieu = []; const boLai: string[] = [];
      for (const m of ds) { if (Date.now() - batDau > 95e3) { boLai.push(m); continue; } kq.doi_chieu.push(await doiChieuThang(m, nguoi)); }
      if ((tuKeo && !tach) || body.doi_chieu.cong_no) { if (Date.now() - batDau > 95e3) boLai.push('công nợ'); else kq.cong_no = await doiChieuCongNo(nguoi); }
      if (boLai.length) kq.loi = 'Quá 95 giây, chưa so: ' + boLai.join(', ');
      kq.giay = Math.round((Date.now() - batDau) / 1000);
      await sb('kt_nhat_ky', { nguoi, bang: 'kt_kiot', hanh_dong: 'doi_chieu_kiot', du_lieu: kq });
      await sb('rpc/kt_canh_bao_kiot', {});   // có vấn đề → chuông app (supabase-schema-kt-kiot-canh-bao.sql)
      return tra(kq);
    }
    if (body.soat_sq) return tra({ soat_sq: await Promise.all((body.soat_sq.thang || []).map((m: string) => soatSoQuy(String(m)))) });
    if (body.thu_hd) {   // 02/11 anh: đối chiếu hoa hồng với sổ quỹ — Kiot không đổi "ngày sửa" hoá đơn khi phiếu thu đến sau, nên kéo lại theo tháng (lui = số tháng lùi từ tháng này)
      // 21/11/2026: lượt đêm 3–4 tháng / lần quá 150 giây (Kiot ban đêm chậm) → 504, không ghi nhật ký, bảng đứng từ 18/11 → Đối soát báo nhầm
      // "phiếu thu gắn thiếu" (TT012095 → HD060508). Nay: lịch 2 tháng / lượt; quá 95 giây thì không mở tháng mới (ghi lỗi tháng bỏ lại → chuông);
      // tu_dong = lượt ban ngày: chỉ kéo khi có phiếu thu cục mới (kt_thu_hd_can_keo trả các tháng cần kéo), không có → bỏ qua. — Monsieur Claude
      if (body.thu_hd.tu_dong) {
        const c = await sb('rpc/kt_thu_hd_can_keo', {}, 'return=representation');
        const lui = c.ok ? await c.json() : null;
        if (!Array.isArray(lui) || !lui.length) return tra({ thu_hd: { bo_qua: c.ok ? 'không có phiếu thu mới' : 'lỗi kiểm ' + c.status } });
        body.thu_hd.lui = lui;
      }
      const nay = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 7), thang: string[] = [];
      for (const l of (body.thu_hd.lui || [0])) { const t = new Date(nay + '-01T00:00:00Z'); t.setUTCMonth(t.getUTCMonth() - Number(l)); const m = t.toISOString().slice(0, 7); if (m >= '2026-01') thang.push(m); }
      kq.thu_hd = { thang, so_hd: 0 };
      // 05/11/2026: Kiot 504 lúc 00:48 (lượt đêm tháng 8–11) làm hỏng CẢ lượt → giờ từng tháng riêng: tháng lỗi để cuối thử lại 1 lần sau 20 giây,
      // vẫn lỗi mới báo (keo_kiot_loi, ghi rõ tháng nào); các tháng khác vẫn ghi. — Monsieur Claude
      const motThang = async (m: string) => {
        const s = new Date(m + '-01T00:00:00Z'); s.setUTCMonth(s.getUTCMonth() + 1);
        const ds = (await kiotHet('invoices', { fromPurchaseDate: m + '-01', toPurchaseDate: s.toISOString().slice(0, 10), includePayment: 'true' })).filter((x: any) => String(x.purchaseDate).slice(0, 7) === m);
        await ghi('kt_kiot_hd_thu', ds.map((x: any) => ({ id: x.id, ma: x.code, tong_thu: n0(x.totalPayment), keo_luc: new Date().toISOString(),
          ds: (x.payments || []).filter((p: any) => p.status === 0).map((p: any) => ({ ma: p.code, tien: n0(p.amount), ngay: String(p.transDate).slice(0, 10), tk: p.bankAccount ?? null, pt: p.method ?? null })) })));
        kq.thu_hd.so_hd += ds.length;
      };
      let hong: string[] = [];
      const boLai: string[] = [];
      for (const m of thang) { if (Date.now() - batDau > 95e3) { boLai.push(m); continue; } try { await motThang(m); } catch (_) { hong.push(m); } }
      if (hong.length && Date.now() - batDau < 80e3) { await new Promise(r => setTimeout(r, 20e3)); const lai = hong; hong = []; for (const m of lai) { try { await motThang(m); } catch (e) { hong.push(m); kq.thu_hd.loi = String(e); } } }
      if (boLai.length) { kq.thu_hd.bo_lai = boLai; hong.push(...boLai); kq.thu_hd.loi = (kq.thu_hd.loi ? kq.thu_hd.loi + ' · ' : '') + 'tháng ' + boLai.join(', ') + ' chưa kéo (quá 95 giây)'; }
      if (hong.length) kq.thu_hd.thang_loi = hong;
      if (kq.thu_hd.so_hd) { const d = await sb('rpc/kt_thu_hd_dong_bo_da_tra', {}, 'return=representation'); kq.thu_hd.sua_da_tra = d.ok ? await d.json() : 'lỗi ' + d.status; }   // 21/11: đã trả hoá đơn theo Kiot
      kq.giay = Math.round((Date.now() - batDau) / 1000);
      await sb('kt_nhat_ky', { nguoi, bang: 'kt_kiot', hanh_dong: hong.length ? 'keo_kiot_loi' : 'keo_thu_hd', du_lieu: hong.length ? { loi: 'Thu theo hoá đơn: tháng ' + hong.join(', ') + ' — ' + (kq.thu_hd.loi || ''), da_xong: kq } : kq });
      return tra(kq);
    }
    const dayDu: string[] = body.day_du || [];
    const chay: string[] = body.chi || (dayDu.length ? dayDu : ['so_quy', ...Object.keys(LOAI)]);
    const khoang = body.tu ? { tu: String(body.tu), den: String(body.den || MAI()), thu_tu: String(body.thu_tu || body.tu) } : undefined;
    const TU = khoang ? khoang.tu : MOC, DEN = khoang ? khoang.den : MAI();
    if (chay.includes('so_quy')) kq.so_quy = await soQuy(khoang);
    if (dayDu.includes('hang') || chay.includes('danh_muc')) kq.danh_muc = await danhMuc();
    const phatSinh = new Set<number>();
    for (const k of chay.filter(k => LOAI[k])) {
      const L = LOAI[k]; const moc = dayDu.includes(k) ? null : await mocSua(L.bang);
      const tham = { ...L.tham, ...(moc ? { lastModifiedFrom: moc } : (L.dayDu ? L.dayDu(TU, DEN) : {})) };
      let ds = await kiotHet(L.duong, tham);
      // 10/11/2026: kéo PHẦN SỬA (moc) lọc theo đầu năm 2026, không theo MOC 01/09 — trước đây HĐ / đơn ngày bán trước 01/09 mà Kiot
      // sửa / huỷ / lập lùi ngày bị bỏ qua (so với app MKT: thiếu HD060208 · HD060454 · HD060455, HD057206 · HD057426 vẫn "hoàn thành"). Monsieur Claude
      if (L.moc) ds = ds.filter(x => L.moc!(x, moc && !khoang ? NAM : TU));
      if (k === 'hang' && !moc && !body.tu) kq.so_ton = await doiChieuTon(ds, nguoi);   // kéo đầy đủ hàng → so tồn trước khi ghi đè
      await ghi(L.bang, ds.map(L.doi));
      kq[k] = { kieu: moc ? 'phan_sua' : 'day_du', so_dong: ds.length };
      if (moc && !body.tu) for (const x of ds) for (const d of (x.invoiceDetails || x.returnDetails || x.purchaseOrderDetails || [])) if (d.productId) phatSinh.add(Number(d.productId));
    }
    if (kq.tra_hang) { try { const g = await traGoc(); if (g) kq.tra_goc = g; } catch (_) { /* không chặn */ } }
    if (kq.hoa_don && !khoang) { try { kq.hddt = await soatHddt(); } catch (e) { kq.hddt = 'lỗi ' + String(e).slice(0, 200); } }   // 04/12: trạng thái HĐĐT 2 hộ
    // tồn giữa ngày: chỉ khi lần này không kéo đầy đủ hàng
    if (phatSinh.size && !(kq.hang && kq.hang.kieu === 'day_du')) kq.ton_cap_nhat = await tonGiuaNgay(phatSinh);
    if (kq.hoa_don || kq.hang) { const g = await sb('rpc/kt_tinh_gia_von', { p_tat_ca: false }, 'return=representation'); kq.gia_von = g.ok ? await g.json() : 'lỗi ' + g.status; }
    kq.giay = Math.round((Date.now() - batDau) / 1000);
    const loiCB = kq.so_quy && typeof kq.so_quy.dong_bo === 'string' ? 'Chép phiếu thu Kiot sang app lỗi: ' + kq.so_quy.dong_bo : '';
    await sb('kt_nhat_ky', { nguoi, bang: 'kt_kiot', hanh_dong: loiCB ? 'keo_kiot_loi' : 'keo_kiot', du_lieu: loiCB ? { loi: loiCB, da_xong: kq } : kq });
    await sb('rpc/kt_canh_bao_kiot', {});
    return tra(kq);
  } catch (e) {
    await sb('kt_nhat_ky', { nguoi, bang: 'kt_kiot', hanh_dong: 'keo_kiot_loi', du_lieu: { loi: String(e), da_xong: kq } });
    await sb('rpc/kt_canh_bao_kiot', {});
    return tra({ loi: String(e), da_xong: kq }, 500);
  }
});

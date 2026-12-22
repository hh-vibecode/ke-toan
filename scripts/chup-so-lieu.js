// CHỤP / SO MỐC SỐ LIỆU (08/12/2026, anh: "lưu số liệu trước rồi hãy làm ... còn biết đường đối chiếu, là có bị sửa sai hay không").
// Gọi đúng các hàm báo cáo mà trang gọi (bằng tài khoản TẠM, xoá ngay sau), lưu kết quả nguyên văn vào bảng kt_moc_so_lieu (CSDL, không lên GitHub).
//   Chụp:  Code.exe scripts/chup-so-lieu.js chup <nhan> [2026-09 2026-10 ...]     (mặc định T9 → tháng hiện tại)
//   So:    Code.exe scripts/chup-so-lieu.js so <nhan_cu> <nhan_moi> [loc_ten_ham]  → in từng con số lệch (đường dẫn, cũ, mới, chênh)
//   Đối chéo: Code.exe scripts/chup-so-lieu.js cheo <nhan>  → cùng chỉ số ở nhiều màn có ra cùng số không (luật LUAT bên dưới)
//   Danh sách mốc: Code.exe scripts/chup-so-lieu.js ds
// Quy trình: chụp NGAY TRƯỚC khi sửa → sửa → chụp lại → so. Tháng đang chạy (và tháng trước khi Kiot còn kéo bù) tự đổi theo dữ liệu mới:
// chụp 2 lần liền không sửa gì để biết phần "tự trôi", hoặc chỉ đọc các tháng đã đóng. Monsieur Claude
const R = __dirname + '/';
const { docKhoa } = require(R + 'khoa'), { sql } = require(R + 'sql'), { taoTam, xoaTam } = require(R + 'tk-tam');
const K = docKhoa(), SB = 'https://bcrpxfvvjsjpvbksqzls.supabase.co';
const H = { apikey: K.ANON_KEY, Authorization: 'Bearer ' + K.ANON_KEY, 'Content-Type': 'application/json' };
const cuoi = t => { const [y, m] = t.split('-').map(Number); return new Date(Date.UTC(y, m, 0)).toISOString().slice(0, 10); };
const truoc = t => { const [y, m] = t.split('-').map(Number); return m === 1 ? `${y - 1}-12` : `${y}-${String(m - 1).padStart(2, '0')}`; };
const thangNay = () => new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 7);

// Hàm theo kỳ: [tên lưu, tên hàm, tham số(t)] — t = 'YYYY-MM'. Thêm báo cáo mới thì thêm 1 dòng ở đây.
const KY = [
  ['kt_bc_pl2', 'kt_bc_pl2', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_pl', 'kt_bc_pl', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_pl_dinh_ky_thang', 'kt_pl_dinh_ky_thang', t => ({ p_tu: t, p_den: t })],
  ['kt_pl_dt_nhom', 'kt_pl_dt_nhom', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_tq_bo_sung', 'kt_tq_bo_sung', t => ({ p_tu: t + '-01', p_den: cuoi(t), p_tu0: truoc(t) + '-01', p_den0: cuoi(truoc(t)) })],
  ['kt_tq_don', 'kt_tq_don', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_dt_thang_cs', 'kt_dt_thang_cs', t => ({ p_thang: t })],
  ['kt_bc_ban_hang', 'kt_bc_ban_hang', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_hang', 'kt_bc_hang', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_khach', 'kt_bc_khach', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_ncc', 'kt_bc_ncc', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ...['cs', 'don', 'du_kien', 'ngan_sach', 'ton', 'vay'].map(l => ['kt_bc_qt:' + l, 'kt_bc_qt', t => ({ p_loai: l, p_tu: t + '-01', p_den: cuoi(t) })]),
  ['kt_chi_phi_ht', 'kt_chi_phi_ht', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_so_du_tk', 'kt_so_du_tk', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_dong_tien', 'kt_dong_tien', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_lctt', 'kt_bc_lctt', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bao_cao', 'kt_bao_cao', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_quy_cua_hang', 'kt_quy_cua_hang', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_thue', 'kt_bc_thue', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_dc_vc', 'kt_dc_vc', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_hoa_hong_quy', 'kt_bc_hoa_hong_quy', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_bc_hoa_hong_dl', 'sql:kt_bc_hoa_hong_dl', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],
  ['kt_vat_599', 'kt_vat_599', t => ({ p_tu: t + '-01', p_den: cuoi(t) })],   // 16/12 dòng Trừ VAT P&L (HĐ bị thay thế)
];
// Hàm không theo kỳ (số tại thời điểm chụp)
const MOT = [
  ['kt_cong_no_dt:kh', 'kt_cong_no_dt', { p_loai: 'kh' }],
  ['kt_cong_no_dt:ncc', 'kt_cong_no_dt', { p_loai: 'ncc' }],
  ['kt_ds_vay', 'kt_ds_vay', {}],
  ['kt_ds_tam_ung', 'kt_ds_tam_ung', {}],
  ['kt_so_vat:2026', 'kt_so_vat', { p_nam: 2026 }],
  ['kt_doi_soat', 'kt_doi_soat', {}],
  ['kt_thue_tru_ma:CTY', 'sqlt:kt_thue_tru_ma', { p_hkd: 'CTY' }],   // 16/12 trừ tồn kho sổ thuế công ty (hàm trả bảng → sqlt:)
];

async function goi(phien, fn, a) {
  const t0 = Date.now();
  if (fn.startsWith('sqlt:')) {   // hàm nội bộ trả BẢNG (vd kt_thue_tru_ma) — gom thành mảng jsonb, xếp theo cột đầu
    const ten = fn.slice(5), ds = Object.entries(a).map(([k, v]) => `${k} => '${v}'`).join(', ');
    const r = await sql(`select coalesce(jsonb_agg(to_jsonb(t) order by 1), '[]') as kq from ${ten}(${ds}) t`); return { ms: Date.now() - t0, kq: r[0].kq };
  }
  if (fn.startsWith('sql:')) {   // hàm nội bộ không nhận phiên (vd kt_bc_hoa_hong_dl) — gọi qua SQL quản trị
    const ten = fn.slice(4), ds = Object.entries(a).map(([k, v]) => `${k} => '${v}'`).join(', ');
    const r = await sql(`select ${ten}(${ds}) as kq`); return { ms: Date.now() - t0, kq: r[0].kq };
  }
  const r = await fetch(`${SB}/rest/v1/rpc/${fn}`, { method: 'POST', headers: H, body: JSON.stringify({ p_phien: phien, ...a }) });
  const t = await r.text(); const j = t ? JSON.parse(t) : null;
  if (!r.ok) throw new Error((j && j.message) || t.slice(0, 300));
  return { ms: Date.now() - t0, kq: j };
}
const q$ = s => { let tag = 'm'; while (s.includes('$' + tag + '$')) tag += 'x'; return `$${tag}$${s}$${tag}$`; };

async function chup(nhan, thang) {
  if (!/^[a-z0-9-]{3,60}$/.test(nhan)) throw new Error('nhãn chỉ gồm chữ thường, số, gạch ngang');
  const tk = await taoTam('tam-moc-so', 'admin', ['*'], 'THỬ HỆ THỐNG Chụp số liệu');
  let n = 0, loi = 0;
  try {
    await sql(`delete from kt_moc_so_lieu where nhan = '${nhan}'`);
    const viec = [...thang.flatMap(t => KY.map(([ten, fn, f]) => [ten, fn, f(t), t])), ...MOT.map(([ten, fn, a]) => [ten, fn, a, '-'])];
    for (let i = 0; i < viec.length; i += 8) {
      const lo = await Promise.all(viec.slice(i, i + 8).map(async ([ten, fn, a, ky]) => {
        try { const x = await goi(tk.phien, fn, a); return [ten, ky, a, x.kq, x.ms, null]; }
        catch (e) { loi++; return [ten, ky, a, null, null, e.message]; }
      }));
      await sql(`insert into kt_moc_so_lieu (nhan, ham, ky, tham_so, ket_qua, ms, loi) values ` + lo.map(([ten, ky, a, kq, ms, l]) =>
        `('${nhan}', '${ten}', '${ky}', ${q$(JSON.stringify(a))}::jsonb, ${kq === null ? 'null' : q$(JSON.stringify(kq)) + '::jsonb'}, ${ms ?? 'null'}, ${l ? q$(l) : 'null'})`).join(','));
      n += lo.length;
      lo.filter(x => x[5]).forEach(x => console.log('  LỖI', x[0], x[1], '—', x[5].slice(0, 160)));
    }
  } finally { await xoaTam('tam-moc-so'); }
  const c = await sql(`select pg_size_pretty(sum(pg_column_size(ket_qua))) dl from kt_moc_so_lieu where nhan='${nhan}'`);
  console.log(`Đã chụp "${nhan}": ${n} kết quả (${thang.join(', ')} + ${MOT.length} hàm không theo kỳ), ${loi} lỗi, dung lượng ${c[0].dl}`);
}

// Trải phẳng: mảng đối tượng → khoá theo các trường nhận diện (chữ + id / tháng / đơn vị / loại…), không theo thứ tự dòng
const KHOA = new Set(['id', 'dv', 'loai', 'loai_id', 'tai_khoan_id', 'tk', 'thang', 'ngay', 'cn', 'nhom', 'ten', 'ma', 'kenh', 'nhom_bc', 'nam', 'quy', 'ky', 'cs', 'don_vi_id', 'nguoi', 'nv', 'hkd', 'so', 'ma_hd']);
function phang(x, p, out) {
  if (x === null || x === undefined) return out;
  if (typeof x === 'number') { out[p] = x; return out; }
  if (typeof x === 'string') { if (/^-?\d+(\.\d+)?$/.test(x) && x.length < 20) out[p] = +x; return out; }
  if (Array.isArray(x)) {
    const dem = {};
    x.forEach((e, i) => {
      let k = i;
      if (e && typeof e === 'object' && !Array.isArray(e)) {
        const ks = Object.keys(e).filter(f => typeof e[f] === 'string' && !/^-?\d+(\.\d+)?$/.test(e[f]) || (KHOA.has(f) && e[f] !== null && typeof e[f] !== 'object')).sort();
        if (ks.length) k = ks.map(f => f + '=' + e[f]).join('|');
      }
      dem[k] = (dem[k] || 0) + 1; if (dem[k] > 1) k += '#' + dem[k];
      phang(e, p + '[' + k + ']', out);
    });
    return out;
  }
  if (typeof x === 'object') for (const [k, v] of Object.entries(x)) if (!KHOA.has(k) || typeof v === 'object') phang(v, p ? p + '.' + k : k, out);
  return out;
}

async function so(a, b, loc) {
  const lay = async nhan => {
    const r = await sql(`select ham, ky, ket_qua, ms, loi, luc from kt_moc_so_lieu where nhan='${nhan}'${loc ? ` and ham like '%${loc.replace(/'/g, '')}%'` : ''}`);
    if (!r.length) throw new Error('không có mốc ' + nhan); return Object.fromEntries(r.map(x => [x.ham + ' @' + x.ky, x]));
  };
  const A = await lay(a), B = await lay(b);
  let tongLech = 0, tucThoi = 0;
  for (const k of [...new Set([...Object.keys(A), ...Object.keys(B)])].sort()) {
    const x = A[k], y = B[k];
    if (!x || !y) { console.log(`■ ${k}: chỉ có ở ${x ? a : b}`); continue; }
    if (x.loi || y.loi) { console.log(`■ ${k}: lỗi — cũ: ${x.loi || 'không'} · mới: ${y.loi || 'không'}`); continue; }
    const p = phang(x.ket_qua, '', {}), q = phang(y.ket_qua, '', {});
    const lech = [];
    for (const d of new Set([...Object.keys(p), ...Object.keys(q)])) {
      const u = p[d], v = q[d];
      if (u === undefined || v === undefined) { if ((u || v) && Math.abs(u || v) >= 1) lech.push([d, u, v]); continue; }
      if (Math.abs(u - v) >= 1) lech.push([d, u, v]);
    }
    const toc = x.ms && y.ms ? ` · ${x.ms} → ${y.ms} ms` : '';
    const tt = lech.filter(([d]) => laTucThoi(k, d)).length;
    if (!lech.length) { console.log(`  ${k}: khớp ${Object.keys(p).length} số${toc}`); continue; }
    if (tt === lech.length) { tucThoi += tt; console.log(`  ${k}: khớp — chỉ ${tt} số tức thời đổi (tồn kho / công nợ / việc chờ lúc chụp)${toc}`); continue; }
    tongLech += lech.length - tt; tucThoi += tt;
    console.log(`■ ${k}: LỆCH ${lech.length - tt} / ${Object.keys(p).length} số${tt ? ` (+${tt} số tức thời)` : ''}${toc}`);
    lech.forEach(l => { if (laTucThoi(k, l[0])) l[0] += '  [tức thời]'; });
    lech.sort((m, n) => Math.abs((n[2] || 0) - (n[1] || 0)) - Math.abs((m[2] || 0) - (m[1] || 0))).slice(0, 25)
      .forEach(([d, u, v]) => console.log(`    ${d}: ${u === undefined ? '(không có)' : u.toLocaleString('vi')} → ${v === undefined ? '(không có)' : v.toLocaleString('vi')}${u !== undefined && v !== undefined ? '  (' + (v - u > 0 ? '+' : '') + (v - u).toLocaleString('vi') + ')' : ''}`));
    if (lech.length > 25) console.log(`    … còn ${lech.length - 25} số lệch nữa`);
  }
  console.log(`\nTổng: ${tongLech} con số lệch thật giữa "${a}" và "${b}" (không tính ${tucThoi} số tức thời)`);
}

// ĐỐI CHÉO: cùng 1 chỉ số ở nhiều hàm / màn phải ra cùng số (quy tắc "Số liệu liên kết"). Mỗi luật: [tên, (kq của 1 tháng) => [[nhãn, số], ...]].
// Thêm báo cáo mới dùng lại chỉ số cũ → thêm 1 luật ở đây.
const sum = (a, f) => (a || []).reduce((s, x) => s + (+f(x) || 0), 0);
const theoCN = (a, f) => Object.fromEntries(['Đồ Thờ Chánh Tâm', 'Đồ thờ Hiền Thủy', 'Tổng kho sỉ Shidai'].map(cn => [cn, sum((a || []).filter(x => String(x.cn).toLowerCase() === cn.toLowerCase()), f)]));
const LUAT = [
  ['Doanh thu gộp theo cơ sở', k => { const r = []; for (const [cn, v] of Object.entries(theoCN(k.kt_bc_pl2?.dt, x => x.dt))) r.push([cn, [['P&L', v], ['Bán hàng', theoCN(k.kt_bc_ban_hang?.theo_cn, x => x.dt)[cn]], ['Hiệu quả cơ sở', theoCN(k['kt_bc_qt:cs']?.dt, x => x.dt)[cn]], ['P&L theo nhóm khách', theoCN(k.kt_pl_dt_nhom, x => x.dt)[cn]]]]); return r; }],
  ['Trả hàng (tiền) theo cơ sở', k => Object.entries(theoCN(k.kt_bc_pl2?.tra, x => x.tra)).map(([cn, v]) => [cn, [['P&L', v], ['Bán hàng', theoCN(k.kt_bc_ban_hang?.theo_cn, x => x.tra)[cn]], ['Hiệu quả cơ sở', theoCN(k['kt_bc_qt:cs']?.tra, x => x.tra)[cn]]]])],
  ['Giá vốn hàng bán theo cơ sở', k => Object.entries(theoCN(k.kt_bc_pl2?.dt, x => x.gv)).map(([cn, v]) => [cn, [['P&L', v], ['Bán hàng', theoCN(k.kt_bc_ban_hang?.theo_cn, x => x.gv)[cn]], ['Hiệu quả cơ sở', theoCN(k['kt_bc_qt:cs']?.dt, x => x.gv)[cn]]]])],
  ['Giá vốn hàng bị trả theo cơ sở', k => Object.entries(theoCN(k.kt_bc_pl2?.tra, x => x.gv)).map(([cn, v]) => [cn, [['P&L', v], ['Bán hàng', theoCN(k.kt_bc_ban_hang?.theo_cn, x => x.gv_tra)[cn]], ['Hiệu quả cơ sở', theoCN(k['kt_bc_qt:cs']?.tra, x => x.gv)[cn]]]])],
  ['Doanh thu thuần (gộp − trả) theo cơ sở', k => { const d = theoCN(k.kt_bc_pl2?.dt, x => x.dt), t = theoCN(k.kt_bc_pl2?.tra, x => x.tra), w = k.kt_dt_thang_cs || {}; return Object.keys(d).map(cn => [cn, [['P&L', d[cn] - t[cn]], ['Phân chia lương (kt_dt_thang_cs)', +w[cn] || 0]]]); }],
  ['Tổng doanh thu / trả hàng', k => [['tổng', [['P&L cũ (kt_bc_pl)', sum(k.kt_bc_pl?.kiot, x => x.dt) - sum(k.kt_bc_pl?.kiot_tra, x => x.tra)], ['P&L', sum(k.kt_bc_pl2?.dt, x => x.dt) - sum(k.kt_bc_pl2?.tra, x => x.tra)], ['Bán hàng', (+k.kt_bc_ban_hang?.doanh_thu || 0) - (+k.kt_bc_ban_hang?.tra_hang || 0)]]]]],
  ['Số dư tiền cuối kỳ (tổng mọi TK)', k => [['tổng', [['Số dư TK', sum(k.kt_so_du_tk?.tai_khoan, x => x.cuoi_ky)], ['Tổng quan / báo cáo (kt_bao_cao)', +k.kt_bao_cao?.ton_cuoi_ky || 0], ['Dòng tiền (đầu + ròng)', (+k.kt_bc_lctt?.dau || 0) + sum(k.kt_bc_lctt?.rong, x => x.rong)]]]]],
  // 22/12 (VIEC 515): ô Dòng tiền ở Tổng quan phải bằng Sổ quỹ — trước đây sót tiền trả qua trung gian + phiếu không hạch toán
  ['Thu trong kỳ (tiền thật vào)', k => [['tổng', [['Số dư TK', sum(k.kt_so_du_tk?.tai_khoan, x => x.thu - x.vay_vao)], ['Tổng quan (kt_bao_cao)', +k.kt_bao_cao?.tien_vao || 0]]]]],
  ['Chi trong kỳ (tiền thật ra)', k => [['tổng', [['Số dư TK', sum(k.kt_so_du_tk?.tai_khoan, x => x.chi - x.vay_ra)], ['Tổng quan (kt_bao_cao)', +k.kt_bao_cao?.tien_ra || 0]]]]],
  ['Số dư tiền đầu kỳ (tổng mọi TK)', k => [['tổng', [['Số dư TK', sum(k.kt_so_du_tk?.tai_khoan, x => x.dau_ky)], ['Sổ quỹ (kt_dong_tien)', Object.values(k.kt_dong_tien?.dau_ky || {}).reduce((s, v) => s + (+v || 0), 0)], ['Dòng tiền (kt_bc_lctt)', +k.kt_bc_lctt?.dau || 0], ['kt_bao_cao', +k.kt_bao_cao?.ton_dau_ky || 0]]]]],
  ['Chi phí hạch toán (mọi loại)', k => [['tổng', [['Tổng quan (kt_chi_phi_ht)', sum(k.kt_chi_phi_ht?.chi_theo_loai, x => x.so_tien)], ['Ngân sách (thực)', sum(k['kt_bc_qt:ngan_sach']?.thuc, x => x.tien)], ['Hiệu quả cơ sở + không phân bổ', sum(k['kt_bc_qt:cs']?.cp, x => x.tien) + (+k['kt_bc_qt:cs']?.cp_khong_pb || 0)]]]]],
];
async function cheo(nhan) {
  const r = await sql(`select ham, ky, ket_qua from kt_moc_so_lieu where nhan='${nhan}' and ky<>'-'`);
  const K = {}; r.forEach(x => (K[x.ky] = K[x.ky] || {})[x.ham] = x.ket_qua);
  // số dư nối kỳ: cuối tháng này = đầu tháng sau
  const ky = Object.keys(K).sort(); let lech = 0, dat = 0;
  for (const t of ky) for (const [ten, f] of LUAT) for (const [dong, ds] of f(K[t])) {
    const v = ds.map(([n, s]) => [n, Math.round(+s || 0)]), ok = v.every(x => Math.abs(x[1] - v[0][1]) < 2);
    if (ok) { dat++; continue; } lech++;
    console.log(`✕ ${t} · ${ten} · ${dong}: ` + v.map(([n, s]) => `${n} ${s.toLocaleString('vi')}`).join(' | '));
  }
  for (let i = 1; i < ky.length; i++) {
    const a = sum(K[ky[i - 1]].kt_so_du_tk?.tai_khoan, x => x.cuoi_ky), b = sum(K[ky[i]].kt_so_du_tk?.tai_khoan, x => x.dau_ky);
    if (Math.abs(a - b) < 2) dat++; else { lech++; console.log(`✕ Số dư nối kỳ ${ky[i - 1]} → ${ky[i]}: cuối ${Math.round(a).toLocaleString('vi')} ≠ đầu ${Math.round(b).toLocaleString('vi')}`); }
  }
  console.log(`\nĐối chéo "${nhan}": ${dat} đạt · ${lech} lệch`);
}
// Hàm / trường chứa SỐ TỨC THỜI (tồn kho, công nợ, việc chờ xử lý TẠI LÚC CHỤP, không theo kỳ) → lệch giữa 2 lần chụp là bình thường
const TUC_THOI = [/^kt_bc_hang /, /^kt_bc_qt:ton /, /^kt_bc_khach /, /^kt_bc_ncc /, /^kt_bc_qt:du_kien /, /^kt_cong_no_dt/, /^kt_doi_soat /, /^kt_tq_bo_sung .*ton_cs/, /^kt_bao_cao .*(cong_no|top_no|no_tuoi|dem\.|phai_tra|kiot_keo_luc)/, /^kt_tq_don .*coc_cho/, /^kt_bc_qt:don .*cho\[/];
const laTucThoi = (k, d) => TUC_THOI.some(r => r.test(k.split(' @')[0] + ' ' + d));

(async () => {
  const [lenh, ...a] = process.argv.slice(2);
  if (lenh === 'chup') {
    const ds = a.slice(1).length ? a.slice(1) : (() => { const r = []; let t = '2026-09'; while (t <= thangNay()) { r.push(t); const [y, m] = t.split('-').map(Number); t = m === 12 ? `${y + 1}-01` : `${y}-${String(m + 1).padStart(2, '0')}`; } return r; })();
    await chup(a[0], ds);
  } else if (lenh === 'so') await so(a[0], a[1], a[2]);
  else if (lenh === 'cheo') await cheo(a[0]);
  else if (lenh === 'ds') console.log(await sql(`select nhan, min(luc) luc, count(*) so_kq, count(loi) loi, pg_size_pretty(sum(pg_column_size(ket_qua))) dl from kt_moc_so_lieu group by nhan order by 2 desc`));
  else console.log('Dùng: chup <nhan> [thang...] | so <nhan_cu> <nhan_moi> [loc] | ds');
})().catch(e => { console.error('LỖI:', e.message); process.exit(1); });

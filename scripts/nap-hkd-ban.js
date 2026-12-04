// Nạp báo cáo "TỔNG HỢP HÀNG HOÁ BÁN RA" (phần mềm HĐ máy tính tiền của 2 HKD → Xuất file tổng hợp hàng hoá) vào kt_hkd_ban.
// Dùng: Code.exe scripts/nap-hkd-ban.js <CT|HT> <file.xlsx> [ghi]   — không có "ghi" = chạy thử. Cùng cách đọc với nút nạp trên trang Kho sổ thuế 2 HKD.
// Kỳ lấy từ dòng "Kỳ báo cáo: Từ ngày dd/mm/yyyy Đến ngày dd/mm/yyyy"; bỏ dòng CK (chiết khấu). Kỳ trùng / chồng kỳ đã nạp → dừng. — Monsieur Claude 04/12/2026
const { docXlsx } = require('./doc-xlsx'); const { sql } = require('./sql');
const [HKD, TEP, GHI] = process.argv.slice(2);
const so = v => { const n = +String(v ?? '').replace(/[^\d.-]/g, ''); return isNaN(n) ? 0 : n; };
const d = s => { const m = /(\d{1,2})\/(\d{1,2})\/(\d{4})/.exec(s || ''); return m ? `${m[3]}-${m[2].padStart(2, '0')}-${m[1].padStart(2, '0')}` : null; };
(async () => {
  if (!['CT', 'HT'].includes(HKD) || !TEP) throw new Error('Dùng: nap-hkd-ban.js <CT|HT> <file.xlsx> [ghi]');
  const x = docXlsx(TEP), r = x.load(x.sheets[0]), ks = Object.keys(r).map(Number).sort((a, b) => a - b);
  const ky = ks.map(k => Object.values(r[k]).join(' ')).find(t => /Từ ngày/i.test(t)) || '';
  const [tu, den] = (ky.match(/\d{1,2}\/\d{1,2}\/\d{4}/g) || []).map(d);
  const hd = ks.find(k => Object.values(r[k]).some(v => /^Mã hàng$/i.test(String(v).trim())));
  if (!tu || !den || !hd) throw new Error('Không phải file tổng hợp hàng hoá (thiếu kỳ / dòng tiêu đề)');
  const cot = {}; Object.entries(r[hd]).forEach(([c, v]) => { const t = String(v).trim().toLowerCase(); if (t === 'mã hàng') cot.ma = c; else if (t === 'tên hàng') cot.ten = c; else if (t === 'đơn vị tính') cot.dvt = c; else if (t === 'tổng số lượng') cot.sl = c; else if (t === 'tổng thành tiền') cot.tien = c; });
  const dong = ks.filter(k => k > hd).map(k => r[k]).filter(v => v[cot.ten] || v[cot.ma]).map(v => ({ ma: String(v[cot.ma] || '').trim(), ten: v[cot.ten] || '', dvt: v[cot.dvt] || '', sl: so(v[cot.sl]), tien: so(v[cot.tien]) }))
    .filter(v => v.ma.toUpperCase() !== 'CK');
  console.log(`${HKD} ${tu} → ${den}: ${dong.length} dòng · có mã ${dong.filter(v => v.ma).length} · không mã ${dong.filter(v => !v.ma).length} · SL ${dong.reduce((s, v) => s + v.sl, 0)}`);
  const trung = await sql(`select tu, den from kt_hkd_ban where hkd = '${HKD}' and tu <= '${den}' and den >= '${tu}' group by 1, 2`);
  if (trung.length) throw new Error('Chồng kỳ đã nạp: ' + JSON.stringify(trung));
  if (GHI !== 'ghi') return console.log('CHẠY THỬ — thêm "ghi" để lưu');
  const J = '$kt$' + JSON.stringify(dong) + '$kt$', ten = require('path').basename(TEP).replace(/'/g, "''");
  await sql(`insert into kt_hkd_ban (hkd, tu, den, ma, ten, dvt, sl, tien, ten_file, nap_boi)
    select '${HKD}', '${tu}', '${den}', nullif(upper(trim(e->>'ma')), ''), e->>'ten', e->>'dvt', (e->>'sl')::numeric, (e->>'tien')::numeric, '${ten}', 'Hệ thống'
      from jsonb_array_elements(${J}::jsonb) e`);
  console.log('ĐÃ GHI');
})().catch(e => { console.error(e.message); process.exit(1); });

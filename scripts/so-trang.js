// SO TRANG TRƯỚC / SAU KHI SỬA GIAO DIỆN (08/12/2026, skill kt-kiem-thu): mở cùng trang bằng index.html bản đã commit (HEAD) và bản đang sửa,
// cùng kỳ, cùng TK tạm → so từng dòng chữ hiển thị (#page). In: dòng chỉ có ở bản cũ (bị bỏ) / chỉ ở bản mới (thêm / đổi), con số đổi được đánh dấu.
// Chạy: Code.exe scripts/so-trang.js <thang YYYY-MM> <trang1,trang2,...|tat_ca> [ref git, mặc định HEAD]. Chỉ đọc. Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn, execSync } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const [THANG, DS = 'tat_ca', REF = 'HEAD'] = process.argv.slice(2);
const TEN = 'tam-so-trang' + (process.env.KT_PHAN ? '-' + process.env.KT_PHAN : '');   // 28/12: chia nhóm trang chạy song song → đặt KT_PHAN=1,2,3 (mỗi phần 1 TK tạm riêng)
async function moTrang(html, phien, ds) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'sotrang-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, html.replace('<div id="app"></div>', `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(phien)});window.alert=()=>{};window.confirm=()=>false;</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1600,1000', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = {};
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : undefined; };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    await ev(`typeof chonKy==='function'&&chonKy('${THANG === 'nam' ? 'nam' : 'm:' + THANG}')`); await ngu(2500);
    const trang = ds === 'tat_ca' ? await ev(`Object.keys(PAGES).filter(k=>PAGES[k].nv&&coXem(k))`) : ds.split(',');
    for (const k of trang) {
      await ev(`go('${k}')`);
      for (let i = 0; i < 160; i++) { await ngu(500); const s = await ev(`(()=>{const p=document.querySelector('#page');return p?p.innerText.slice(0,200):''})()`); if (s && !/^\s*Đang (tải|tính)/.test(s)) break; }
      await ngu(1500);
      kq[k] = await ev(`(document.querySelector('#page')||{}).innerText||''`);
    }
  } finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  return kq;
}
(async () => {
  if (!/^(\d{4}-\d{2}|nam)$/.test(THANG || '')) { console.log('Dùng: so-trang.js <YYYY-MM|nam> <trang,...|tat_ca> [ref]'); return; }
  const cu = execSync(`git show ${REF}:index.html`, { cwd: path.join(__dirname, '..'), maxBuffer: 64 << 20 }).toString('utf8');
  const moi = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  const tk = await taoTam(TEN, 'admin', ['*'], 'THỬ HỆ THỐNG So trang');
  try {
    const [A, B] = [await moTrang(cu, tk.phien, DS), await moTrang(moi, tk.phien, DS)];   // lần lượt, không song song: 28/12 đã làm sập CSDL dùng chung
    let tong = 0;
    for (const k of Object.keys(B)) {
      const a = (A[k] || '').split('\n').map(s => s.trim()).filter(Boolean), b = (B[k] || '').split('\n').map(s => s.trim()).filter(Boolean);
      const sa = new Set(a), sb = new Set(b), bo = a.filter(x => !sb.has(x)), them = b.filter(x => !sa.has(x));
      if (!bo.length && !them.length) { console.log(`  ${k}: giống hệt (${b.length} dòng)` + (b.length < 4 ? " — " + b.join(" / ").slice(0, 200) : "")); continue; }
      tong++; console.log(`■ ${k}: bỏ ${bo.length} · thêm / đổi ${them.length} dòng (cũ ${a.length} → mới ${b.length})`);
      bo.slice(0, 15).forEach(x => console.log('   − ' + x.slice(0, 150))); them.slice(0, 15).forEach(x => console.log('   + ' + x.slice(0, 150)));
    }
    console.log(`\n${tong} trang khác bản ${REF} (kỳ ${THANG})`);
  } finally { await xoaTam(TEN); }
})();

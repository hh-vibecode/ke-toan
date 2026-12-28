// CHỤP MỌI TRANG MỘT LƯỢT ĐỂ SOÁT MẮT (28/12/2026): 1 Edge headless, nhiều tab chạy song song (~1 phút cả app), TK tạm, chặn mọi lệnh ghi. Monsieur Claude
// Chạy: Code.exe scripts/chup-moi-trang.js <thư mục ảnh> [trang,...|tat_ca] [YYYY-MM]   · KT_HTML=<file> chụp bản khác · KT_TAB=1 số tab (giờ làm giữ 1: CSDL dùng chung, 28/12 chạy song song đã làm sập) · KT_W=1600 bề rộng màn · KT_JS=<js chạy trong từng trang, in kết quả>
// Tên trang có thể kèm số tab con: "chi", "dong_tien@2" = bấm nút thứ 2 (từ 0) của .m-seg. Ảnh xem xong phải xoá.
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam'), tatTrinhDuyet = require('./tat-trinh-duyet');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const [OUT, DS = 'tat_ca', THANG = ''] = process.argv.slice(2), SO_TAB = +(process.env.KT_TAB || 1), TEN = 'tam-chup-' + process.pid;
const ngu = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const tk = await taoTam(TEN, 'admin', ['*'], 'THỬ HỆ THỐNG Chụp');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'chup-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, fs.readFileSync(process.env.KT_HTML || path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>', `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.__qa=[];
    window.addEventListener('error',e=>window.__qa.push(e.message));window.alert=m=>window.__qa.push('alert '+m);window.confirm=()=>false;
    window.__dang=0;const __f=window.fetch;window.fetch=(u,o)=>{const s=String(u),m=s.match(/rpc\\/(kt_[a-z0-9_]+)/);if(!/kt_(ds_khoa_ky|ds_luu_luong|thue_lap_nguon|po_gia_nhap)$/.test(m?m[0].slice(4):"")&&o&&o.method&&o.method!=="GET"&&(/rest\\/v1\\/(?!rpc)/.test(s)||(m&&/_(luu|xoa|gui|duyet|gan|chot|khoa|them|sua|tao|nhap|xu_ly|cap_nhat|doc_chuong|dang_xem|lap|tra_ho)(_|$)/.test(m[1]))))return Promise.reject(new Error('CHẶN GHI'));window.__dang++;return __f(u,o).finally(()=>window.__dang--)};</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1600,1000', 'about:blank'], { stdio: 'ignore' });
  const wss = [], bd = Date.now();
  try {
    for (let i = 0; i < 60; i++) { try { await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); break; } catch (e) { await ngu(200); } }
    const url = 'file:///' + tep.replace(/\\/g, '/') + '#cd_logic';
    const moTab = async () => {
      const t = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: 'PUT' })).json();
      const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r); wss.push(ws);
      let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
      const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
      const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : undefined; };
      await cdp('Page.enable'); await cdp('Emulation.setDeviceMetricsOverride', { width: +(process.env.KT_W || 1600), height: 1000, deviceScaleFactor: 1, mobile: false }); await cdp('Page.navigate', { url });
      // xong = không còn lệnh gọi máy chủ nào trong 700 ms và trang không ghi "Đang tải"
      const xong = async () => { let yen = 0; for (let i = 0; i < 150 && yen < 5; i++) { await ngu(140); yen = await ev(`!!document.querySelector('#page')&&!window.__dang&&!/^\\s*Đang (tải|tính)/.test(document.querySelector('#page').innerText.slice(0,200))`) ? yen + 1 : 0; } return yen >= 5; };
      await xong(); if (THANG) { await ev(`chonKy('m:${THANG}')`); await xong(); }
      return { cdp, ev, xong };
    };
    const t0 = await moTab();
    const ds = DS === 'tat_ca' ? await t0.ev(`Object.keys(PAGES).filter(k=>PAGES[k].nv&&coXem(k))`) : DS.split(',');
    const lam = async t => { let k; while ((k = ds.shift())) {
      const [p, tab] = k.split('@'); await t.ev(`window.__qa=[];go('${p}')`); let ok = await t.xong();
      if (tab) { await t.ev(`(()=>{const b=document.querySelectorAll('#page .m-seg button')[${tab}];b&&b.click()})()`); ok = await t.xong(); }
      const kq = process.env.KT_JS ? await t.ev(process.env.KT_JS) : '', loi = await t.ev('window.__qa.filter(x=>!/CHẶN GHI/.test(x))');
      const r = await t.cdp('Page.captureScreenshot', { format: 'jpeg', quality: 80 }); fs.writeFileSync(path.join(OUT, k + '.jpg'), Buffer.from(r.result.data, 'base64'));
      if (!ok || (loi && loi.length) || kq) console.log(k, ok ? '' : 'CHƯA TẢI XONG', loi && loi.length ? 'LỖI ' + JSON.stringify(loi) : '', kq ? (typeof kq === 'string' ? kq : JSON.stringify(kq)) : '');
    } };
    const tabs = [t0, ...await Promise.all(Array.from({ length: Math.min(SO_TAB, ds.length) - 1 }, moTab))];
    await Promise.all(tabs.map(lam)); console.log(`xong ${Math.round((Date.now() - bd) / 1000)} s`);
  } catch (e) { console.log('LỖI', e.message); }
  finally { wss.forEach(w => { try { w.close(); } catch (e) {} }); try { ed.kill(); } catch (e) {} tatTrinhDuyet(dir); await ngu(600);
    try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 400 }); } catch (e) { console.log('CHƯA XOÁ được hồ sơ tạm', dir); } await xoaTam(TEN); }
})();

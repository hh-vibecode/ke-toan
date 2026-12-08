// ĐO ĐỘ RỐI TỪNG TRANG (08/12/2026, anh: "rất nhiều cái thừa mứa chồng chéo trong giao diện" + kế toán: "làm đơn giản hoá nhất có thể").
// Edge headless, TK tạm, CHỈ ĐỌC: mở mọi trang trong menu ở kỳ tháng trước (tháng đã đóng), mỗi trang đo: thẻ số, nút, tab, bảng / cột / dòng,
// khối (m-card / card), đoạn chữ dài (chú thích > 90 ký tự), chữ trùng lặp (cùng câu ≥ 2 lần), chiều cao cuộn, số lệnh gọi máy chủ + thời gian.
// Ghi bảng ra màn hình (không ghi số tiền) — dùng cho đánh giá đơn giản hoá giao diện (skill kt-kiem-thu). Monsieur Claude
// Chạy: Code.exe scripts/qa-cau-truc.js [thang YYYY-MM]
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const THANG = process.argv[2] || (() => { const d = new Date(Date.now() + 7 * 3600e3); d.setUTCDate(1); d.setUTCMonth(d.getUTCMonth() - 1); return d.toISOString().slice(0, 7); })();
(async () => {
  const tk = await taoTam('tam-qa-ct', 'admin', ['*'], 'THỬ HỆ THỐNG Đo giao diện');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qact-')), tep = path.join(dir, 'app.html');
  let html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  html = html.replace('<div id="app"></div>', `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=()=>{};window.confirm=()=>false;window.__rpc=[];</script>`);
  html = html.replace('</body>', `<script>(()=>{const o=rpc;rpc=async(...a)=>{const t=performance.now();try{return await o(...a)}finally{window.__rpc.push([a[0],Math.round(performance.now()-t)])}}})();</script></body>`);
  fs.writeFileSync(tep, html);
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1600,1000', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : undefined; };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    await ev(`typeof chonKy==='function'&&chonKy('m:${THANG}')`); await ngu(3000);
    const trang = await ev(`Object.keys(PAGES).filter(k=>PAGES[k].nv&&coXem(k))`);
    for (const k of trang) {
      await ev(`window.__rpc=[]`); const t0 = Date.now();
      await ev(`go('${k}')`);
      for (let i = 0; i < 40; i++) { await ngu(500); const s = await ev(`(()=>{const p=document.querySelector('#page');return p?p.innerText.slice(0,200):''})()`); if (s && !/^\s*Đang (tải|tính)/.test(s)) break; }
      await ngu(1200);
      const d = await ev(`(()=>{const p=document.querySelector('#page');if(!p)return null;const v=e=>e.offsetParent!==null;
        const q=s=>[...p.querySelectorAll(s)].filter(v);
        const the=q('.m-kpis>*,.kpi-row>*,.kpi').length, nut=q('button,.m-btn,a.btn').length, tab=q('.m-seg button,.m-tab,.ncc-tab2,.tabs>*').length;
        const bang=q('table'), cot=bang.reduce((s,t)=>Math.max(s,(t.querySelector('thead tr:last-child')||t.querySelector('tr')||{children:[]}).children.length),0), dong=bang.reduce((s,t)=>s+t.querySelectorAll('tbody tr').length,0);
        const khoi=q('.m-card,.card').length;
        const la=[...p.querySelectorAll('div,p,span,small')].filter(e=>v(e)&&!e.querySelector('div,p,table')&&e.innerText&&e.innerText.trim().length>90&&!e.closest('table'));
        const dai=la.length;
        const tx={};[...p.querySelectorAll('h1,h2,h3,h4,.m-k,.badge,.tq-note,label,th')].filter(v).forEach(e=>{const t=e.innerText.trim().replace(/[0-9.,%-]+/g,'#');if(t.length>6)tx[t]=(tx[t]||0)+1});
        const lap=Object.entries(tx).filter(x=>x[1]>1).length;
        return {the,nut,tab,bang:bang.length,cot,dong,khoi,dai,lap,cao:Math.round(p.scrollHeight/1000*10)/10,vd:la.slice(0,2).map(e=>e.innerText.trim().slice(0,70))}})()`);
      const r = await ev(`window.__rpc`) || [];
      kq.push({ k, ten: await ev(`PAGES['${k}'].ten`), nv: await ev(`PAGES['${k}'].nv`), giay: ((Date.now() - t0) / 1000).toFixed(1), goi: r.length, ms: r.reduce((s, x) => s + x[1], 0), cham: r.filter(x => x[1] > 1500).map(x => x[0] + ' ' + x[1]), ...(d || {}) });
    }
  } catch (e) { console.log('LỖI MÁY ĐO:', e.message); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-ct'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  console.log(`Kỳ ${THANG} · ${kq.length} trang\nnghiệp vụ | trang | giây | lệnh gọi | thẻ số | nút | tab | khối | bảng | cột max | dòng | chữ dài | nhãn lặp | cao (nghìn px)`);
  for (const x of kq) console.log([x.nv, x.ten, x.giay, x.goi, x.the, x.nut, x.tab, x.khoi, x.bang, x.cot, x.dong, x.dai, x.lap, x.cao].join(' | ') + (x.cham && x.cham.length ? '  CHẬM: ' + x.cham.join(', ') : '') + (x.vd && x.vd.length ? '  ví dụ chữ dài: «' + x.vd.join('» «') + '»' : ''));
})();

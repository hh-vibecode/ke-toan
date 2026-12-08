// LIỆT KÊ CHỮ GIẢI THÍCH TRÊN GIAO DIỆN (08/12/2026, anh: "mấy cái text giải thích các thứ lược bỏ hết, tiêu đề / đầu mục gọn, đủ ý, dễ hiểu").
// Edge headless, TK tạm, CHỈ ĐỌC: mở mọi trang + từng tab (m-seg), gom các đoạn chữ hiển thị ≥ 30 ký tự KHÔNG nằm trong bảng / ô nhập / nút / danh sách chọn,
// và tiêu đề khối dài > 40 ký tự. In: trang · tab · lớp CSS · đoạn chữ. Dùng soát trước / sau khi gọn chữ (skill kt-kiem-thu). Monsieur Claude
// Chạy: Code.exe scripts/qa-chu-thich.js [YYYY-MM] > tệp
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const THANG = process.argv[2] || '2026-11';
(async () => {
  const tk = await taoTam('tam-qa-chu', 'admin', ['*'], 'THỬ HỆ THỐNG Soát chữ');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qachu-')), tep = path.join(dir, 'app.html');
  const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8')
    .replace('<div id="app"></div>', `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=()=>{};window.confirm=()=>false;</script>`);
  fs.writeFileSync(tep, html);
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1600,1000', 'about:blank'], { stdio: 'ignore' });
  let ws; const ra = new Map();
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : undefined; };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    await ev(`typeof chonKy==='function'&&chonKy('m:${THANG}')`); await ngu(2500);
    const cho_tai = async () => { for (let i = 0; i < 60; i++) { await ngu(500); const s = await ev(`(()=>{const p=document.querySelector('#page');return p?p.innerText.slice(0,200):''})()`); if (s && !/^\s*Đang (tải|tính)/.test(s)) break; } await ngu(1000); };
    const GOM = `(()=>{const p=document.querySelector('#page');if(!p)return [];const v=e=>e.offsetParent!==null;const out=[];
      const bo=e=>e.closest('table,select,button,input,textarea,option,.m-k,.sb,.m-seg,.m-tabs,.lsb,.m-flt');
      p.querySelectorAll('*').forEach(e=>{if(!v(e)||bo(e))return;const own=[...e.childNodes].filter(c=>c.nodeType===3).map(c=>c.textContent).join('').trim();
        const t=(e.innerText||'').trim().replace(/\\s+/g,' ');const leaf=![...e.children].some(c=>/^(DIV|P|TABLE|UL|SECTION)$/.test(c.tagName));
        if(!leaf||t.length<30)return; if(!own&&e.children.length>3)return;
        const tieuDe=/^H[1-6]$/.test(e.tagName)||/(^| )(sec|tq2-h|m-h|card-h|sk-h)( |$)/.test(e.className||'');
        if(tieuDe&&t.length<=40)return;
        out.push([(e.className||e.tagName).toString().slice(0,40),t.slice(0,220)])});return out})()`;
    const trang = await ev(`Object.keys(PAGES).filter(k=>PAGES[k].nv&&coXem(k))`);
    for (const k of trang) {
      await ev(`go('${k}')`); await cho_tai();
      const ghi = (tab, ds) => ds.forEach(([c, t]) => { const key = t; if (!ra.has(key)) ra.set(key, { k, tab, c, t, n: 0 }); ra.get(key).n++; });
      ghi('', await ev(GOM) || []);
      const so = await ev(`document.querySelectorAll('#page .m-seg button').length`) || 0;
      for (let i = 0; i < Math.min(so, 8); i++) {
        const ten = await ev(`(()=>{const b=document.querySelectorAll('#page .m-seg button')[${i}];if(!b)return '';b.click();return b.innerText.trim()})()`); await cho_tai();
        ghi(ten, await ev(GOM) || []);
      }
    }
  } catch (e) { console.log('LỖI MÁY QUÉT:', e.message); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-chu'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  const ds = [...ra.values()].sort((a, b) => a.k.localeCompare(b.k) || a.tab.localeCompare(b.tab));
  console.log(`${ds.length} đoạn chữ dài (kỳ ${THANG})`);
  ds.forEach(x => console.log(`${x.k}${x.tab ? ' › ' + x.tab : ''} | ${x.c} | ${x.t}`));
})();

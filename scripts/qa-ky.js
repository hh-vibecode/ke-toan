// SOÁT BỘ LỌC KỲ (08/12/2026, anh: "soát lại hết các phần có bộ lọc, chuẩn hết, đồng bộ với filter ngày dù tháng hay năm").
// Edge headless, TK tạm, CHỈ ĐỌC. Mỗi trang trong menu: chọn kỳ T10 → T11 → Năm ở ô kỳ trên cùng, ghi: nội dung trang có đổi theo kỳ không,
// trang có ô chọn ngày / tháng / kỳ RIÊNG không (input date, select tháng / quý / năm, nút "Mọi thời gian"), nhãn kỳ đang hiện.
// Chạy: Code.exe scripts/qa-ky.js [trang1,trang2] — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const tk = await taoTam('tam-qa-ky', 'admin', ['*'], 'THỬ HỆ THỐNG Soát kỳ');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qaky-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=()=>{};window.confirm=()=>false;</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1440,900', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : undefined; };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    const cho_tai = async () => { await ngu(300); for (let i = 0; i < 50; i++) { const s = await ev(`(()=>{const p=document.querySelector('#page');return p?p.innerText.slice(0,120):''})()`); if (s && !/^\s*Đang (tải|tính)/.test(s)) break; await ngu(400); }
      let h0 = ''; for (let i = 0; i < 10; i++) { await ngu(500); const h = await ev(`(document.querySelector('#page')||{}).innerText||''`); if (h === h0) break; h0 = h; } return h0; };
    const trang = process.argv[2] ? process.argv[2].split(',') : await ev(`Object.keys(PAGES).filter(k=>PAGES[k].nv&&coXem(k))`);
    const RIENG = `(()=>{const p=document.querySelector('#page');const v=e=>e.offsetParent!==null;const r=[];
      const d=[...p.querySelectorAll('input[type=date],input[type=month]')].filter(v);if(d.length)r.push(d.length+' ô ngày/tháng');
      [...p.querySelectorAll('select')].filter(v).forEach(s=>{const o=[...s.options].map(x=>x.text);if(o.some(t=>/^(Tháng|T)\\s?\\d{1,2}|\\d{4}-\\d{2}|Quý|Q[1-4]|Năm \\d{4}|Mọi thời gian|Tất cả kỳ/.test(t)))r.push('chọn kỳ riêng: '+o.slice(0,3).join(' / '))});
      [...p.querySelectorAll('button,.m-seg button,.badge')].filter(v).forEach(b=>{const t=b.innerText.trim();if(/^(Mọi thời gian|Tất cả thời gian|Kỳ đang chọn|Từ đầu)/.test(t))r.push('nút: '+t)});
      return [...new Set(r)]})()`;
    for (const k of trang) {
      await ev(`go('${k}')`); await ngu(500);
      await ev(`chonKy('m:2026-10')`); const a = await cho_tai(); const rieng = await ev(RIENG) || [];
      await ev(`chonKy('m:2026-11')`); const b = await cho_tai();
      await ev(`chonKy('nam')`); const c = await cho_tai();
      const so = t => (t.match(/\d{1,3}(\.\d{3})+/g) || []).join(',');
      const doi = so(a) !== so(b) ? 'ĐỔI theo tháng' : 'KHÔNG đổi theo tháng', doiN = so(b) !== so(c) ? 'đổi theo năm' : 'không đổi theo năm';
      kq.push([k, await ev(`PAGES['${k}'].ten`), doi + ' · ' + doiN, rieng.join(' | ')]);
    }
    await ev(`chonKy('m:2026-12')`);
  } catch (e) { kq.push(['MÁY ĐO', '', e.message, '']); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-ky'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(([k, t, d, r]) => console.log(`${k} | ${t} | ${d}${r ? ' | RIÊNG: ' + r : ''}`));
})();

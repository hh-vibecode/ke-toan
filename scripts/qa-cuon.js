// ĐO "BẬT VỀ ĐẦU TRANG" KHI LỌC / ĐỔI TAB / ĐỔI KỲ (08/12/2026, kế toán + anh: "nhảy màn hình khó chịu"). Edge headless, TK tạm, CHỈ ĐỌC.
// Mỗi trang trong menu: cuộn xuống giữa → (1) đổi ô chọn lọc đầu tiên rồi trả lại, (2) bấm tab thứ 2, (3) chọn lại kỳ → đo vị trí cuộn còn giữ không.
// Chạy: Code.exe scripts/qa-cuon.js [trang1,trang2] — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const tk = await taoTam('tam-qa-cuon', 'admin', ['*'], 'THỬ HỆ THỐNG Đo cuộn');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qacuon-')), tep = path.join(dir, 'app.html');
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
    await ev(`chonKy('m:2026-11')`); await ngu(3000);
    if (process.env.BAY) await ev("(()=>{window.__bay=[];let yy=0;const vet=()=>String(new Error().stack).slice(6,700);addEventListener('scroll',()=>{const y=scrollY;if(yy>100&&y<20)__bay.push('VE0 '+vet()+' h='+document.documentElement.scrollHeight);yy=y});const st=window.scrollTo;window.scrollTo=function(...a){if(a[1]===0)__bay.push('scrollTo0 '+vet());return st.apply(this,a)};const fo=HTMLElement.prototype.focus;HTMLElement.prototype.focus=function(o){if(!(o&&o.preventScroll))__bay.push('focus '+this.tagName+this.id);return fo.call(this,o)};return 1})()");
    const cho_tai = async () => { await ngu(300); for (let i = 0; i < 40; i++) { const s = await ev(`(()=>{const p=document.querySelector('#page');return p?p.innerText.slice(0,120):''})()`); if (s && !/^\s*Đang (tải|tính)/.test(s)) break; await ngu(400); }
      let h0 = -1; for (let i = 0; i < 12; i++) { await ngu(500); const h = await ev('document.documentElement.scrollHeight'); if (h === h0) break; h0 = h; } };   // chờ chiều cao trang đứng yên
    const trang = process.argv[2] ? process.argv[2].split(',') : await ev(`Object.keys(PAGES).filter(k=>PAGES[k].nv&&coXem(k))`);
    for (const k of trang) {
      await ev(`go('${k}')`); await cho_tai();
      const cao = await ev(`document.documentElement.scrollHeight-innerHeight`); if (cao < 400) { kq.push([k, 'trang ngắn, bỏ qua']); continue; }
      const thu = async (ten, lam) => {
        const y0 = Math.round(cao * 0.6); await ev(`window.scrollTo(0,${y0})`); await ngu(200);
        const ok = await ev(lam); if (!ok) return null; await cho_tai();
        const [y1, max] = await ev(`[Math.round(window.scrollY), document.documentElement.scrollHeight - innerHeight]`); const dich = Math.min(y0, Math.max(0, max)); return `${ten} ${Math.abs(y1 - dich) <= 40 ? 'giữ' + (dich < y0 - 40 ? ' (trang mới ngắn hơn)' : '') : 'NHẢY ' + y0 + '→' + y1}`;
      };
      const r = [];
      r.push(await thu('lọc', `(()=>{const s=[...document.querySelectorAll('#page select')].find(x=>x.offsetParent&&x.options.length>1&&x.getAttribute('onchange'));if(!s)return false;const v=s.value;s.selectedIndex=(s.selectedIndex+1)%s.options.length;s.dispatchEvent(new Event('change',{bubbles:true}));window.__tra=()=>{const t=[...document.querySelectorAll('#page select')].find(x=>x.getAttribute('onchange')===s.getAttribute('onchange'));if(t){t.value=v;t.dispatchEvent(new Event('change',{bubbles:true}))}};return true})()`));
      if (r[r.length - 1]) { await ev(`window.__tra&&window.__tra()`); await cho_tai(); }
      r.push(await thu('tab', `(()=>{const b=[...document.querySelectorAll('#page .m-seg button,#page .m-tab')].filter(x=>x.offsetParent&&!x.classList.contains('on'))[0];if(!b)return false;b.click();return true})()`));
      r.push(await thu('kỳ', `(chonKy('m:2026-11'),true)`));
      kq.push([k, r.filter(Boolean).join(' · ') || 'không có lọc / tab']); if (process.env.BAY) console.log(k, JSON.stringify(await ev('window.__bay.splice(0)')).slice(0, 1500));
    }
  } catch (e) { kq.push(['MÁY ĐO', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-cuon'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  const xau = kq.filter(x => /NHẢY/.test(x[1]));
  kq.forEach(([a, b]) => console.log((/NHẢY/.test(b) ? '✕ ' : '  ') + a + ': ' + b));
  console.log(`\n${xau.length} / ${kq.length} trang còn nhảy`);
})();

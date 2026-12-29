// Thử app trên ĐIỆN THOẠI GIẢ (29/12/2026): máy chủ http trên máy + Edge ẩn giả đủ 3 thứ (cỡ màn, cảm ứng, tên trình duyệt), TK tạm, chặn mọi lệnh ghi. Monsieur Claude
// o.kho = file JSON dữ liệu đã ghi (d.ghiKho(file) ở lần chạy thật) → chạy lại không gọi máy chủ. File chứa số liệu thật: để Temp, xong việc xoá, KHÔNG commit.
// Dùng trong script khác: const {moDT}=require('./chup-dt'); const d=await moDT({may:'iphone'|'android'|'pc',w,h,tk:true|false,toi:true|false,hash:'#chi'}); d.ev(js) d.chup(file) d.cdp() d.loi() d.dong()
const fs = require('fs'), os = require('os'), path = require('path'), http = require('http'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam'), tat = require('./tat-trinh-duyet');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', GOC = path.join(__dirname, '..');
const UA = { iphone: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
  android: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36' };
const ngu = ms => new Promise(r => setTimeout(r, ms));
const KIEU = { html: 'text/html; charset=utf-8', js: 'text/javascript', json: 'application/json', png: 'image/png', svg: 'image/svg+xml', txt: 'text/plain' };
async function moDT(o = {}) {
  const may = o.may || 'iphone', w = o.w || (may === 'pc' ? 1440 : 390), h = o.h || (may === 'pc' ? 900 : 844), ten = o.ten || 'tam-dt';
  const tk = o.tk === false || o.kho ? null : await taoTam(ten, o.vi_tri || 'admin', o.quyen || ['*'], 'THỬ Điện thoại');
  const chan = `(()=>{if(window.__loi)return;window.__loi=[];window.__ghi=[];addEventListener('error',e=>__loi.push(e.message));addEventListener('unhandledrejection',e=>__loi.push('hứa: '+(e.reason&&e.reason.message)));window.alert=m=>__loi.push('alert '+m);window.confirm=()=>true;
    const __f=window.fetch;window.fetch=(u,p)=>{const s=String(u&&u.url||u),m=s.match(/rpc\\/(kt_[a-z0-9_]+)/);if(p&&p.method&&p.method!=='GET'&&(/rest\\/v1\\/(?!rpc)/.test(s)||(m&&m[1]!=='kt_dang_nhap'&&/_(luu|xoa|gui|duyet|gan|chot|khoa|them|sua|tao|nhap|xu_ly|cap_nhat|lap|tra_ho|doi_tt|xac_nhan)(_|$)/.test(m[1])))){__ghi.push(m?m[1]:s);return Promise.reject(new Error('CHẶN GHI '+(m?m[1]:'')))}
      const k=m&&m[1]+'|'+String(p&&p.body||'').replace(/"p_phien":"[^"]*",?/,'');
      if(window.__kho){if(!m)return /supabase/.test(s)?Promise.reject(new Error('bản ghi: không có')):__f(u,p);const c=__kho[k]||__kho[Object.keys(__kho).reverse().find(x=>x.startsWith(m[1]+'|'))];return Promise.resolve(c?new Response(c[1],{status:c[0],headers:{'content-type':'application/json'}}):new Response('null',{status:200}))}
      const r=__f(u,p);if(m){window.__ghiKho=window.__ghiKho||{};r.then(async x=>{const c=x.clone();__ghiKho[k]=[x.status,await c.text()]}).catch(()=>{})}return r};})();`;
  const sv = http.createServer((q, r) => { let u = decodeURIComponent(q.url.split('?')[0]); if (u.endsWith('/')) u += 'index.html'; u = u.replace(/^\/ke-toan/, '');
    const f = path.join(GOC, u); if (!/^[\w.-]+$/.test(path.basename(f)) || /local/.test(f) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); }
    r.writeHead(200, { 'content-type': KIEU[f.split('.').pop()] || 'application/octet-stream', 'cache-control': 'no-store' });
    r.end(u === '/index.html' && o.html ? fs.readFileSync(o.html) : fs.readFileSync(f)); });
  await new Promise(r => sv.listen(0, '127.0.0.1', r)); const goc = `http://localhost:${sv.address().port}/ke-toan/`;
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'chup-dt-')), port = 9800 + Math.floor(Math.random() * 900);
  const p = spawn(EDGE, ['--headless=new', '--disable-gpu', '--hide-scrollbars', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, 'about:blank'], { stdio: 'ignore' });
  let l; for (let i = 0; i < 50; i++) { try { l = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (l.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
  const ws = new WebSocket(l.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
  const cdp = (method, params = {}) => new Promise((r, x) => { const id = ++n, g = setTimeout(() => { cho.delete(id); x(new Error('quá 20 giây: ' + method + ' ' + String(params.expression || '').slice(0, 80))); }, 20000); cho.set(id, v => { clearTimeout(g); r(v); }); ws.send(JSON.stringify({ id, method, params })); });
  const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true, userGesture: true }); if (r.result.exceptionDetails) return 'LỖI JS: ' + (r.result.exceptionDetails.exception || {}).description; return r.result.result.value; };
  await cdp('Page.enable'); await cdp('Runtime.enable'); await cdp('Network.enable');
  const co = async (W, H) => { await cdp('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: may === 'pc' ? 1 : 2, mobile: may !== 'pc' }); };
  await co(w, h);
  if (may !== 'pc') { await cdp('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 }); await cdp('Emulation.setUserAgentOverride', { userAgent: UA[may] || may }); }
  if (o.toi) await cdp('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'dark' }] });
  const s1 = await cdp('Page.addScriptToEvaluateOnNewDocument', { source: (o.kho ? 'window.__kho=' + fs.readFileSync(o.kho, 'utf8') + ';if(!localStorage.getItem("kt_phien"))localStorage.setItem("kt_phien","ban-ghi");' : '') + chan + (tk ? `if(!localStorage.getItem('kt_phien')&&!localStorage.getItem('__da'))localStorage.setItem('kt_phien',${JSON.stringify(tk.phien)}),localStorage.setItem('__da','1');` : '') });
  const mo = async (hash = '', q = '') => { await cdp('Page.navigate', { url: goc + q + hash }); };
  const doi = async (js, ms = 25000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await ev(js) === true) return true; await ngu(250); } return false; };
  await mo(o.hash || '');
  const cong = sv.address().port;
  return { tk, goc, tatMang: () => new Promise(r => { sv.close(r); sv.closeAllConnections(); }), batMang: () => new Promise(r => sv.listen(cong, '127.0.0.1', r)), ev, cdp, co, mo, doi, ngu, loi: () => ev('__loi'),
    chup: async (f, full) => { const r = await cdp('Page.captureScreenshot', { format: 'png', ...(full ? { captureBeyondViewport: true, clip: { x: 0, y: 0, width: w, height: Math.min(4000, await ev('document.documentElement.scrollHeight')), scale: 1 } } : {}) }); fs.writeFileSync(f, Buffer.from(r.result.data, 'base64')); },
    tran: () => ev(`(()=>{const w=innerWidth,d=document.documentElement;return {sw:d.scrollWidth,w,ai:d.scrollWidth<=w?[]:[...document.querySelectorAll('body *')].filter(e=>{const r=e.getBoundingClientRect();return r.width&&r.right>w+1&&!e.closest('.scroll')}).slice(0,8).map(e=>e.tagName+'.'+String(e.className).slice(0,40)+' '+Math.round(e.getBoundingClientRect().right))}})()`),
    ghiKho: async f => fs.writeFileSync(f, JSON.stringify(await ev('window.__ghiKho||{}'))),
    dong: async () => { try { ws.close(); } catch (e) {} p.kill(); sv.close(); sv.closeAllConnections && sv.closeAllConnections(); tat(dir); await ngu(900); try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 6, retryDelay: 400 }); } catch (e) { console.log('CHƯA XOÁ', dir); } if (tk) await xoaTam(ten); } };
}
module.exports = { moDT, ngu };

// KIỂM P&L — BẤM DÒNG DOANH THU / GIÁ VỐN / LỢI NHUẬN GỘP (21/12/2026). Chrome headless + TK tạm, chỉ ĐỌC dữ liệu thật (không ghi gì).
// Kiểm: mọi dòng doanh thu (theo kênh, trả hàng, VAT, T1–T8 file), Tổng doanh thu ròng + từng cơ sở, Giá vốn + từng cơ sở, Lợi nhuận gộp:
//  1. cả năm: số trong cửa sổ = số cột Tổng của dòng · 2. bấm ô 1 tháng = số ô · 3. kỳ 1 tháng · 4. lọc 1 cơ sở · 5. tab So sánh cơ sở bấm ô cơ sở
//  6. bấm dòng thật trên bảng mở đúng cửa sổ · 7. bấm hoá đơn → Xem nhanh → Quay lại về cửa sổ P&L · 8. tốc độ · 9. không lỗi JS. Ảnh soát giao diện ở QA_ANH.
// Chạy: node scripts/qa-pl-dt.js — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const ANH = process.env.QA_ANH || path.join(os.tmpdir(), 'qa-pl-dt');
(async () => {
  const tk = await taoTam('tam-qa-pldt', 'admin', ['*'], 'THỬ HỆ THỐNG P&L doanh thu');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qapldt-')), tep = path.join(dir, 'app.html');
  fs.mkdirSync(ANH, { recursive: true });
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=m=>{(window._qaAlert=window._qaAlert||[]).push(m)};window.addEventListener('error',e=>{(window._qaLoi=window._qaLoi||[]).push(e.message)})</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1500,950', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  const ok = (ten, dung, ct) => { kq.push([dung ? 'ĐẠT' : 'LỖI', ten, ct === undefined ? '' : JSON.stringify(ct).slice(0, 900)]); };
  try {
    let list; for (let i = 0; i < 100; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : (r.result && r.result.exceptionDetails ? { loi: r.result.exceptionDetails.exception && r.result.exceptionDetails.exception.description } : null); };
    const chup = async ten => { const r = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(path.join(ANH, ten), Buffer.from(r.result.data, 'base64')); };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#pl' }); await ngu(7000);
    // hàm phụ trong trang: bắt rows của bcBang; đọc số thẻ của cửa sổ; so từng dòng
    await ev(`(()=>{const g=bcBang;window.bcBang=(rows,ky,o)=>{window._rows=rows;window._ky=ky;return g(rows,ky,o)};
      window._the=i=>{const b=$$('.pl-dt .bc-k>div b')[i];if(!b)return null;const t=b.textContent.trim();return (/^[-−(]/.test(t)?-1:1)*(+t.replace(/[^0-9]/g,''))};
      const IDX=k=>['dt','gv','lg'].includes(k)?2:0;
      window._kieu=r=>{const m=String(r.click||r.clickCs||'').match(/^plDT\\('(\\w+)'/);return m&&m[1]};
      window._soDong=async(r,thang)=>{const k=_kieu(r);const cs=(String(r.click).match(/plDT\\('\\w+',(?:'(\\w+)'|null)\\)/)||[])[1]||null;
        const t0=performance.now();await plDT(k,cs,thang);const ms=Math.round(performance.now()-t0);
        const mong=thang?(r.v[thang]||0):sumBy(_ky.ms,m=>r.v[m]||0),thuc=_the(IDX(k));
        return {ten:r.ten,k,cs,thang,mong:Math.round(mong),thuc,lech:thuc==null?null:Math.abs(Math.abs(thuc)-Math.abs(Math.round(mong))),ms}};
      window._chay=async(thang)=>{await render();await new Promise(z=>setTimeout(z,800));const R=(_rows||[]).filter(r=>_kieu(r));const out=[];
        for(const r of R){if(!Math.round(thang?(r.v[thang]||0):sumBy(_ky.ms,m=>r.v[m]||0)))continue;out.push(await _soDong(r,thang));closeModal()}return out}})()`);
    const bao = (ten, ds) => { const sai = (ds || []).filter(x => x.lech == null || x.lech > 1);
      ok(ten + ` (${(ds || []).length} dòng)`, Array.isArray(ds) && ds.length && !sai.length, sai.length ? sai : (ds || []).map(x => [x.ten, x.k, x.cs, x.mong, x.ms + 'ms'])); };
    // 1. cả năm 2026 (T1–T8 file + T9–T12 app)
    const r1 = await ev(`(async()=>{S.ky='nam';S.tu='2026-01-01';S.den='2026-12-31';S.f.pl_tab='tong';S.f.loc_cs=null;return await _chay()})()`);
    bao('Cả năm 2026: số cửa sổ = cột Tổng của dòng', r1);
    const tg = (r1 || []).map(x => x.ms).sort((a, b) => b - a);
    ok('Mở cửa sổ: lần đầu < 1,5 s, các lần sau dùng lại dữ liệu (< 0,3 s)', tg.length && tg[0] < 1500 && (tg[1] || 0) < 300, tg.slice(0, 4));
    // 2. ô 1 tháng (T10) trong bảng cả năm + 1 tháng file (T5)
    bao('Bấm ô tháng T10 = số ô', await ev(`_chay('2026-10')`));
    bao('Bấm ô tháng T5 (file P&L) = số ô', await ev(`_chay('2026-05')`));
    // 3. kỳ 1 tháng T11
    bao('Kỳ T11/2026: số cửa sổ = số dòng', await ev(`(async()=>{S.ky='';S.tu='2026-11-01';S.den='2026-11-30';return await _chay()})()`));
    // 4. lọc 1 cơ sở (Hiền Thủy) kỳ T9–T12
    bao('Lọc Hiền Thủy T9–T12: số cửa sổ = số dòng', await ev(`(async()=>{S.ky='';S.tu='2026-09-01';S.den='2026-12-31';S.f.loc_cs=['HT'];const x=await _chay();S.f.loc_cs=null;return x})()`));
    // 5. tab So sánh cơ sở: bấm ô cơ sở
    const r5 = await ev(`(async()=>{S.f.pl_tab='cs';await render();await new Promise(z=>setTimeout(z,800));const R=(_rows||[]).filter(r=>r.clickCs&&_kieu(r));const out=[];
      for(const r of R)for(const c of ['HT','CT','SD','tong']){const v=r.v[c]||0;if(!Math.round(v))continue;const k=_kieu(r);await plDT(k,c==='tong'?null:c);const t=_the(2);out.push({ten:r.ten+' · '+c,k,mong:Math.round(v),thuc:t,lech:t==null?null:Math.abs(Math.abs(t)-Math.abs(Math.round(v))),ms:0});closeModal()}
      S.f.pl_tab='tong';return out})()`);
    bao('So sánh cơ sở: bấm ô cơ sở = số ô', r5);
    // 6. bấm dòng thật trên bảng (TỔNG DOANH THU RÒNG) + ô tháng thật của LỢI NHUẬN GỘP
    const r6 = await ev(`(async()=>{await render();await new Promise(z=>setTimeout(z,800));const tr=[...$$('#page tr')].find(t=>/TỔNG DOANH THU RÒNG/.test(t.textContent));tr.click();await new Promise(z=>setTimeout(z,1500));
      const a=$('.pl-dt h2')&&$('.pl-dt h2').textContent;closeModal();const tr2=[...$$('#page tr')].find(t=>/LỢI NHUẬN GỘP/.test(t.textContent)),td=tr2&&tr2.querySelector('td.bc-ck');
      td&&td.click();await new Promise(z=>setTimeout(z,1500));const b=$('.pl-dt h2')&&$('.pl-dt h2').textContent;return {a,b,the:[_the(0),_the(1),_the(2)]}})()`);
    ok('Bấm dòng thật: Tổng doanh thu ròng / ô tháng Lợi nhuận gộp mở đúng cửa sổ', r6 && /^Doanh thu ròng/.test(r6.a || '') && /^Lợi nhuận gộp · T\d+/.test(r6.b || ''), r6);
    await chup('1-loi-nhuan-gop-thang.png');
    // 7. bấm hoá đơn → Xem nhanh → Quay lại
    const r7 = await ev(`(async()=>{const tr=$('.pl-dt table.pl-ph tr[onclick]');if(!tr)return {loi:'không có hoá đơn'};const ma=tr.querySelector('.muted').textContent;tr.click();await new Promise(z=>setTimeout(z,2500));
      const h=$('#modal .xn-pn h2')&&$('#modal .xn-pn h2').textContent;const back=[...$$('#modal button')].find(b=>/Quay lại/.test(b.textContent));back&&back.click();await new Promise(z=>setTimeout(z,500));
      return {ma,h,coBack:!!back,ve:$('.pl-dt h2')&&$('.pl-dt h2').textContent}})()`);
    ok('Bấm hoá đơn → khung hoá đơn → Quay lại về cửa sổ P&L', r7 && r7.h && r7.h.includes(r7.ma) && r7.coBack && /^Lợi nhuận gộp/.test(r7.ve || ''), r7);
    // ảnh soát: doanh thu ròng cả năm, giá vốn, trả hàng, VAT, lọc kênh
    await ev(`(async()=>{closeModal();S.ky='nam';S.tu='2026-01-01';S.den='2026-12-31';await render();await new Promise(z=>setTimeout(z,800));await plDT('dt',null)})()`); await ngu(400); await chup('2-doanh-thu-rong-nam.png');
    await ev(`(async()=>{const b=$('.pl-dt').closest('div');b.scrollTop=b.scrollHeight})()`); await ngu(300); await chup('3-doanh-thu-rong-nam-cuoi.png');
    await ev(`(async()=>{closeModal();await plDT('gv',null,'2026-11')})()`); await ngu(400); await chup('4-gia-von-t11.png');
    await ev(`(async()=>{closeModal();await plDT('tra',null)})()`); await ngu(400); await chup('5-tra-hang.png');
    await ev(`(async()=>{closeModal();await plDT('vat',null)})()`); await ngu(400); await chup('6-vat.png');
    await ev(`(async()=>{closeModal();await plDT('lg',null,'2026-11');const tr=[...$$('.pl-dt tr.click')].find(t=>/Bán lẻ online/.test(t.textContent));tr&&tr.click();await new Promise(z=>setTimeout(z,300))})()`); await ngu(300); await chup('7-loc-kenh.png');
    await ev(`(async()=>{closeModal();await plDT('buon',null)})()`); await ngu(400); await chup('8-ban-buon.png');
    await ev(`(async()=>{closeModal();S.f.pl_tab='tong';await render()})()`); await ngu(1200); await chup('9-trang-pl.png');
    const loi = await ev('({loi:window._qaLoi||[],alert:window._qaAlert||[]})'); ok('Không lỗi JS / cảnh báo trên trang', loi && !loi.loi.length && !loi.alert.length, loi);
  } catch (e) { ok('Chạy kiểm', false, e.message); }
  finally {
    try { ws && ws.close(); } catch (e) {} try { ed.kill(); } catch (e) {}
    try { await ngu(500); require('./tat-trinh-duyet')(dir); } catch (e) {}
    await ngu(2000); try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 500 }); } catch (e) {}
    await xoaTam('tam-qa-pldt');
  }
  for (const [a, b, c] of kq) console.log(a, '·', b, c ? '· ' + c : '');
  console.log(`\n${kq.filter(x => x[0] === 'ĐẠT').length}/${kq.length} ĐẠT · ảnh: ${ANH}`);
})();

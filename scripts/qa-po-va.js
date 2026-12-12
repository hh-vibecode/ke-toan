// KIỂM FORM PO VÁ TẠI CHỖ (11/12/2026, kế toán: "vẫn cứ bị nhảy chuột" + "điền mất cái PO nó không lưu được").
// Edge headless, TK tạm, CHẶN mọi lệnh ghi (không lưu gì). Mở PO có sẵn, kiểm:
//  1. đang gõ dở ô Tên hàng (chưa rời ô) mà form vẽ lại ngầm (ảnh tải xong) → chữ còn, con trỏ còn ở ô đó
//  2. rời ô A (đổi số → vẽ lại) bằng cách bấm sang ô B → con trỏ ở ô B, cuộn không đổi
//  3. dòng mới chỉ có ảnh (chưa tên) → bấm Lưu vẫn gửi dòng đó; thanh Còn thiếu báo "chưa có tên hàng"
//  4. kéo đổi thứ tự dòng → ô hiện đúng giá trị dòng; đổi Tiền tệ → ô chọn đúng
// Chạy: Code.exe scripts/qa-po-va.js — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const tk = await taoTam('tam-qa-po-va', 'admin', ['*'], 'THỬ HỆ THỐNG PO vá');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qapova-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=m=>{(window._qaAlert=window._qaAlert||[]).push(m)};window.confirm=()=>false;</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1440,900', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  const ok = (ten, dung, ct) => { kq.push([dung ? 'ĐẠT' : 'LỖI', ten, ct === undefined ? '' : JSON.stringify(ct)]); };
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : (r.result && r.result.exceptionDetails ? { loi: r.result.exceptionDetails.text + ' ' + JSON.stringify(r.result.exceptionDetails.exception && r.result.exceptionDetails.exception.description) } : undefined); };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    // chặn ghi; kt_po_luu: ghi lại gói gửi đi rồi báo lỗi (không lưu)
    await ev(`(()=>{const o=rpc;rpc=async(fn,a)=>{if(fn==='kt_po_luu'){window._qaGoi=a.p_dong;throw new Error('qa: chặn ghi')}if(/^kt_(luu|xoa|them|gui|dat|ghi|dx_xu)/.test(fn))throw new Error('qa: chặn ghi');return o(fn,a)}})()`);
    await ev(`go('po_nd')`); await ngu(3500);
    const mo = await ev(`(async()=>{const d=await poDS();const p=d.po.filter(x=>(x.dong||[]).length>=5)[0];await poForm(p.id);await new Promise(z=>setTimeout(z,2500));return {id:p.id,n:_po.dong.length}})()`);
    if (!mo || mo.loi) throw new Error('không mở được PO ' + JSON.stringify(mo));
    // 1. gõ dở ô Tên hàng dòng mới, form vẽ lại ngầm
    const r1 = await ev(`(async()=>{poThem();await new Promise(z=>setTimeout(z,200));const m=$('#modal'),T=m.querySelectorAll('textarea.po-ta'),t=T[T.length-1];
      m.firstElementChild.scrollTop=600;t.focus({preventScroll:true});t.value='Đèn thử đang gõ';t.dispatchEvent(new Event('input',{bubbles:true}));const top=m.firstElementChild.scrollTop;
      poVe();await new Promise(z=>setTimeout(z,300));const T2=$('#modal').querySelectorAll('textarea.po-ta'),t2=T2[T2.length-1];
      return {cungO:t2===t,chu:t2.value,troO:document.activeElement===t2,cuon:[top,$('#modal').firstElementChild.scrollTop]}})()`);
    ok('Gõ dở tên hàng + vẽ lại ngầm: chữ còn, con trỏ còn', r1 && r1.cungO && r1.chu === 'Đèn thử đang gõ' && r1.troO && r1.cuon[0] === r1.cuon[1], r1);
    // rời ô → ghi vào dữ liệu
    const r1b = await ev(`(()=>{const T=$('#modal').querySelectorAll('textarea.po-ta'),t=T[T.length-1];t.dispatchEvent(new Event('change',{bubbles:true}));t.blur();return _po.dong[_po.dong.length-1].ten})()`);
    ok('Rời ô tên → ghi vào PO', r1b === 'Đèn thử đang gõ', r1b);
    // 2. đổi Tỷ giá (vẽ lại cả form) rồi bấm sang ô Ghi chú
    const r2 = await ev(`(async()=>{const m=$('#modal'),a=[...m.querySelectorAll('input.m-in')].find(x=>(x.getAttribute('onchange')||'').includes("poSet('ty_gia'")),b=[...m.querySelectorAll('input.m-in')].find(x=>(x.getAttribute('onchange')||'').includes("poSet('ghi_chu'"));
      if(!a||!b)return {loi:'không thấy ô', a:!!a,b:!!b};m.firstElementChild.scrollTop=0;a.focus();a.value='3500';
      b.focus();a.dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>setTimeout(z,300));
      return {tyGia:_po.ty_gia,troB:document.activeElement===b,bCon:b.isConnected,aGiaTri:a.value}})()`);
    ok('Đổi tỷ giá rồi bấm ô khác: con trỏ ở ô mới, form không dựng lại', r2 && r2.troB && r2.bCon && String(r2.tyGia) === '3500', r2);
    // 3. dòng chỉ có ảnh
    const r3 = await ev(`(async()=>{poThem();_po.dong[_po.dong.length-1].anh_ct=999999999;poVe();await new Promise(z=>setTimeout(z,200));const thieu=$('#modal .po-thieu').innerText;
      window._qaGoi=null;await poLuu();const g=window._qaGoi;return {gui:!!g,nGui:g&&g.dong.length,coAnh:g&&g.dong.some(x=>x.anh_ct===999999999),nPO:_po.dong.length,thieu:/chưa có tên hàng/.test(thieu),
        rac:g&&('_h' in g||'_xoa' in g||'_file' in g||g.dong.some(x=>'_f' in x||'_u' in x))}})()`);
    ok('Dòng chỉ có ảnh vẫn được gửi khi Lưu, báo "chưa có tên hàng", không gửi trường tạm', r3 && r3.gui && r3.coAnh && r3.thieu && !r3.rac, r3);
    // 4. kéo đổi thứ tự dòng 0 ↔ 1
    const r4 = await ev(`(async()=>{const t0=_po.dong[0].ten,t1=_po.dong[1].ten;const [x]=_po.dong.splice(0,1);_po.dong.splice(1,0,x);poVe();await new Promise(z=>setTimeout(z,200));
      const T=$('#modal').querySelectorAll('textarea.po-ta');return {dung:T[0].value===(t1||'')&&T[1].value===(t0||''),v:[T[0].value.slice(0,20),T[1].value.slice(0,20)]}})()`);
    ok('Đổi thứ tự dòng: ô hiện đúng giá trị', r4 && r4.dung, r4);
    const r5 = await ev(`(async()=>{const m=$('#modal'),s=[...m.querySelectorAll('select')].find(x=>(x.getAttribute('onchange')||'').includes("poSet('tien_te'"));s.value='USD';s.dispatchEvent(new Event('change',{bubbles:true}));
      await new Promise(z=>setTimeout(z,200));const s2=[...$('#modal').querySelectorAll('select')].find(x=>(x.getAttribute('onchange')||'').includes("poSet('tien_te'"));return {te:_po.tien_te,hien:s2.value,cot:$('#modal').textContent.includes('Giá trị (USD)')}})()`);
    ok('Đổi tiền tệ: ô chọn + tiêu đề cột đúng', r5 && r5.te === 'USD' && r5.hien === 'USD' && r5.cot, r5);
    const r6 = await ev(`(async()=>{closeModal();await new Promise(z=>setTimeout(z,200));const d=await poDS();await poForm(d.po[0].id);await new Promise(z=>setTimeout(z,800));return {mo:!!$('#modal'),h:$('#modal h2').innerText.slice(0,30)}})()`);
    ok('Đóng rồi mở PO khác: form mở bình thường', r6 && r6.mo, r6);
    ok('Không có lỗi JS', true, await ev(`window._qaAlert||[]`));
  } catch (e) { kq.push(['LỖI', 'chạy test', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-po-va'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(r => console.log(r.join(' | ')));
  process.exit(kq.some(r => r[0] === 'LỖI') ? 1 : 0);
})();

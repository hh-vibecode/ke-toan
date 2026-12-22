// Kiểm "giữ dữ liệu đang điền" (22/12/2026). TK tạm, MỌI lệnh ghi bị giả lập trong trình duyệt (window.__mode: 'loi' | 'ok') — không chạm dữ liệu thật. ~1 phút. Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam'); const tatTrinhDuyet = require('./tat-trinh-duyet');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', ANH = process.argv[2];
const ngu = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const tk = await taoTam('tam-nhap', 'admin', ['*'], 'THỬ HỆ THỐNG Nháp');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'nhap-')), tep = path.join(dir, 'app.html'); let dat = 0, truot = 0, ed, ws;
  const kt = (t, ok, them) => { ok ? dat++ : truot++; console.log((ok ? 'ĐẠT   ' : 'TRƯỢT ') + t + (ok ? '' : ' → ' + JSON.stringify(them))); };
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>', `<div id="app"></div><script>
    if(!location.hash.startsWith('#de-nghi'))sessionStorage.setItem('kt_phien',${JSON.stringify(tk.phien)});else sessionStorage.removeItem('kt_phien');window.__qa=[];window.__al=[];window.__ghi=[];window.__mode='loi';
    window.addEventListener('error',e=>window.__qa.push(e.message));window.addEventListener('unhandledrejection',e=>window.__qa.push('rej '+(e.reason&&e.reason.message)));
    window.alert=m=>window.__al.push(String(m));window.confirm=()=>true;
    const __f=window.fetch;window.fetch=async(u,o)=>{const s=String(u),m=s.match(/rpc\\/(kt_[a-z0-9_]+)/),n=m&&m[1];
      if(o&&o.method&&o.method!=='GET'&&(/functions\\/v1/.test(s)||!m||((GHI_RE.test(n)||NHAP_GHI.test(n))&&!/(_ds|_ty_le|_ct|_tim|_goi_y|_xem|_muc|_soat)$/.test(n)&&n!=='kt_doi_soat'))){window.__ghi.push(n||s.slice(-30));
        return window.__mode==='ok'?new Response('99999999',{status:200}):new Response(JSON.stringify({message:'Lỗi thử'}),{status:400})}
      return __f(u,o)};</script>`));
  try {
    const port = 9300 + Math.floor(Math.random() * 500);
    ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1500,950', 'about:blank'], { stdio: 'ignore' });
    let l; for (let i = 0; i < 60; i++) { try { l = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (l.find(t => t.type === 'page')) break; } catch (e) { } await ngu(250); }
    ws = new WebSocket(l.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise((r, x) => { const id = ++n, t = setTimeout(() => { cho.delete(id); x(new Error('quá 15 giây: ' + method + ' ' + String(params.expression || params.url || '').slice(-160))); }, 15000); cho.set(id, j => { clearTimeout(t); r(j); }); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: `(async()=>{${e}})()`, awaitPromise: true, returnByValue: true }); if (r.result.exceptionDetails) return { LOI: r.result.exceptionDetails.exception.description }; return r.result.result.value; };
    const doi = async (dk, ms = 15000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await ev(`try{return !!(${dk})}catch(e){return false}`) === true) return true; await ngu(200); } console.log('hết giờ đợi: ' + dk); return false; };
    const GO = `const go1=(q,v)=>{const e=typeof q==='string'?document.querySelector(q):q;e.focus();e.value=v;e._go=1;e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}))},ngu=ms=>new Promise(r=>setTimeout(r,ms)),V=q=>(document.querySelector(q)||{}).value;`;
    let lanDau = true; const mo = async (h, dk) => { await ev(`window.__cu=1`);   // F5 thật: đổi hash rồi reload
      if (lanDau) { lanDau = false; await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#' + h }); } else { await ev(`history.replaceState(null,'','#${h}');setTimeout(()=>location.reload(),0)`); }
      await ngu(300); await doi('!window.__cu'); await doi(dk || `S.toi&&S.cache.chi&&document.querySelector('tr[data-id]')`); };
    const chup = async f => { if (!ANH) return; const r = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(ANH + f + '.png', Buffer.from(r.result.data, 'base64')); };
    await cdp('Page.enable'); await cdp('Runtime.enable'); let r;
    const dien = `formChi(null);await ngu(200);go1('#f [name=noi_dung]','Mua giấy in thử');go1('#f [name=so_tien]','1234567');go1('#f [name=thu_huong_ten]','Cty Thử');go1('#f [name=thu_huong_nh]','VCB');go1('#f [name=thu_huong_stk]','001122');go1('#f [name=co_hd_do]','true');await ngu(400);`;
    const doc = `return [V('#f [name=noi_dung]'),V('#f [name=so_tien]'),V('#f [name=thu_huong_nh]'),V('#f [name=thu_huong_stk]'),V('#f [name=co_hd_do]'),!!document.querySelector('.nhap-tb')]`;
    const DU = JSON.stringify(['Mua giấy in thử', '1.234.567', 'VCB', '001122', 'true', true]), TRONG = JSON.stringify(['', '', '', '', 'false', false]);
    await mo('chi');
    await ev(GO + dien); await mo('chi'); r = await ev(GO + `formChi(null);await ngu(400);` + doc); kt('Phiếu chi: đang gõ → tải lại trang → mở lại có đủ', JSON.stringify(r) === DU, r); await chup('1');
    r = await ev(GO + `document.querySelector('.nhap-tb [data-v=bo]').click();await ngu(400);` + doc); kt('Bấm Bỏ → về phiếu trống', JSON.stringify(r) === TRONG, r);
    r = await ev(GO + `closeModal();` + dien + `__mode='loi';await save('kt_luu_chi',{p:1}).catch(()=>{});closeModal();formChi(null);await ngu(400);` + doc); kt('Lưu lỗi rồi Đóng → mở lại có đủ', JSON.stringify(r) === DU, r);
    r = await ev(GO + `__mode='ok';await save('kt_luu_chi',{p:1});await ngu(300);S.cache.chi=[];formChi(null);await ngu(400);` + doc); kt('Lưu thành công → mở lại trống (không nhập trùng)', JSON.stringify(r) === TRONG, r);
    r = await ev(GO + `closeModal();` + dien + `closeModal();formChi(null);await ngu(400);` + doc); kt('Tự bấm Đóng → bỏ', JSON.stringify(r) === TRONG, r);
    r = await ev(GO + `closeModal();` + dien + `const m=document.querySelector('#modal');m.onclick({target:m});formChi(null);await ngu(400);` + doc); kt('Lỡ bấm ra ngoài → giữ', JSON.stringify(r) === DU, r);
    r = await ev(GO + `__al.length=0;NHAP.ghiLuc=0;alert("Cannot read properties of undefined (reading 'find')");const a=__al[0];NHAP.ghiLuc=Date.now();alert("x is not a function");alert('Chọn tháng');return [a,__al[1],__al[2]]`);
    kt('Câu báo lỗi: chưa lưu / đã lưu / câu thường giữ nguyên', /đã được giữ/.test(r[0]) && /ĐÃ vào máy chủ/.test(r[1]) && r[2] === 'Chọn tháng', r); await ev(`nhapBo(NHAP.k);closeModal()`);
    // chia lương: nhiều dòng, thêm dòng, đúng tình huống lỗi anh gặp
    await mo('chi'); const id = await ev(`return (S.cache.chi.find(c=>!(c.chia_cp||{}).nhom&&+c.so_tien>1000000)||{}).id`);
    await ev(GO + `chiaLuong(${id});await ngu(200);const a=[...document.querySelectorAll('#cl-ds [name=cl_t]')];go1(a[0],'300000');go1(a[2],'200000');document.querySelector('[data-nhap-them]').click();const n=[...document.querySelectorAll('#cl-ds .cl-r')].pop();go1(n.querySelector('[name=cl_n]'),'Nhóm thêm');go1(n.querySelector('[name=cl_t]'),'50000');document.querySelectorAll('#cl-ds .cl-r')[1].querySelector('.bad').click();await ngu(400);`);
    await mo('chi'); r = await ev(GO + `chiaLuong(${id});await ngu(500);return [[...document.querySelectorAll('#cl-ds .cl-r')].map(x=>x.querySelector('[name=cl_n]').value+':'+x.querySelector('[name=cl_t]').value).join('|'),document.querySelector('#cl-da').textContent]`);
    kt('Chia lương: đủ dòng, đúng thứ tự, tổng tính lại', r[0] === 'Backoffice:300.000|Kho:200.000|Trực tiếp Hiền Thủy:|Trực tiếp Chánh Tâm:|Trực tiếp Sales Sỉ:|Nhóm thêm:50.000' && r[1] === '550.000', r); await chup('2');
    r = await ev(GO + `closeModal();const k=S.cache.chi.filter(c=>c.id!==${id}&&!(c.chia_cp||{}).nhom&&+c.so_tien>1000000)[0].id;chiaLuong(${id});await ngu(300);go1('#cl-ds [name=cl_t]','111');await ngu(400);closeModal(0,'nen');chiaLuong(k);await ngu(400);return [V('#cl-ds [name=cl_t]'),!!document.querySelector('.nhap-tb')]`);
    kt('Phiếu khác không bị điền nhầm', r[0] === '' && r[1] === false, r);
    // chi nhiều nguồn
    r = await ev(GO + `closeModal();chiaNguon(${id});await ngu(300);go1('#cn-ds [name=cn_tien]','777');await ngu(400);closeModal(0,'nen');chiaNguon(${id});await ngu(400);return V('#cn-ds [name=cn_tien]')`); kt('Chi nhiều nguồn', r === '777', r);
    // sửa phiếu cũ, số gốc đổi → phải hỏi
    r = await ev(GO + `closeModal();const x=S.cache.chi.find(c=>c.id===${id}),cu=x.noi_dung;formChi(${id});await ngu(300);go1('#f [name=noi_dung]','Đang sửa dở');await ngu(400);closeModal(0,'nen');x.noi_dung='Người khác vừa sửa';formChi(${id});await ngu(400);const a=V('#f [name=noi_dung]'),b=!!document.querySelector('.nhap-tb [data-v=dien]');document.querySelector('.nhap-tb [data-v=dien]').click();await ngu(300);x.noi_dung=cu;return [a,b,V('#f [name=noi_dung]')]`);
    kt('Số gốc đã đổi → hỏi trước, không tự đè', r[0] === 'Người khác vừa sửa' && r[1] && r[2] === 'Đang sửa dở', r); await chup('3');
    // phiếu mở từ P&L: lưu xong bộ nhớ trống → mở lại phiếu được (lỗi gốc)
    await ev(`nhapBo(NHAP.k);closeModal();go('pl')`); await doi(`S.page==='pl'&&!/Đang tải/.test(document.querySelector('#app').innerText)`); await ev(`await plMoPhieu(${id})`); await doi(`document.querySelector('#modal')`);
    await ev(`__al.length=0;__qa.length=0;S.cache={};await render();xemChi(${id})`); r = await doi(`/PC0/.test((document.querySelector('#modal h2')||document.querySelector('#modal')).innerText)`); kt('Mở phiếu từ P&L, lưu xong vẫn mở lại', r && !(await ev('return __al.length+__qa.length')), await ev('return [__al,__qa]'));
    r = await ev(`closeModal();S.cache={};__qa.length=0;try{formVay(1)}catch(e){return e.message}`); kt('Danh sách đang tải lại → câu dễ hiểu', /đang tải lại/.test(r), r);
    r = await ev(`formND();await new Promise(r=>setTimeout(r,200));return [NHAP.k,!!document.querySelector('#modal input[type=password]')]`); kt('Cửa sổ có mật khẩu: không giữ', r[0] === null && r[1], r);
    // PO
    await mo('po_nd', `S.toi&&S.page==='po_nd'&&S.cache.po_d`); await ev(GO + `await poForm(null,{loai:'noi_dia'});await ngu(300);poSet('ghi_chu','Ghi chú thử');_po.dong=[{ten:'Bàn thờ thử',sl:2,don_gia:1500000},{ten:'Đèn thử',sl:3}];poVe();document.querySelector('#modal h2').click();await ngu(500);`);
    await mo('po_nd', `S.toi&&S.page==='po_nd'&&S.cache.po_d`); r = await ev(GO + `await poForm(null,{loai:'noi_dia'});await ngu(300);return [_po.ghi_chu,_po.dong.map(x=>x.ten+x.sl).join(),!!document.querySelector('.nhap-tb')]`);
    kt('PO mới: đủ dòng hàng sau khi tải lại trang', r[0] === 'Ghi chú thử' && r[1] === 'Bàn thờ thử2,Đèn thử3' && r[2], r); await chup('4');
    r = await ev(GO + `document.querySelector('.nhap-tb [data-v=bo]').click();await ngu(300);const a=_po.dong.length+(_po.ghi_chu||'');closeModal();await poForm(null,{loai:'noi_dia'});await ngu(200);return [a,!!document.querySelector('.nhap-tb')]`); kt('PO: Bỏ → về đơn trống', r[0] === '1' && !r[1], r);
    // lập hoá đơn
    await ev(`closeModal();S.f.lhd=lhdMoiDon('CTY');S.f.lhd.dong=[{ma:'X1',ten:'Hàng thử',sl:1}];await lhdPop();await new Promise(r=>setTimeout(r,300));document.querySelector('#lhd-pop *').click();await new Promise(r=>setTimeout(r,500))`);
    await mo('chi'); r = await ev(`return ((S.f.lhd||{}).dong||[]).map(x=>x.ma).join()`); kt('Lập hoá đơn dở còn sau khi tải lại trang', r === 'X1', r);
    // form công khai
    await mo('de-nghi', `document.querySelector('#dn [name=noi_dung]')`); await ev(GO + `await ngu(200);go1('#dn [name=noi_dung]','Đề nghị thử');go1('#dn [name=so_tien]','990000');await ngu(500)`);
    await mo('de-nghi', `document.querySelector('#dn [name=noi_dung]')`); r = await ev(GO + `await ngu(500);return [V('#dn [name=noi_dung]'),V('#dn [name=so_tien]'),!!document.querySelector('.nhap-tb')]`); kt('Form đề nghị công khai', r[0] === 'Đề nghị thử' && r[1] === '990.000' && r[2], r); await chup('5');
    kt('Không lỗi JS', !(await ev('return __qa.length')), await ev('return __qa'));
    console.log(`KẾT QUẢ: ${dat} đạt · ${truot} trượt`);
  } catch (e) { console.log('LỖI', e.stack); } finally { try { ws.close(); } catch (e) { } try { tatTrinhDuyet(dir); } catch (e) { try { ed.kill(); } catch (x) { } } await xoaTam('tam-nhap'); await ngu(800); try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 500 }); } catch (e) { console.log('chưa xoá được', dir); } process.exit(truot ? 1 : 0); }
})();

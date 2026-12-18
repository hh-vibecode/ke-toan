// KIỂM ĐƠN ĐẶT HÀNG → THÊM VÀO PO CÓ SẴN (18/12/2026, anh: "đơn đặt hàng của khách hàng, thay vì tạo PO mới hoàn toàn, thêm chức năng gắn với PO sẵn có nữa").
// Chrome headless, TK tạm, CHẶN mọi lệnh ghi (kt_po_luu / kt_dx_xu_ly giả lập trả về, không ghi CSDL). Lấy 1 đơn đặt còn dòng chưa đặt PO, kiểm:
//  1. mỗi nhóm NCC có 2 nút "Thêm vào PO có sẵn" + "Tạo PO mới"
//  2. Thêm vào PO có sẵn: danh sách PO đang mở (mặc định đúng NCC; tick "Cả PO NCC khác" ra thêm)
//  3. chọn PO → form PO có thêm đúng các dòng, giữ dx_id + dx_i, khách đặt vào mục Khách đặt, dòng cũ giữ nguyên
//  4. bấm Lưu (giả lập) → gửi PO không kèm _dx_them, gọi kt_dx_xu_ly cho đơn đặt đó, mở lại đơn đặt
//  5. PO ngoại tệ: không điền giá nhập Kiot (đồng) vào ô đơn giá
// Chạy: node scripts/qa-dx-vao-po.js — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const ANH = process.env.QA_ANH || path.join(os.tmpdir(), 'qa-dx-vao-po');
(async () => {
  const tk = await taoTam('tam-qa-dx-po', 'admin', ['*'], 'THỬ HỆ THỐNG đơn đặt vào PO');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qadxpo-')), tep = path.join(dir, 'app.html');
  fs.mkdirSync(ANH, { recursive: true });
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=m=>{(window._qaAlert=window._qaAlert||[]).push(m)};window.confirm=()=>false;window.addEventListener('error',e=>{(window._qaLoi=window._qaLoi||[]).push(e.message)});</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1440,900', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  const ok = (ten, dung, ct) => { kq.push([dung ? 'ĐẠT' : 'LỖI', ten, ct === undefined ? '' : JSON.stringify(ct)]); };
  try {
    let list; for (let i = 0; i < 100; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : (r.result && r.result.exceptionDetails ? { loi: r.result.exceptionDetails.text + ' ' + JSON.stringify(r.result.exceptionDetails.exception && r.result.exceptionDetails.exception.description) } : undefined); };
    const chup = async ten => { const r = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(path.join(ANH, ten), Buffer.from(r.result.data, 'base64')); };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    await ev(`(()=>{const o=rpc;window._rpcGoc=o;window._qaGhi=[];rpc=async(fn,a)=>{if(fn==='kt_po_luu'){_qaGhi.push([fn,JSON.parse(JSON.stringify(a))]);return a.p_dong.id||999999}if(fn==='kt_dx_xu_ly'){_qaGhi.push([fn,a]);return null}
      if(/^kt_(luu|xoa|them|gui|dat|ghi|dx_xu|bg_|po_)/.test(fn)&&!/^kt_po_ds|^kt_bg_ds/.test(fn))throw new Error('qa: chặn ghi '+fn);return o(fn,a)};const c=ctFn;ctFn=async b=>{if(b.viec!=='xem')throw new Error('qa: chặn ghi');return c(b)}})()`);
    // chọn đơn đặt còn dòng chưa đặt PO; ưu tiên nhóm NCC có PO đang mở
    const mo = await ev(`(async()=>{S.cache.dx_d=await rpc('kt_dx_ds');const P=(await poDS(true)).po.filter(p=>!p.la_mau&&!['huy','da_nhan','da_giao_khach'].includes(p.trang_thai)),NC=(await nccDS()).ncc;
      const L=S.cache.dx_d.filter(x=>!['tu_choi','da_dat'].includes(x.trang_thai)&&(x.dong||[]).length>(x.po_dong||[]).length);if(!L.length)return {loi:'không có đơn đặt còn dòng chưa đặt'};
      let chon=null;for(const x of L){window._dxN=null;await dxMo(x.id);const G=window._dxG||[];const k=G.findIndex(z=>z.ten&&P.some(p=>{const nc=NC.find(n=>nmN(n.ten)===nmN(z.ten));return nc?+p.ncc_id===+nc.id:nmN(p.ncc_ten)===nmN(z.ten)}));
        if(k>=0){chon={id:x.id,k};break}}if(!chon){await dxMo(L[0].id);const k=(window._dxG||[]).findIndex(z=>z.ten);chon={id:L[0].id,k,khac:1}}
      await new Promise(z=>setTimeout(z,800));const nh=[...$$('#dx-nhom .dx-nh')],b=nh.map(e=>[...e.querySelectorAll('button')].map(x=>x.textContent));
      return {...chon,ma:maDX(chon.id),nhom:nh.length,nut:b,coTen:(window._dxG||[]).filter(z=>z.ten).length}})()`);
    if (!mo || mo.loi || mo.k < 0) throw new Error('không chọn được đơn đặt ' + JSON.stringify(mo));
    ok('Mỗi nhóm NCC (đã chọn NCC) có nút "Thêm vào PO có sẵn" + "Tạo PO mới"', mo.nut.filter(x => x.includes('Thêm vào PO có sẵn') && x.includes('Tạo PO mới')).length === mo.coTen, mo);
    await chup('1-don-dat.png');
    const r2 = await ev(`(async()=>{await dxVaoPO(${mo.id},${mo.k}${mo.khac ? ',false,true' : ''});await new Promise(z=>setTimeout(z,500));const m=$('#modal2');if(!m)return {loi:'không mở cửa sổ chọn PO'};
      const r=[...m.querySelectorAll('tr.click')];return {tieuDe:m.querySelector('b').textContent,dong:r.length,so:r.map(t=>t.querySelector('.m-link').textContent).slice(0,5),tick:[...m.querySelectorAll('label')].map(l=>l.textContent.trim())}})()`);
    ok('Cửa sổ chọn PO có sẵn: liệt kê PO đang mở' + (mo.khac ? ' (cả NCC khác)' : ' của đúng NCC'), r2 && !r2.loi && r2.dong > 0, r2);
    await chup('2-chon-po.png');
    const r2b = await ev(`(async()=>{await dxVaoPO(${mo.id},${mo.k},false,true);await new Promise(z=>setTimeout(z,400));const m=$('#modal2');const n=m.querySelectorAll('tr.click').length,ncc=!!m.querySelector('th')&&[...m.querySelectorAll('th')].some(t=>t.textContent==='Nhà cung cấp');
      await dxVaoPO(${mo.id},${mo.k}${mo.khac ? ',false,true' : ''});await new Promise(z=>setTimeout(z,300));return {n,ncc}})()`);
    ok('Tick "Cả PO NCC khác": hiện thêm PO + cột Nhà cung cấp', r2b && r2b.n >= r2.dong && r2b.ncc, r2b);
    const r3 = await ev(`(async()=>{const x=S.cache.dx_d.find(z=>z.id===${mo.id}),G=window._dxG[${mo.k}],tr=$('#modal2 tr.click'),so=tr.querySelector('.m-link').textContent,p0=(await poDS()).po.find(p=>p.so===so),cu=(p0.dong||[]).filter(poCo).length,kh0=(p0.khach||[]).length;
      tr.click();for(let i=0;i<30&&!(window._po&&_po._dx_them);i++)await new Promise(z=>setTimeout(z,200));await new Promise(z=>setTimeout(z,600));
      const d=_po.dong.filter(poCo),moi=d.filter(z=>+z.dx_id===${mo.id});return {so,cu,sau:d.length,them:moi.length,can:G.i.length,dxi:moi.map(z=>z.dx_i).join(','),gi:G.i.join(','),giuCu:JSON.stringify(d.slice(0,cu).map(z=>z.ten))===JSON.stringify((p0.dong||[]).filter(poCo).map(z=>z.ten)),
        dxThem:_po._dx_them,kh:[kh0,(_po.khach||[]).length,!!x.khach],te:_po.tien_te,gia:moi.map(z=>z.don_gia),modal2:!!$('#modal2'),tieuDe:$('#modal h2')&&$('#modal h2').textContent.slice(0,60)}})()`);
    ok('Chọn PO → form PO thêm đúng các dòng của nhóm, giữ dx_id + dx_i, dòng cũ giữ nguyên', r3 && r3.them === r3.can && r3.sau === r3.cu + r3.can && r3.dxi === r3.gi && r3.giuCu && r3.dxThem === mo.id && !r3.modal2, r3);
    ok('Khách đặt: thêm vào mục Khách đặt của PO (nếu đơn có khách, không trùng)', r3 && (!r3.kh[2] || r3.kh[1] >= r3.kh[0]), r3 && r3.kh);
    ok('PO ngoại tệ: không điền giá nhập Kiot (đồng) vào đơn giá', r3 && (r3.te === 'VND' || r3.gia.every(g => g == null)), r3 && [r3.te, r3.gia]);
    await chup('3-po-da-them.png');
    const r4 = await ev(`(async()=>{_qaGhi.length=0;await poLuu();await new Promise(z=>setTimeout(z,1500));const po=_qaGhi.find(z=>z[0]==='kt_po_luu'),xl=_qaGhi.filter(z=>z[0]==='kt_dx_xu_ly');
      return {coPO:!!po,khongTam:po&&!('_dx_them' in po[1].p_dong),dongDx:po&&po[1].p_dong.dong.filter(z=>+z.dx_id===${mo.id}).length,xl:xl.map(z=>z[1].p_id+':'+z[1].p_tt),moLai:!!$('#modal h2')&&$('#modal h2').textContent.includes('${mo.ma}')}})()`);
    ok('Lưu PO: gửi dòng có dx_id, không kèm _dx_them, gọi kt_dx_xu_ly cho đơn đặt, mở lại đơn đặt', r4 && r4.coPO && r4.khongTam && r4.dongDx === r3.can && r4.xl.includes(mo.id + ':da_dat') && r4.moLai, r4);
    const r5 = await ev(`(()=>{const x=S.cache.dx_d&&S.cache.dx_d.find(z=>z.id===${mo.id})||{dong:[{ma:'A',sl:2,ncc_gy:{ma:'N1',ten:'NCC A',gia:150000}}]};const nc={ma:'N1',ten:'NCC A'},x2={...x,dong:[{ma:'A',ten:'Hàng A',sl:2,ncc_gy:{ma:'N1',ten:'NCC A',gia:150000}}]};
      const c=dxDongPO(x2,1,0,nc,'CNY'),v=dxDongPO(x2,1,0,nc,'VND');return {cny:[c.don_gia,c.ghi_chu],vnd:v.don_gia}})()`);
    ok('dxDongPO: PO CNY để trống đơn giá + ghi giá Kiot vào Ghi chú; PO VND điền giá', r5 && r5.cny[0] == null && /150\.000 đ/.test(r5.cny[1]) && r5.vnd === 150000, r5);
    ok('Không có lỗi JS / thông báo lỗi', !(await ev(`(window._qaLoi||[]).length`)) && !(await ev(`(window._qaAlert||[]).length`)), await ev(`[window._qaLoi||[],window._qaAlert||[]]`));
  } catch (e) { kq.push(['LỖI', 'chạy test', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-dx-po'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(r => console.log(r.join(' | ')));
  console.log('Ảnh: ' + ANH);
  process.exit(kq.some(r => r[0] === 'LỖI') ? 1 : 0);
})();

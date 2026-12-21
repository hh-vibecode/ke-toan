// KIỂM PO NHẬP KHẨU GHI SAI TIỀN TỆ + THANH TOÁN TRUNG GIAN BỔ SUNG (21/12/2026, kế toán: "Yi Hang đã trả hết qua trung gian, PO sửa tăng thêm hàng,
// thanh toán trung gian bổ sung thì hệ thống không thấy ghi nhận khoản thêm, công nợ NCC khó hiểu").
// Chrome / Edge headless, TK tạm, CHẶN mọi lệnh ghi (kt_tt_nn_luu / kt_po_luu giả lập). Kiểm:
//  1. công nợ Yi Hang (NCC 35) tính bằng CNY: còn = đặt − đã trả > 0, không còn phần VND, không còn nhãn Soát tiền tệ PO
//  2. form thanh toán trung gian: PO-1126-TBDT hiện "còn <phần bổ sung> CNY", chọn PO tự điền đúng số đó, Lưu gửi đúng phân bổ
//  3. phân bổ CNY vào PO nhập khẩu ghi VND → hỏi xác nhận, Huỷ thì không lưu
//  4. lưu PO nhập khẩu VND đơn giá nhỏ → hỏi xác nhận; PO mới chuyển Nhập khẩu tự đổi VND → CNY
// Chạy: node scripts/qa-tt-po-te.js — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const ANH = process.env.QA_ANH || path.join(os.tmpdir(), 'qa-tt-po-te');
(async () => {
  const tk = await taoTam('tam-qa-tt-te', 'admin', ['*'], 'THỬ HỆ THỐNG tiền tệ PO');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qattte-')), tep = path.join(dir, 'app.html');
  fs.mkdirSync(ANH, { recursive: true });
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=m=>{(window._qaAlert=window._qaAlert||[]).push(m)};window.confirm=m=>{(window._qaHoi=window._qaHoi||[]).push(m);return false};window.addEventListener('error',e=>{(window._qaLoi=window._qaLoi||[]).push(e.message)});</script>`));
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
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#tt_nn' }); await ngu(8000);
    await ev(`(()=>{const o=rpc;window._qaGhi=[];rpc=async(fn,a)=>{if(fn==='kt_tt_nn_luu'||fn==='kt_po_luu'){_qaGhi.push([fn,JSON.parse(JSON.stringify(a))]);return 999999}
      if(/^kt_(luu|xoa|them|gui|dat|ghi|tt_nn_|po_luu|dx_xu)/.test(fn)&&!/_ds$/.test(fn))throw new Error('qa: chặn ghi '+fn);return o(fn,a)};const c=ctFn;ctFn=async b=>{if(b.viec!=='xem')throw new Error('qa: chặn ghi');return c(b)}})()`);
    const r1 = await ev(`(async()=>{const PD=await poDS(true),LO=await lnkDS(),NC=(await nccDS()).ncc,M=nccNgoaiCN(PD,LO,NC)[35]||{};const p=PD.po.find(x=>x.id===85);return {dat:M.dat,tra:M.tra,con:M.con,canh:M.canh||0,te:p.tien_te,lech:poTeLech(p)}})()`);
    const CON = r1 && r1.con && r1.con.CNY;
    ok('Công nợ Yi Hang bằng CNY: còn = đặt − trả > 0, hết nhãn Soát tiền tệ', r1 && r1.dat && CON > 0 && Math.abs(r1.dat.CNY - r1.tra.CNY - CON) < 0.01 && !r1.con.VND && !r1.canh && !r1.lech, r1);
    await ev(`nccMo(35)`); await ngu(2500); await chup('1-ho-so-yihang.png');
    await ev(`closeModal&&closeModal()`); await ngu(500);
    const r2 = await ev(`(async()=>{await ttForm(null,{tg_ncc_id:367});await new Promise(z=>setTimeout(z,600));$('#tt-tien_te').value='CNY';_tt.tien_te='CNY';$('#tt-so_tien_nt').value='${CON}';$('#tt-ty_gia').value='4000';
      ttPb(0,'ncc_id','35');const op=[...$$('#tt-pb select')[1].options].map(o=>o.textContent);ttPb(0,'po_id','85');await new Promise(z=>setTimeout(z,200));
      return {op,tien:_tt.phan_bo[0].so_tien_nt,con:$('#tt-con').textContent,nhan:'còn '+fmtTe(${CON})+' CNY'}})()`);
    ok('Form trung gian: PO-1126-TBDT "còn … CNY", chọn PO tự điền đúng phần còn, phân bổ đủ', r2 && r2.op && r2.op.some(t => t === 'PO-1126-TBDT · ' + r2.nhan) && r2.tien === CON && /đủ/.test(r2.con), r2);
    await chup('2-form-bo-sung.png');
    const r3 = await ev(`(async()=>{_qaGhi.length=0;window._qaHoi=[];await ttLuu(null);await new Promise(z=>setTimeout(z,800));const g=_qaGhi.find(z=>z[0]==='kt_tt_nn_luu');return {g:g&&g[1].p_dong.phan_bo,tg:g&&g[1].p_dong.tg_ncc_id,hoi:_qaHoi}})()`);
    ok('Lưu (giả lập): gửi phân bổ NCC 35 · PO 85 · phần còn, đơn vị trung gian c Quỳnh, không hỏi gì thêm', r3 && r3.g && r3.g.length === 1 && +r3.g[0].po_id === 85 && +r3.g[0].so_tien_nt === CON && +r3.tg === 367 && !r3.hoi.length, r3);
    // PO nhập khẩu ghi VND (PO-0226-NB, Nến bơ — VND thật) phân bổ CNY → hỏi
    const r4 = await ev(`(async()=>{await ttForm(null,{tg_ncc_id:367});await new Promise(z=>setTimeout(z,600));$('#tt-tien_te').value='CNY';_tt.tien_te='CNY';$('#tt-so_tien_nt').value='100';$('#tt-ty_gia').value='4000';
      const p=(await poDS()).po.find(x=>x.id===58);ttPb(0,'ncc_id',String(p.ncc_id));const op=[...$$('#tt-pb select')[1].options].map(o=>o.textContent).filter(t=>t.includes(p.so));ttPb(0,'po_id','58');_tt.phan_bo[0].so_tien_nt=100;
      _qaGhi.length=0;window._qaHoi=[];await ttLuu(null);await new Promise(z=>setTimeout(z,500));const r={op,hoi:_qaHoi,ghi:_qaGhi.length};dong2();return r})()`);
    ok('Phân bổ CNY vào PO nhập khẩu ghi VND: nhãn "PO đang ghi VND", hỏi xác nhận, Huỷ = không lưu', r4 && r4.op && r4.op.some(t => /PO đang ghi VND/.test(t)) && r4.hoi.length === 1 && /đang ghi tiền tệ VND/.test(r4.hoi[0]) && r4.ghi === 0, r4);
    const r5 = await ev(`(async()=>{window._po={loai:'noi_dia',tien_te:'VND',ncc_id:35,ncc_ten:'x',trang_thai:'nhap',ngay:homNay(),dong:[{ten:'Hàng thử',sl:1,don_gia:500}],khach:[],chi_phi:[]};
      const a=_po.tien_te;poSet('loai','nhap_khau');const b=_po.tien_te;closeModal&&closeModal();
      window._po={loai:'nhap_khau',tien_te:'VND',ncc_id:35,ncc_ten:'x',trang_thai:'nhap',ngay:homNay(),dong:[{ten:'Hàng thử',sl:1,don_gia:500}],khach:[],chi_phi:[]};_qaGhi.length=0;window._qaHoi=[];await poLuu();
      const c={hoi:_qaHoi.slice(),ghi:_qaGhi.length};window._po.dong[0].don_gia=512000;window._qaHoi=[];await poLuu();await new Promise(z=>setTimeout(z,500));
      const d={hoi:_qaHoi.length,ghi:_qaGhi.length};closeModal&&closeModal();return {a,b,c,d}})()`);
    ok('PO mới chuyển Nhập khẩu: VND → CNY tự đổi', r5 && r5.a === 'VND' && r5.b === 'CNY', r5);
    ok('Lưu PO nhập khẩu VND đơn giá 500: hỏi xác nhận, Huỷ = không lưu; đơn giá 512.000: lưu thẳng', r5 && r5.c && r5.c.hoi.length === 1 && /đơn giá cao nhất chỉ 500/.test(r5.c.hoi[0]) && r5.c.ghi === 0 && r5.d.hoi === 0 && r5.d.ghi === 1, r5);
    ok('Không có lỗi JS', !(await ev(`(window._qaLoi||[]).length`)), await ev(`[window._qaLoi||[],window._qaAlert||[]]`));
  } catch (e) { kq.push(['LỖI', 'chạy test', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-tt-te'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(r => console.log(r.join(' | ')));
  console.log('Ảnh: ' + ANH);
  process.exit(kq.some(r => r[0] === 'LỖI') ? 1 : 0);
})();

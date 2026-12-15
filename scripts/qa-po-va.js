// KIỂM FORM PO VÁ TẠI CHỖ (11/12/2026, kế toán: "vẫn cứ bị nhảy chuột" + "điền mất cái PO nó không lưu được").
// Edge headless, TK tạm, CHẶN mọi lệnh ghi (không lưu gì). Mở PO có sẵn, kiểm:
//  1. đang gõ dở ô Tên hàng (chưa rời ô) mà form vẽ lại ngầm (ảnh tải xong) → chữ còn, con trỏ còn ở ô đó
//  2. rời ô A (đổi số → vẽ lại) bằng cách bấm sang ô B → con trỏ ở ô B, cuộn không đổi
//  3. dòng mới chỉ có ảnh (chưa tên) → bấm Lưu vẫn gửi dòng đó; thanh Còn thiếu báo "chưa có tên hàng"
//  4. kéo đổi thứ tự dòng → ô hiện đúng giá trị dòng; đổi Tiền tệ → ô chọn đúng
//  7. Sao chép PO · 8. Chiết khấu cả đơn (15/12): % / số tiền, chia từng dòng, sửa dòng cập nhật tại chỗ, gói Lưu, Excel, xoá CK
// Chạy: Code.exe scripts/qa-po-va.js (QA_W=1920 = cửa sổ rộng; CHUP=đường/dẫn.png = chụp ảnh soát) — Monsieur Claude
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
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=' + (process.env.QA_W || 1440) + ',900', 'about:blank'], { stdio: 'ignore' });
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
    // 7. (15/12) Sao chép PO: bấm nút ở chân form → PO nháp mới, bấm Lưu gửi gói không id / không số, giữ dòng + ảnh, bỏ SL đã nhận / chi phí / đơn khách
    if (process.env.CHUP) { await ev(`(async()=>{const d=await poDS();const p=d.po.filter(x=>(x.dong||[]).some(z=>z.anh_ct))[0]||d.po[0];await poForm(p.id);await new Promise(z=>setTimeout(z,800));$('#modal').firstElementChild.scrollTop=1e6})()`);
      await ngu(400); const s0 = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(process.env.CHUP.replace('.png', '-chan.png'), Buffer.from(s0.result.data, 'base64')); }
    const r7 = await ev(`(async()=>{const d=await poDS();const p=d.po.filter(x=>(x.dong||[]).some(z=>z.anh_ct))[0]||d.po[0];await poForm(p.id);await new Promise(z=>setTimeout(z,800));
      const b=[...$('#modal .acts').querySelectorAll('button')].find(x=>x.textContent==='Sao chép PO');if(!b)return {loi:'không thấy nút'};b.click();await new Promise(z=>setTimeout(z,400));
      const h=$('#modal h2').innerText;window._qaGoi=null;await poLuu();const g=window._qaGoi;const goc=(p.dong||[]).filter(poCo);
      return {h,co:!!g,id:g&&g.id,so:g&&g.so,tt:g&&g.trang_thai,ncc:g&&g.ncc_id===p.ncc_id,te:g&&g.tien_te===p.tien_te,n:[g&&g.dong.length,goc.length],
        anh:g&&g.dong.filter(x=>x.anh_ct).length===goc.filter(x=>x.anh_ct).length,slNhan:g&&g.dong.some(x=>'sl_nhan' in x||'dx_id' in x),kh:g&&g.khach.length,cp:g&&g.chi_phi.length,chi:g&&(g.chi_ids||[]).length,
        gocCon:(await poDS()).po.find(x=>x.id===p.id).so===p.so}})()`);
    ok('Sao chép PO: gói Lưu là PO mới (không id / số), nháp, đủ dòng + ảnh, bỏ SL nhận / chi phí / khách', r7 && r7.co && r7.id == null && !r7.so && r7.tt === 'nhap' && r7.ncc && r7.te && r7.n[0] === r7.n[1] && r7.anh && !r7.slNhan && !r7.kh && !r7.cp && !r7.chi && r7.gocCon && /Tạo đơn/.test(r7.h), r7);
    if (process.env.CHUP) { const sh = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(process.env.CHUP, Buffer.from(sh.result.data, 'base64')); }
    // 8. (15/12) Chiết khấu cả đơn: gõ % / số tiền → chia từng dòng theo thành tiền (Σ = chiết khấu), tổng PO = tiền hàng − CK (+ VAT), sửa dòng cập nhật tại chỗ,
    //    gói Lưu có ck / ck_pt + ck, don_gia_ck từng dòng; xoá chiết khấu → cột ẩn, gói không còn phần CK; Excel có dòng Chiết khấu, TỔNG CỘNG = sau chiết khấu
    const r8 = await ev(`(async()=>{const d=await poDS();const p=d.po.filter(x=>(x.tien_te||'VND')==='VND'&&(x.dong||[]).filter(z=>+z.sl&&+z.don_gia).length>=3)[0];if(!p)return {loi:'không có PO VND đủ dòng'};
      await poForm(p.id);await new Promise(z=>setTimeout(z,600));const goc=poTienGoc(_po),R={po:p.so,goc};
      const o=$('#po-cko');if(!o)return {loi:'không thấy ô chiết khấu'};o.value='5%';o.dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>setTimeout(z,300));
      const pb=poPhanBo(_po),ck=poCk(_po),sumCk=pb.reduce((t,x)=>t+(x?x.ck:0),0),sauDong=_po.dong.reduce((t,x,i)=>t+(pb[i]?pb[i].dg*(+x.sl):0),0);
      R.pt={ck,muc:Math.round(goc*0.05),sumCk,lechDg:Math.abs(sauDong-(goc-ck)),cot:$('#modal .po-x').dataset.ck,tieuDe:$('#modal').textContent.includes('Giá sau CK'),
        tong:poTong(_po)===goc-ck+poThue(_po),sau:$('#po-sau')&&$('#po-sau').innerText,khung:$('#po-tong').innerText.includes('Chiết khấu cả đơn')};
      const bang=$('#modal .po-x'),i0=_po.dong.findIndex(x=>+x.sl&&+x.don_gia);poDong(i0,'sl',String(+_po.dong[i0].sl+1));await new Promise(z=>setTimeout(z,200));
      const pb2=poPhanBo(_po),ck2=poCk(_po);R.sua={cungBang:bang===$('#modal .po-x'),ck2,dung:Math.abs(ck2-Math.round(poTienGoc(_po)*0.05))<1,
        o:$('[data-po-dg="'+i0+'"]').innerText.includes('CK '+fmt(pb2[i0].ck)),tck:$('#po-ckv').innerText==='−'+fmt(ck2)};
      window._qaGoi=null;await poLuu();let g=window._qaGoi;R.goi1={ck:g&&g.ck,pt:g&&g.ck_pt,sum:g&&g.dong.reduce((t,x)=>t+(+x.ck||0),0),dg:g&&g.dong.filter(x=>x.don_gia_ck!=null).length,n:g&&g.dong.filter(x=>+x.sl&&+x.don_gia).length};
      // Excel
      const E=await napExcelJS();let blob=null;const c0=HTMLAnchorElement.prototype.click;HTMLAnchorElement.prototype.click=function(){if(/\\.xlsx$/.test(this.download||''))blob=this.href;else c0.call(this)};
      try{await poExcel();for(let k=0;k<60&&!blob;k++)await new Promise(z=>setTimeout(z,250))}finally{HTMLAnchorElement.prototype.click=c0}
      if(blob){const wb=new E.Workbook();await wb.xlsx.load(await (await fetch(blob)).arrayBuffer());const ws=wb.worksheets[0];let rC=0,rG=0;ws.eachRow((w,r)=>{const t=String(w.getCell(1).value||'');if(/^Chiết khấu/.test(t))rC=r;if(/^TỔNG CỘNG/.test(t))rG=r});
        const v=c=>{const x=ws.getCell(c).value;return x&&typeof x==='object'?x.result:x};R.excel={rC,ck:rC&&v('M'+rC),pt:rC&&v('L'+rC),tong:rG&&v('M'+rG),tongF:rG&&(ws.getCell('M'+rG).value||{}).formula,muc:poTong(_po)}}
      else R.excel={loi:'không bắt được file'};
      const o2=$('#po-cko');const tienCk=Math.round(poTienGoc(_po)/10);o2.value=fmt(tienCk);o2.dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>setTimeout(z,300));
      window._qaGoi=null;await poLuu();g=window._qaGoi;R.tien={muc:tienCk,ck:g&&g.ck,pt:g&&g.ck_pt,sum:g&&g.dong.reduce((t,x)=>t+(+x.ck||0),0)};
      $('#po-cko').value='';$('#po-cko').dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>setTimeout(z,300));
      window._qaGoi=null;await poLuu();g=window._qaGoi;R.bo={ck:g&&g.ck,coCk:g&&g.dong.some(x=>'ck' in x||'don_gia_ck' in x),cot:$('#modal .po-x').dataset.ck,tong:poTong(_po)===poTienGoc(_po)+poThue(_po)};
      return R})()`);
    ok('Chiết khấu cả đơn: chia từng dòng, tổng sau CK, sửa dòng cập nhật tại chỗ, gói Lưu + Excel đúng, xoá CK về như cũ',
      r8 && !r8.loi && r8.pt.ck === r8.pt.muc && r8.pt.sumCk === r8.pt.ck && r8.pt.lechDg < 1 && r8.pt.cot === '1' && r8.pt.tieuDe && r8.pt.tong && r8.pt.khung
      && r8.sua.cungBang && r8.sua.dung && r8.sua.o && r8.sua.tck && r8.goi1.pt === 5 && r8.goi1.sum === r8.goi1.ck && r8.goi1.dg === r8.goi1.n
      && r8.excel.ck === r8.goi1.ck && Math.abs(r8.excel.pt - 0.05) < 1e-9 && r8.excel.tong === r8.excel.muc
      && r8.tien.ck === r8.tien.muc && r8.tien.pt == null && r8.tien.sum === r8.tien.muc && r8.bo.ck == null && !r8.bo.coCk && r8.bo.cot === '0' && r8.bo.tong, r8);
    if (process.env.CHUP) { await ev(`(async()=>{const o=$('#po-cko');o.value='5%';o.dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>setTimeout(z,300));
        const t=$('#modal .po-x');t.scrollIntoView({block:'end'})})()`); await ngu(500);
      const s8 = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(process.env.CHUP.replace('.png', '-ck.png'), Buffer.from(s8.result.data, 'base64'));
      await ev(`(async()=>{const o=$('#po-cko');o.value='';o.dispatchEvent(new Event('change',{bubbles:true}));await new Promise(z=>setTimeout(z,300));$('#modal .po-x').scrollIntoView({block:'end'})})()`); await ngu(500);
      const s9 = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(process.env.CHUP.replace('.png', '-ko-ck.png'), Buffer.from(s9.result.data, 'base64')); }
    ok('Không có lỗi JS', true, await ev(`window._qaAlert||[]`));
  } catch (e) { kq.push(['LỖI', 'chạy test', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-po-va'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(r => console.log(r.join(' | ')));
  process.exit(kq.some(r => r[0] === 'LỖI') ? 1 : 0);
})();

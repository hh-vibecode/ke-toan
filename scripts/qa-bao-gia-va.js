// KIỂM BÁO GIÁ VÁ TẠI CHỖ + ẢNH (12/12/2026, kế toán: "vẫn bị nhảy chuột — fix ở hết các giao diện excel", "tick chọn sản phẩm tạo PO",
// "ảnh mờ", "ấn vào 1 số ảnh bị lỗi" InvalidJWT). Chrome/Edge headless, TK tạm, CHẶN mọi lệnh ghi. Mở báo giá NCC nhiều sản phẩm nhất, kiểm:
//  1. tick 1 dòng giữa bảng: cửa sổ không dựng lại (cùng nút), cuộn không đổi, ảnh không tải lại, thanh "Đã chọn 1" hiện
//  2. ô chọn tất cả → chọn đủ dòng đang hiện; Bỏ chọn
//  3. đang sửa 1 ô mà ảnh ký xong (vẽ lại ngầm) → ô đang gõ còn nguyên
//  4. link ảnh quá 4 phút → bấm ảnh: ký lại, khung xem mở, ← → chuyển ảnh, Esc đóng
//  5. Tạo PO từ 3 sản phẩm → form PO có 3 dòng, có ảnh
// Chạy: node scripts/qa-bao-gia-va.js — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const tk = await taoTam('tam-qa-bg-va', 'admin', ['*'], 'THỬ HỆ THỐNG báo giá vá');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qabgva-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=m=>{(window._qaAlert=window._qaAlert||[]).push(m)};window.confirm=()=>false;window.addEventListener('error',e=>{(window._qaLoi=window._qaLoi||[]).push(e.message)});</script>`));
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
    await ev(`(()=>{const o=rpc;window._rpcGoc=o;rpc=async(fn,a)=>{if(/^kt_(luu|xoa|them|gui|dat|ghi|dx_xu|bg_luu|bg_anh|bg_xoa|po_luu)/.test(fn))throw new Error('qa: chặn ghi');return o(fn,a)};const c=ctFn;window._qaKy=0;ctFn=async b=>{if(b.viec==='xem')window._qaKy++;if(b.viec==='tai_len')throw new Error('qa: chặn ghi');return c(b)}})()`);
    const mo = await ev(`(async()=>{const BG=await bgDS(),d={};BG.forEach(x=>d[x.ncc_id]=(d[x.ncc_id]||0)+(x.anh_ct?1:0));const nid=+Object.entries(d).sort((a,b)=>b[1]-a[1])[0][0];
      await nccDS();S.f.bg_n=null;await bgNcc(nid);for(let i=0;i<40&&!$$('#modal img.po-anh').length;i++)await new Promise(z=>setTimeout(z,300));await new Promise(z=>setTimeout(z,1500));
      return {nid,dong:$$('#modal tr').length,anh:$$('#modal img.po-anh').length,nhan:$$('#modal td .badge').length}})()`);
    if (!mo || mo.loi) throw new Error('không mở được báo giá ' + JSON.stringify(mo));
    ok('Mở báo giá NCC nhiều ảnh nhất: ảnh ký đủ (không còn nhãn "Ảnh" thay ảnh)', mo.anh > 200 && mo.nhan === 0, mo);
    const r0 = await ev(`(async()=>{await new Promise(z=>setTimeout(z,1500));const I=$$('#modal img.po-anh');return {tai:I.filter(i=>i.complete&&i.naturalWidth).length,tong:I.length}})()`);
    ok('Ảnh tải lười: chỉ tải ảnh trong tầm nhìn (không kéo cả 600 ảnh 1 lúc)', r0 && r0.tai > 0 && r0.tai < r0.tong / 2, r0);
    // 1. tick dòng giữa bảng
    const r1 = await ev(`(async()=>{const m=$('#modal'),B=m.firstElementChild;B.scrollTop=Math.round(B.scrollHeight/2);await new Promise(z=>setTimeout(z,200));
      const top=B.scrollTop,cb=[...m.querySelectorAll('td input[type=checkbox]')],c=cb[Math.floor(cb.length/2)],im=m.querySelector('img.po-anh');im._qa=1;B._qa=1;
      c.click();await new Promise(z=>setTimeout(z,400));const m2=$('#modal'),B2=m2.firstElementChild;
      return {cungKhung:B2._qa===1,cungO:c.isConnected&&c.checked,cuon:[top,B2.scrollTop],anhGiu:!!m2.querySelector('img.po-anh')._qa,thanh:(m2.querySelector('.bg-chon')||{}).innerText||''}})()`);
    ok('Tick 1 dòng: không dựng lại, cuộn giữ nguyên, ảnh không tải lại, thanh Đã chọn 1 hiện', r1 && r1.cungKhung && r1.cungO && r1.cuon[0] === r1.cuon[1] && r1.anhGiu && /Đã chọn 1 sản phẩm/.test(r1.thanh) && /Tạo PO từ 1/.test(r1.thanh), r1);
    const r1b = await ev(`(()=>{const b=$('#modal .bg-chon').getBoundingClientRect(),k=$('#modal').firstElementChild.getBoundingClientRect();return {day:Math.round(b.bottom),khung:Math.round(k.bottom)}})()`);
    ok('Thanh Tạo PO dính đáy cửa sổ khi đang cuộn giữa bảng', r1b && Math.abs(r1b.day - r1b.khung) <= 2, r1b);
    // 2. chọn tất cả / bỏ chọn
    const r2 = await ev(`(async()=>{const h=$('#modal tr.sk-nh input[type=checkbox]');h.click();await new Promise(z=>setTimeout(z,300));const n=S.f.bg_sel.length,hien=window._bgL.length,t=$('#modal .bg-chon').innerText;
      [...$$('#modal .bg-chon button')].find(b=>b.textContent==='Bỏ chọn').click();await new Promise(z=>setTimeout(z,300));return {n,hien,t:t.slice(0,40),sau:S.f.bg_sel.length,thanh:!!$('#modal .bg-chon'),dong:!!$('#modal .acts')}})()`);
    ok('Chọn tất cả = đủ dòng đang hiện; Bỏ chọn → về nút Đóng', r2 && r2.n === r2.hien && r2.sau === 0 && !r2.thanh && r2.dong, r2);
    // 3. đang sửa ô + vẽ lại ngầm
    const r3 = await ev(`(async()=>{const td=[...$$('#modal td[onclick^="bgSuaO"]')].find(t=>/'mau'/.test(t.getAttribute('onclick')));td.click();const i=td.querySelector('input');i.value='Màu đang gõ';i.dispatchEvent(new Event('input',{bubbles:true}));
      window._bgVe=1;bgVeSau();await bgNcc(S.f.bg_n);await new Promise(z=>setTimeout(z,300));const vanO=i.isConnected&&document.activeElement===i&&i.value==='Màu đang gõ';
      const e=new KeyboardEvent('keydown',{key:'Escape',bubbles:true});i.dispatchEvent(e);await new Promise(z=>setTimeout(z,300));return {vanO,huy:!$('#modal .bg-o')}})()`);
    ok('Đang gõ trong ô mà cửa sổ vẽ lại: ô + chữ + con trỏ còn nguyên', r3 && r3.vanO && r3.huy, r3);
    // 3b. sửa 1 ô giữa bảng rồi Enter (giả lập lưu thành công, không ghi) → cuộn + khung giữ nguyên
    const r3b = await ev(`(async()=>{const o=rpc;let goi=null;rpc=async(fn,a)=>{if(fn==='kt_bg_luu'){goi=a.p_dong;return a.p_dong.id}return o(fn,a)};const m=$('#modal'),B=m.firstElementChild;B.scrollTop=20000;await new Promise(z=>setTimeout(z,600));
      const td=[...m.querySelectorAll('td[onclick^="bgSuaO"]')].filter(t=>/'mau'/.test(t.getAttribute('onclick'))).find(t=>{const r=t.getBoundingClientRect();return r.top>250&&r.top<600});td.click();
      const i=td.querySelector('input'),top=B.scrollTop;i.value='Đỏ thử';i.dispatchEvent(new Event('input',{bubbles:true}));i.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}));
      const L=[];for(let k=0;k<30;k++){await new Promise(z=>setTimeout(z,100));L.push(B.scrollTop)}rpc=o;return {goi:!!goi&&goi.mau,top,lech:Math.max(...L.map(x=>Math.abs(x-top))),cungKhung:$('#modal').firstElementChild===B,conO:!!$('#modal .bg-o')}})()`);
    ok('Sửa ô + Enter: lưu đúng ô, màn hình không nhảy', r3b && r3b.goi === 'Đỏ thử' && r3b.lech === 0 && r3b.cungKhung && !r3b.conO, r3b);
    // 3c. rê chuột thật lên ảnh → ảnh to cạnh bên; rời ra → tắt
    const v = await ev(`(()=>{const i=[...$$('#modal img.po-anh')].find(x=>{const r=x.getBoundingClientRect();return r.top>200&&r.bottom<700});const r=i.getBoundingClientRect();return {x:r.left+20,y:r.top+30}})()`);
    await cdp('Input.dispatchMouseEvent', { type: 'mouseMoved', x: v.x, y: v.y }); await ngu(900);
    const h1 = await ev(`(()=>{const d=$('.anh-hv'),i=d&&d.querySelector('img'),r=d&&d.getBoundingClientRect();return d?{cao:Math.round(i.getBoundingClientRect().height),trong:r.top>=0&&r.bottom<=innerHeight&&r.right<=innerWidth}:null})()`);
    await cdp('Input.dispatchMouseEvent', { type: 'mouseMoved', x: 5, y: 5 }); await ngu(400);
    ok('Rê chuột lên ảnh: hiện ảnh to trong màn hình, rời chuột thì tắt', h1 && h1.cao >= 200 && h1.trong && !(await ev(`!!$('.anh-hv')`)), h1);
    // 4. link ảnh cũ → bấm ảnh
    const r4 = await ev(`(async()=>{Object.keys(ANH_LUC).forEach(k=>ANH_LUC[k]=0);const k0=window._qaKy,im=$$('#modal img.po-anh')[5],cu=im.src;im.click();
      for(let i=0;i<30&&window._qaKy===k0;i++)await new Promise(z=>setTimeout(z,200));await new Promise(z=>setTimeout(z,1500));const lb=$('.ct-lb'),a=lb&&lb.querySelector('img.lb-sp');
      const t1=lb&&lb.querySelector('.ct-lb-top span').innerText;document.dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight'}));await new Promise(z=>setTimeout(z,800));
      const t2=$('.ct-lb .ct-lb-top span').innerText,a2=$('.ct-lb img.lb-sp'),nw=a2&&a2.naturalWidth,h=a2&&a2.getBoundingClientRect().height;
      document.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}));await new Promise(z=>setTimeout(z,200));
      return {kyLai:window._qaKy>k0,moi:S.cache.bg_anh[+im.dataset.ct]!==cu,mo:!!a&&a.naturalWidth>0,t1,t2,nw,h:Math.round(h),dong:!$('.ct-lb')}})()`);
    ok('Link ảnh quá hạn: bấm ảnh ký lại link, khung xem mở ảnh to, → chuyển ảnh, Esc đóng', r4 && r4.kyLai && r4.moi && r4.mo && r4.t1 !== r4.t2 && r4.h > (r4.nw || 0) && r4.dong, r4);
    // 5. tạo PO từ 3 sản phẩm
    const r5 = await ev(`(async()=>{const cb=[...$$('#modal td input[type=checkbox]')].slice(0,3);for(const c of cb){c.click();await new Promise(z=>setTimeout(z,150))}
      [...$$('#modal .bg-chon button')].find(b=>/Tạo PO/.test(b.textContent)).click();for(let i=0;i<30&&!window._po;i++)await new Promise(z=>setTimeout(z,200));for(let i=0;i<75&&!($$('#modal img.po-anh').length&&$$('#modal img.po-anh').every(x=>x.complete&&x.naturalWidth));i++)await new Promise(z=>setTimeout(z,200));
      return {h:($('#modal h2')||{}).innerText,dong:window._po&&_po.dong.length,anh:$$('#modal img.po-anh').length,anhDung:$$('#modal img.po-anh').every(i=>i.naturalWidth>0)}})()`);
    ok('Tạo PO từ 3 sản phẩm tick: form PO 3 dòng, có ảnh', r5 && r5.dong === 3 && r5.anh >= 1 && r5.anhDung, r5);
    // 5b. thêm 3 sản phẩm vào PO có sẵn (NCC có PO đang mở + báo giá cùng tiền tệ); lưu giả lập, soi gói gửi đi
    await ev(`window._qaMo=async(nid,n)=>{closeModal();dong2();S.f.bg_n=null;S.f.bg_nq='';await bgNcc(nid);await new Promise(z=>setTimeout(z,500));for(const c of [...$$('#modal td input[type=checkbox]')].slice(0,n)){c.click();await new Promise(z=>setTimeout(z,150))}
      [...$$('#modal .bg-chon button')].find(b=>/PO có sẵn/.test(b.textContent)).click();for(let i=0;i<50&&!$('#modal2');i++)await new Promise(z=>setTimeout(z,200))};
      window._qaDoi=async id=>{for(let i=0;i<60&&!(window._po&&_po.id===id&&$('#modal .po-x'));i++)await new Promise(z=>setTimeout(z,200));await new Promise(z=>setTimeout(z,1200))};window._qaPoMo=p=>!p.la_mau&&!['huy','da_nhan','da_giao_khach'].includes(p.trang_thai);1`);
    const r5b = await ev(`(async()=>{const d=await poDS(true),BG=await bgDS(),mo=window._qaPoMo,p=d.po.find(p=>mo(p)&&(p.dong||[]).filter(poCo).length&&BG.filter(x=>+x.ncc_id===+p.ncc_id&&x.tien_te===p.tien_te).length>=3);
      if(!p)return {loi:'không có PO đang mở nào để thử'};const cu=JSON.stringify(p.dong.filter(poCo)),n0=p.dong.filter(poCo).length;await window._qaMo(+p.ncc_id,3);
      const so=[...$$('#modal2 tr.click')].map(t=>t.cells[0].innerText.trim()),dung=d.po.filter(x=>+x.ncc_id===+p.ncc_id&&mo(x)).map(x=>x.so),ck=$('#modal2 input[type=checkbox]');let tatCa=null;
      if(ck){ck.click();await new Promise(z=>setTimeout(z,400));tatCa=$$('#modal2 tr.click').length===d.po.filter(x=>+x.ncc_id===+p.ncc_id&&!x.la_mau&&x.trang_thai!=='huy').length}
      window._po=null;[...$$('#modal2 tr.click')].find(t=>t.cells[0].innerText.trim()===p.so).click();await window._qaDoi(p.id);
      const them=_po.dong.length-n0,tr=$('#modal [data-po-tt="'+n0+'"]'),b=tr&&tr.getBoundingClientRect(),o=rpc;let goi=null;rpc=async(fn,a)=>{if(fn==='kt_po_luu'){goi=a.p_dong;return goi.id}return o(fn,a)};await poLuu();rpc=o;
      return {ds:so.length===dung.length&&so.every(x=>dung.includes(x)),tatCa,n0,them,dong:goi&&goi.dong.length,giuCu:!!goi&&JSON.stringify(goi.dong.slice(0,n0))===cu,dungPO:!!goi&&goi.id===p.id&&goi.so===p.so&&goi.trang_thai===p.trang_thai,moiDung:!!goi&&goi.dong.slice(n0).every(x=>x.ten&&+x.sl===1),thay:!!b&&b.top>0&&b.bottom<innerHeight,dong2:!$('#modal2')}})()`);
    ok('Thêm sản phẩm vào PO có sẵn: chỉ PO đúng NCC, dòng cũ nguyên vẹn, lưu đúng PO, cuộn tới dòng mới', r5b && r5b.ds && r5b.tatCa !== false && r5b.them >= 1 && r5b.dong === r5b.n0 + r5b.them && r5b.giuCu && r5b.dungPO && r5b.moiDung && r5b.thay && r5b.dong2, r5b);
    // 5c. trùng + khác tiền tệ (giả lập PO máy chủ trả về)
    const r5c = await ev(`(async()=>{const d=await poDS(true),BG=await bgDS(),p=d.po.find(p=>window._qaPoMo(p)&&BG.filter(x=>+x.ncc_id===+p.ncc_id&&x.tien_te==='CNY'&&x.gia!=null).length>=3),o=rpc;
      const thu=async sua=>{rpc=async(fn,a)=>{const r=await o(fn,a);if(fn==='kt_po_ds')sua(r.po.find(x=>x.id===p.id));return r};window._qaAlert=[];await window._qaMo(+p.ncc_id,2);window._po=null;[...$$('#modal2 tr.click')].find(t=>t.cells[0].innerText.trim()===p.so).click();await window._qaDoi(p.id);rpc=o;return {al:window._qaAlert.join(),dong:JSON.parse(JSON.stringify(_po.dong))}};
      let x0=null;const a=await thu(q=>{q.tien_te='CNY';x0=x0||BG.find(x=>x.id===(S.f.bg_sel||[])[0]);q.dong=x0?[bgDongPO(x0,'CNY')]:[{}]}),b=await thu(q=>{q.tien_te='VND';q.dong=[{}]}),c=await thu(q=>{const x=BG.find(z=>z.id===(S.f.bg_sel||[])[0]);q.tien_te='CNY';q.dong=x?[{...bgDongPO(x,'CNY'),ma_tht:'SPTHU',ten:'Tên khác'}]:[{}];if(x)x.ma_tht='SPTHU'});S.cache.bg_d=null;window._qaAlert=[];closeModal();S.cache.po_d=null;
      return {ma:c.dong.length,baoMa:c.al,trung:a.dong.length,bao:a.al,te:b.dong.length,gia:b.dong.map(x=>x.don_gia),ghi:b.dong.map(x=>x.ghi_chu)}})()`);
    ok('Sản phẩm PO đã có: không thêm lại + báo; báo giá tệ vào PO tiền Việt: đơn giá trống, giá báo ở Ghi chú', r5c && r5c.ma === 3 && /trùng mã THT/.test(r5c.baoMa) && r5c.trung === 2 && /^1 sản phẩm đã có/.test(r5c.bao) && r5c.te === 2 && r5c.gia.every(x => x === null) && r5c.ghi.every(x => /Giá báo .* CNY/.test(x)), r5c);
    // 5d. xoá nhiều (14/12 kế toán "không xoá được báo giá để update cái mới"): tick 2 → Xoá 2 sản phẩm; Xoá cả báo giá → đủ mọi SP của NCC (giả lập, soi gói)
    const r5d = await ev(`(async()=>{const BG=await bgDS(true),d={};BG.forEach(x=>d[x.ncc_id]=(d[x.ncc_id]||0)+1);const nid=+Object.entries(d).sort((a,b)=>b[1]-a[1])[0][0],tong=d[nid];
      closeModal();dong2();S.f.bg_n=null;S.f.bg_nq='';await bgNcc(nid);await new Promise(z=>setTimeout(z,400));const o=rpc,cf=window.confirm,G=[];window.confirm=()=>true;rpc=async(fn,a)=>{if(fn==='kt_bg_xoa_ds'){G.push(a.p_ids);return a.p_ids.length}return o(fn,a)};
      const cb=[...$$('#modal td input[type=checkbox]')].slice(0,2),ten=cb.map(c=>+c.getAttribute('onchange').match(/bgChon\\((\\d+)/)[1]);for(const c of cb){c.click();await new Promise(z=>setTimeout(z,150))}
      const nut=[...$$('#modal .bg-chon button')].find(b=>/^Xoá 2 sản phẩm$/.test(b.textContent));nut&&nut.click();await new Promise(z=>setTimeout(z,1500));const sauChon=(S.f.bg_sel||[]).length;
      const het=[...$$('#modal button')].find(b=>b.textContent==='Xoá cả báo giá');het&&het.click();await new Promise(z=>setTimeout(z,1500));rpc=o;window.confirm=cf;closeModal();
      return {nut:!!nut,chon:G[0]&&G[0].length===2&&ten.every(i=>G[0].includes(i)),sauChon,het:!!het,tong,goiHet:G[1]&&G[1].length,dungNcc:!!G[1]&&G[1].every(i=>+(BG.find(x=>x.id===i)||{}).ncc_id===nid)}})()`);
    ok('Xoá nhiều: tick 2 → "Xoá 2 sản phẩm" gửi đúng 2 mã; "Xoá cả báo giá" gửi đủ mọi sản phẩm của NCC', r5d && r5d.nut && r5d.chon && r5d.sauChon === 0 && r5d.het && r5d.goiHet === r5d.tong && r5d.dungNcc, r5d);
    // 5e. gọi thật kt_bg_xoa_ds trên 2 dòng thử (ncc_id âm, không ai thấy) — dòng thử chèn + xoá hẳn bằng SQL ở ngoài
    if (process.env.QA_BG_IDS) {
      const r5e = await ev(`(async()=>{try{const k=await window._rpcGoc('kt_bg_xoa_ds',{p_ids:${JSON.stringify(process.env.QA_BG_IDS.split(',').map(Number))}});return {k}}catch(e){return {loi:e.message}}})()`);
      ok('Gọi thật kt_bg_xoa_ds với 2 dòng thử: xoá đúng 2', r5e && r5e.k === 2, r5e);
    }
    // 6. phiếu chi MỚI (chưa có mã) có ảnh chờ tải, cửa sổ vẽ lại → ô chứng từ và hàng đợi phải khớp nhau
    const r6 = await ev(`(async()=>{closeModal();await formChi();await new Promise(z=>setTimeout(z,1500));const o=()=>$('#modal .ct[data-bang="chi"]');if(!o())return {loi:'không thấy ô chứng từ'};
      CT_MOI.chi=[{uid:1,k:'chi:0',file:new File(['x'],'thu.png',{type:'image/png'}),tt:'moi',url:'data:image/gif;base64,R0lGODlhAQABAAAAACw='}];veLaiCT('chi',0);await new Promise(z=>setTimeout(z,300));const truoc=o().querySelectorAll('img').length;
      const h=$('#modal h2').textContent;await formChi();await new Promise(z=>setTimeout(z,1500));return {cungTieuDe:$('#modal h2').textContent===h,truoc,hien:o().querySelectorAll('img').length,doi:(CT_MOI.chi||[]).length,dangTai:/Đang tải chứng từ/.test(o().textContent)}})()`);
    ok('Phiếu mới vẽ lại: số ảnh hiện = số ảnh chờ tải (không hiện ảnh ma)', r6 && r6.truoc === 1 && r6.hien === r6.doi && !r6.dangTai, r6);
    ok('Không có lỗi JS / thông báo lỗi', !(await ev(`(window._qaLoi||[]).length`)) && !(await ev(`(window._qaAlert||[]).length`)), await ev(`[window._qaLoi||[],window._qaAlert||[]]`));
  } catch (e) { kq.push(['LỖI', 'chạy test', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-bg-va'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(r => console.log(r.join(' | ')));
  process.exit(kq.some(r => r[0] === 'LỖI') ? 1 : 0);
})();

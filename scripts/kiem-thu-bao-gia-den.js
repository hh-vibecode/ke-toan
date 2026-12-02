// KIỂM THỬ báo giá đèn: 2 cột Đã lắp đặt / Chưa lắp đặt (02/12/2026). Tài khoản TẠM + 2 NCC TẠM, xong dọn sạch. Monsieur Claude
// Tham số: 1 = thư mục ảnh chụp
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam'); const { sql } = require('./sql'); const tatTrinhDuyet = require('./tat-trinh-duyet');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', ANH = process.argv[2] || os.tmpdir();
const ngu = ms => new Promise(r => setTimeout(r, ms));
const TEN = 'THỬ HỆ THỐNG Báo giá đèn', NCC = 'THỬ HỆ THỐNG NCC đèn', NCC2 = 'THỬ HỆ THỐNG NCC tượng';
(async () => {
  const tk = await taoTam('tam-bgd', 'admin', ['*'], TEN);
  const nid = (await sql(`insert into kt_ncc (ten, loai, stk) values ('${NCC}', 'nuoc_ngoai', '{}') returning id`))[0].id;
  const nid2 = (await sql(`insert into kt_ncc (ten, loai, stk) values ('${NCC2}', 'nuoc_ngoai', '{}') returning id`))[0].id;
  await sql(`insert into kt_bao_gia (ncc_id, ncc_ten, ten, gia, gia_chua_lap, tien_te, ngay) values
    (${nid}, '${NCC}', 'Đèn THỬ A 5 bông', 1000, null, 'CNY', current_date), (${nid}, '${NCC}', 'Đèn THỬ B chưa lắp', null, 700, 'CNY', current_date),
    (${nid}, '${NCC}', 'Bát hương THỬ', 300, null, 'CNY', current_date), (${nid2}, '${NCC2}', 'Tượng THỬ', 500, null, 'CNY', current_date)`);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'bgkt-')), tep = path.join(dir, 'app.html');
  let html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  html = html.replace('<div id="app"></div>', `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});
    window.__qa=[];const __q=(k,m)=>window.__qa.push([k,String(m).slice(0,300)]);
    window.addEventListener('error',e=>__q('js',e.message+' @'+(e.lineno||'')));window.addEventListener('unhandledrejection',e=>__q('promise',(e.reason&&e.reason.message)||e.reason));
    window.alert=m=>__q('alert',m);window.confirm=()=>true;window.__blob=[];const __u=URL.createObjectURL;URL.createObjectURL=b=>{window.__blob.push(b);return __u(b)};</script>`);
  fs.writeFileSync(tep, html);
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1600,1000', 'about:blank'], { stdio: 'ignore' });
  let ws, dat = 0, tong = 0; const kq = (ok, ten, ct) => { tong++; if (ok) dat++; console.log((ok ? 'ĐẠT ' : 'TRƯỢT ') + ten + (ct ? ' — ' + ct : '')); };
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async (expr) => { const r = await cdp('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : undefined; };
    const chup = async ten => { const r = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(path.join(ANH, ten + '.png'), Buffer.from(r.result.data, 'base64')); };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#bg_nn' }); await ngu(8000);
    await ev(`go('bg_nn')`); await ngu(4000);

    // 1. NCC có đèn → 2 cột
    await ev(`bgNcc(${nid})`); await ngu(2500);
    const th = await ev(`[...document.querySelectorAll('#modal .bg-x tr.sk-cot th')].map(t=>t.textContent).join('|')`);
    kq(/Đã lắp đặt\|Chưa lắp đặt\|Ngày báo/.test(th), 'NCC có đèn: hiện 2 cột Đã lắp đặt · Chưa lắp đặt', th);
    const oB = await ev(`(()=>{const tr=[...document.querySelectorAll('#modal .bg-x tr')].find(t=>t.textContent.includes('Đèn THỬ B'));return [...tr.children].map(t=>t.textContent.trim()).slice(11,13).join('|')})()`);
    kq(/^—\|700/.test(oB), 'Đèn chỉ có giá chưa lắp: cột Đã lắp "—", cột Chưa lắp 700', oB);
    const oBH = await ev(`(()=>{const tr=[...document.querySelectorAll('#modal .bg-x tr')].find(t=>t.textContent.includes('Bát hương THỬ'));return tr.children[12].textContent.trim()})()`);
    kq(oBH === '', 'Sản phẩm không phải đèn: ô Chưa lắp để trống', JSON.stringify(oBH));
    await chup('bgd-1-bang');

    // 2. Sửa tại ô: bấm đúp ô Chưa lắp của Đèn A → gõ 850 → Enter
    await ev(`(()=>{const tr=[...document.querySelectorAll('#modal .bg-x tr')].find(t=>t.textContent.includes('Đèn THỬ A'));tr.children[12].dispatchEvent(new MouseEvent('dblclick',{bubbles:true}))})()`); await ngu(300);
    await ev(`(()=>{const i=document.querySelector('#modal .bg-o input');i.value='850';i.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}))})()`); await ngu(3000);
    const a = (await sql(`select gia, gia_chua_lap, lich_su from kt_bao_gia where ncc_id = ${nid} and ten = 'Đèn THỬ A 5 bông'`))[0];
    kq(+a.gia === 1000 && +a.gia_chua_lap === 850, 'Bấm đúp ô Chưa lắp → lưu 850, giữ giá đã lắp 1000', JSON.stringify(a));
    const oA = await ev(`(()=>{const tr=[...document.querySelectorAll('#modal .bg-x tr')].find(t=>t.textContent.includes('Đèn THỬ A'));return tr.children[11].textContent.trim()+'|'+tr.children[12].textContent.trim()})()`);
    kq(oA === '1.000|850', 'Vẽ lại: ô Đã lắp 1.000 (không hiện "trước" sai), ô Chưa lắp 850', oA);
    // sửa giá đã lắp → lịch sử + "trước"
    await ev(`(()=>{const tr=[...document.querySelectorAll('#modal .bg-x tr')].find(t=>t.textContent.includes('Đèn THỬ A'));tr.children[11].dispatchEvent(new MouseEvent('dblclick',{bubbles:true}))})()`); await ngu(300);
    await ev(`(()=>{const i=document.querySelector('#modal .bg-o input[name=gia]');i.value='1200';i.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',bubbles:true}))})()`); await ngu(3000);
    const a2 = (await sql(`select gia, gia_chua_lap from kt_bao_gia where ncc_id = ${nid} and ten = 'Đèn THỬ A 5 bông'`))[0];
    const oA2 = await ev(`(()=>{const tr=[...document.querySelectorAll('#modal .bg-x tr')].find(t=>t.textContent.includes('Đèn THỬ A'));return tr.children[11].textContent.trim()+'|'+tr.children[12].textContent.trim()})()`);
    kq(+a2.gia === 1200 && +a2.gia_chua_lap === 850 && /1\.200trước: 1\.000\|850$/.test(oA2), 'Sửa giá đã lắp 1200: chưa lắp giữ 850, "trước: 1.000" chỉ ở cột đã lắp', oA2);
    await chup('bgd-2-sua-o');

    // 3. Phiếu thêm SP: gõ tên có "đèn" → hiện ô chưa lắp; chỉ nhập giá chưa lắp vẫn lưu được
    await ev(`bgForm(null,${nid})`); await ngu(800);
    const an = await ev(`$('#bg-cl').style.display`);
    await ev(`(()=>{const f=$('#fbg'),t=f.querySelector('[name=ten]');t.value='Đèn THỬ C mới';t.dispatchEvent(new Event('input',{bubbles:true}));f.querySelector('[name=gia_chua_lap]').value='1.234';})()`);
    const hien = await ev(`$('#bg-cl').style.display+'|'+$('#bg-gia-l').textContent`);
    kq(an === 'none' && hien === '|Đơn giá đã lắp đặt', 'Phiếu: tên chưa có "đèn" ẩn ô chưa lắp; gõ "Đèn…" hiện ô + đổi nhãn', an + ' → ' + hien);
    await chup('bgd-3-phieu');
    await ev(`bgLuu(null,${nid})`); await ngu(3000);
    const c = (await sql(`select gia, gia_chua_lap from kt_bao_gia where ncc_id = ${nid} and ten = 'Đèn THỬ C mới'`))[0];
    kq(c && c.gia === null && +c.gia_chua_lap === 1234, 'Lưu SP đèn chỉ có giá chưa lắp (1.234)', JSON.stringify(c));

    // 4. Tạo PO từ đèn chỉ có giá chưa lắp → đơn giá = giá chưa lắp
    const bId = (await sql(`select id from kt_bao_gia where ncc_id = ${nid} and ten = 'Đèn THỬ B chưa lắp'`))[0].id;
    await ev(`bgDS(true)`); await ngu(1500);
    await ev(`S.f.bg_sel=[${bId}];bgTaoPO(${nid})`); await ngu(2500);
    const po = await ev(`JSON.stringify((window._po&&window._po.dong||[]).map(d=>[d.ten,d.don_gia,d.ghi_chu]))`);
    kq(/"Đèn THỬ B chưa lắp",700,"Giá chưa lắp đặt"/.test(po || ''), 'Tạo PO từ đèn chỉ có giá chưa lắp: đơn giá 700, ghi chú "Giá chưa lắp đặt"', po);
    await ev(`closeModal()`); await ngu(500);

    // 5. Excel tải xuống có 2 cột → tải lại lên đọc đúng
    await ev(`window.__blob=[];bgExcel(${nid})`); await ngu(5000);
    const xl = await ev(`(async()=>{const b=window.__blob.find(z=>z.type&&z.type.includes('spreadsheet'));if(!b)return 'không có file';const E=await napExcelJS(),wb=new E.Workbook();await wb.xlsx.load(await b.arrayBuffer());const w=wb.worksheets[0];
      window.__xl=new File([b],'thu.xlsx');return [11,12,13].map(c=>String(w.getCell(4,c).value).split('\\n')[0]).join('|')})()`);
    kq(xl === 'Đơn giá đã lắp đặt|Đơn giá chưa lắp đặt|Nhóm hàng', 'Excel NCC có đèn: cột Đơn giá đã lắp đặt · chưa lắp đặt', xl);
    await ev(`bgNhap(window.__xl,${nid})`); await ngu(2500);
    const nh = await ev(`JSON.stringify((window._bgN&&window._bgN.ds||[]).filter(x=>/Đèn/.test(x.ten)).map(x=>[x.ten,x.gia,x.gia_chua_lap]))`);
    kq(/"Đèn THỬ A 5 bông",1200,850/.test(nh || '') && /"Đèn THỬ C mới",null,1234/.test(nh || ''), 'Tải file đó lên lại: đọc đúng 2 giá', nh);
    await ev(`dong2()`); await ngu(300);

    // 6. NCC không có đèn → 1 cột Đơn giá như cũ
    await ev(`closeModal();bgNcc(${nid2})`); await ngu(2500);
    const th2 = await ev(`[...document.querySelectorAll('#modal .bg-x tr.sk-cot th')].map(t=>t.textContent).join('|')`);
    kq(/\|Đơn giá\|Ngày báo$/.test(th2) && !/lắp/.test(th2), 'NCC không có đèn: giữ 1 cột Đơn giá', th2);
    const loi = await ev(`window.__qa`); kq(!loi.length, 'Không có lỗi JS / alert', JSON.stringify(loi).slice(0, 400));
  } catch (e) { console.log('LỖI', e.message); }
  finally {
    try { ws && ws.close(); } catch (e) {} try { ed.kill(); } catch (e) {} await tatTrinhDuyet(dir);
    await sql(`delete from kt_bao_gia where ncc_id in (${nid}, ${nid2}); delete from kt_nhat_ky where nguoi = '${TEN}'; delete from kt_ncc where id in (${nid}, ${nid2})`).catch(e => console.log('dọn lỗi', e.message));
    await xoaTam('tam-bgd');
    const con = (await sql(`select (select count(*) from kt_bao_gia where ncc_id in (${nid}, ${nid2})) bg, (select count(*) from kt_ncc where id in (${nid}, ${nid2})) ncc`))[0];
    console.log(`\n${dat}/${tong} ĐẠT · dọn: còn ${con.bg} báo giá thử, ${con.ncc} NCC thử`);
  }
})();

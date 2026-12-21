// KIỂM GHI CHI PHÍ THẺ TỪ SAO KÊ (21/12/2026). Dữ liệu THỬ riêng (TK thẻ / TK ngân hàng thử ngừng dùng, kỳ sao kê thử, 1 khoản lịch thử),
// Chrome headless + TK tạm; xong XOÁ SẠCH và trả bảng gợi ý kt_the_goi_y về như cũ. Kiểm:
//  1. kỳ thẻ có nút "Ghi chi phí thẻ"; 2. dòng đã có phiếu trên TK thẻ → Đã có phiếu, không ghi; 3. FACEBK gợi ý chạy ads + Không tính P&L;
//  4. phí XLGD bằng đúng khoản gốc → cảnh báo; 5. sửa loại 1 dòng → dòng cùng nơi bán đổi theo; 6. dòng trả sao kê khớp phiếu ngân hàng;
//  7. ghi → đúng số phiếu, đúng TK thẻ / ngày / loại / đơn vị / không hạch toán; phiếu trả thẻ → loại 128 + không hạch toán;
//  8. lịch thanh toán "Trả bằng thẻ" tự ghi Đã thanh toán + sang kỳ sau; 9. app nhớ nơi bán mới; 10. ghi lại lần 2 không trùng; 11. Lịch: ẩn Tạo phiếu.
// Chạy: node scripts/qa-the-sao-ke.js — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam'); const { sql } = require('./sql');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const ANH = process.env.QA_ANH || path.join(os.tmpdir(), 'qa-the-sao-ke');
const SO = '9988776655';
async function don(G) {
  await sql(`delete from kt_nhat_ky where (bang = 'kt_chi' and dong_id in (select id from kt_chi where tai_khoan_id in (select id from kt_tai_khoan where ten like 'QA thử %')))
      or (bang = 'kt_lich_tt' and (du_lieu->>'id')::bigint in (select id from kt_lich_tt where khoan like 'ZZQA%'));
    delete from kt_lich_tt_tra where lich_id in (select id from kt_lich_tt where khoan like 'ZZQA%');
    delete from kt_the_goi_y where khoa like 'ZZQA%';
    update kt_the_goi_y set lich_id = null where lich_id in (select id from kt_lich_tt where khoan like 'ZZQA%');
    delete from kt_lich_tt where khoan like 'ZZQA%';
    delete from kt_chi where tai_khoan_id in (select id from kt_tai_khoan where ten like 'QA thử %');
    delete from kt_sao_ke where ky_id in (select id from kt_sao_ke_ky where tk_id in (select id from kt_tai_khoan where ten like 'QA thử %'));
    delete from kt_sao_ke_ky where tk_id in (select id from kt_tai_khoan where ten like 'QA thử %');
    delete from kt_tai_khoan where ten like 'QA thử %';`);
  if (G) for (const g of G) await sql(`update kt_the_goi_y set loai_id = ${g.loai_id ?? 'null'}, don_vi_id = ${g.don_vi_id ?? 'null'}, khong_hach_toan = ${g.khong_hach_toan},
      lich_id = ${g.lich_id ?? 'null'}, sua_boi = ${g.sua_boi ? `$q$${g.sua_boi}$q$` : 'null'}, sua_luc = '${g.sua_luc}' where khoa = $q$${g.khoa}$q$`);
}
(async () => {
  const G = await sql(`select * from kt_the_goi_y`); await don();
  const [the] = await sql(`insert into kt_tai_khoan (ten, loai, ton_dau, ngay_ton_dau, thu_tu, hoat_dong, thu_quy_chi) values ('QA thử thẻ ${SO}', 'the_tin_dung', 0, '2026-09-01', 999, false, false) returning id`);
  const [nh] = await sql(`insert into kt_tai_khoan (ten, loai, ton_dau, ngay_ton_dau, thu_tu, hoat_dong, thu_quy_chi) values ('QA thử ngân hàng', 'ngan_hang', 0, '2026-09-01', 999, false, false) returning id`);
  const [ky] = await sql(`insert into kt_sao_ke_ky (tk_id, tu, den, thong_tin, ten_file, nap_boi) values (${the.id}, '2026-12-01', '2026-12-31', '{"the":1,"so_tk":"${SO}","chu_tk":"QA"}', 'qa.xls', 'QA') returning id`);
  await sql(`insert into kt_sao_ke (ky_id, stt, ngay, no, co, noi_dung) values
    (${ky.id}, 1, '2026-12-05', 1111111, 0, 'PHI XLGD VND TAI DVCNT NUOC NGOAI'), (${ky.id}, 2, '2026-12-05', 1111111, 0, 'FACEBK *QATEST       Dublin       IRL'),
    (${ky.id}, 3, '2026-12-06', 222223, 0, 'ZZQA SHOP                HANOI        VNM'), (${ky.id}, 4, '2026-12-08', 333334, 0, 'ZZQA SHOP                HANOI        VNM'),
    (${ky.id}, 5, '2026-12-09', 444445, 0, 'ZZQA DACO'), (${ky.id}, 6, '2026-12-10', 0, 5555557, 'SME -Thanh Toan Sao Ke')`);
  await sql(`insert into kt_chi (nguoi_de_nghi, noi_dung, so_tien, ngay_tt, tai_khoan_id, loai_id, trang_thai, tao_boi) values
    ('QA', 'ZZQA DACO tự lập', 444445, '2026-12-07', ${the.id}, 109, 'da_tt', 'QA'), ('QA', 'ZZQA trả thẻ', 5555557, '2026-12-12', ${nh.id}, 86, 'da_tt', 'QA')`);
  const [lich] = await sql(`insert into kt_lich_tt (khoan, co_so, chu_ky, han_tu, han_den, tra_the, tao_boi) values ('ZZQA Lịch thẻ', 'QA', 1, '2026-12-01', '2026-12-10', ${the.id}, 'QA') returning id`);
  const tk = await taoTam('tam-qa-the', 'admin', ['*'], 'THỬ HỆ THỐNG thẻ sao kê');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qathe-')), tep = path.join(dir, 'app.html');
  fs.mkdirSync(ANH, { recursive: true });
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=m=>{(window._qaAlert=window._qaAlert||[]).push(m)};window.confirm=()=>true;window.addEventListener('error',e=>{(window._qaLoi=window._qaLoi||[]).push(e.message)})</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1500,950', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  const ok = (ten, dung, ct) => { kq.push([dung ? 'ĐẠT' : 'LỖI', ten, ct === undefined ? '' : JSON.stringify(ct)]); };
  try {
    let list; for (let i = 0; i < 100; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : (r.result && r.result.exceptionDetails ? { loi: r.result.exceptionDetails.exception && r.result.exceptionDetails.exception.description } : null); };
    const chup = async ten => { const r = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(path.join(ANH, ten), Buffer.from(r.result.data, 'base64')); };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#sao_ke_hd' }); await ngu(7000);
    const r1 = await ev(`(async()=>{S.tu='2026-12-01';S.den='2026-12-31';S.f.sk_ky=${ky.id};S.cache.sk_ds=null;await render();await new Promise(z=>setTimeout(z,1500));
      const sel=$('#page select');return {ky:S.f.sk_ky,nut:[...$$('#page button')].map(b=>b.textContent.trim()).filter(t=>/Ghi chi phí thẻ/.test(t)).length}})()`);
    ok('Kỳ sao kê thẻ có nút Ghi chi phí thẻ', r1 && r1.nut === 1, r1);
    await chup('1-trang-sao-ke.png');
    const r2 = await ev(`(async()=>{await theGhi(${ky.id});await new Promise(z=>setTimeout(z,600));const M=S.cache.the_M;
      return {chi:M.chi.map(o=>({nd:o.nd.slice(0,12),tt:o.tt,khoa:o.khoa,loai:o.loai_id,kht:o.kht,nghi:!!o.nghi})),tra:M.tra.map(t=>({pc:t.pc&&t.pc.nd,chon:t.chon})),lich:M.lich.length}})()`);
    const c = r2 && r2.chi || [], by = s => c.find(o => o.nd.startsWith(s)) || {};
    ok('Dòng đã có phiếu trên TK thẻ (cùng tiền, lệch 2 ngày) → Đã có phiếu', by('ZZQA DACO').tt === 'co', by('ZZQA DACO'));
    ok('FACEBK gợi ý Chi phí chạy ads + Không tính P&L', by('FACEBK').khoa === 'FACEBOOK' && +by('FACEBK').loai === 92 && by('FACEBK').kht, by('FACEBK'));
    ok('Phí XLGD bằng đúng khoản gốc → cảnh báo', by('PHI XLGD').nghi === true, by('PHI XLGD'));
    ok('Dòng trả sao kê khớp phiếu bên ngân hàng (tick sẵn)', r2.tra.length === 1 && /ZZQA trả thẻ/.test(r2.tra[0].pc || '') && r2.tra[0].chon === 1, r2.tra);
    ok('Lịch thanh toán trả bằng thẻ hiện để chọn', r2.lich === 1, r2.lich);
    const r3 = await ev(`(()=>{const M=S.cache.the_M,i=M.chi.findIndex(o=>o.nd.startsWith('ZZQA SHOP'));theDat('chi',i,'loai_id','107');theDat('chi',i,'don_vi_id','2');theDat('chi',i,'lich_id',String(${lich.id}));
      const L=M.chi.filter(o=>o.nd.startsWith('ZZQA SHOP'));return {L:L.map(o=>[o.loai_id,o.don_vi_id,String(o.lich_id)]),khoa:L[0].khoa,sel:$$('#modal select').length,chu:$('#modal .acts .muted').textContent}})()`);
    ok('Sửa loại / đơn vị 1 dòng → dòng cùng nơi bán đổi theo', r3 && r3.L.length === 2 && r3.L.every(x => x[0] === '107' && x[1] === '2'), r3);
    await chup('2-cua-so-ghi.png');
    const r4 = await ev(`(async()=>{await theLuu();await new Promise(z=>setTimeout(z,1500));return {alert:window._qaAlert||[],loi:window._qaLoi||[],tt:S.cache.the_M.chi.map(o=>o.tt)}})()`);
    ok('Bấm ghi không lỗi, mở lại thấy Đã ghi', r4 && !r4.alert.length && r4.tt.filter(t => t === 'da').length === 4, r4);
    await chup('3-sau-khi-ghi.png');
    const db = await sql(`select so_tien, ngay_tt, ngay_su_dung, tai_khoan_id, loai_id, loai_con_id, khong_hach_toan kht, phan_bo, trang_thai, nguon from kt_chi where ma_nguon like 'the:%' and tai_khoan_id = ${the.id} and not da_xoa order by ngay_tt, so_tien`);
    ok('Ghi đúng 4 phiếu đã thanh toán từ TK thẻ, ngày = ngày giao dịch', db.length === 4 && db.every(x => x.trang_thai === 'da_tt' && x.nguon === 'sao_ke_the' && x.ngay_tt === x.ngay_su_dung), db.map(x => [x.so_tien, x.ngay_tt]));
    const fb = db.filter(x => +x.so_tien === 1111111), shop = db.filter(x => +x.so_tien === 222223 || +x.so_tien === 333334);
    ok('FACEBK: loại con 92 + không hạch toán; phí XLGD: loại 79 tính P&L', fb.some(x => x.loai_con_id === 92 && x.kht) && fb.some(x => x.loai_con_id === 79 && !x.kht), fb);
    ok('Nơi bán mới: loại 107, phân bổ đơn vị 2 đúng số tiền', shop.length === 2 && shop.every(x => x.loai_con_id === 107 && x.phan_bo[0].don_vi_id === 2 && +x.phan_bo[0].so_tien === +x.so_tien), shop);
    const tra = await sql(`select loai_id, khong_hach_toan from kt_chi where noi_dung = 'ZZQA trả thẻ'`);
    ok('Phiếu trả thẻ bên ngân hàng → loại 128 + không hạch toán', tra[0].loai_id === 128 && tra[0].khong_hach_toan, tra);
    const lt = await sql(`select l.han_tu, (select count(*) from kt_lich_tt_tra t where t.lich_id = l.id) n from kt_lich_tt l where id = ${lich.id}`);
    ok('Lịch trả bằng thẻ tự ghi Đã thanh toán + sang kỳ sau', lt[0].han_tu === '2027-01-01' && +lt[0].n === 1, lt);
    const gy = await sql(`select loai_id, don_vi_id, lich_id from kt_the_goi_y where khoa = 'ZZQA SHOP'`);
    ok('App nhớ nơi bán mới (loại, đơn vị, lịch)', gy.length === 1 && gy[0].loai_id === 107 && gy[0].don_vi_id === 2 && +gy[0].lich_id === lich.id, gy);
    const r5 = await ev(`(async()=>{const sk=S.cache.the_D.dong.filter(r=>+r.no>0).map(r=>r.id);try{return await rpc('kt_the_ghi',{p_ky:${ky.id},p:{chi:sk.map(id=>({sk_id:id,loai_id:109})),tra:[]}})}catch(e){return {loi:e.message}}})()`);
    ok('Gửi ghi lần 2 cùng dòng → không tạo trùng', r5 && r5.chi === 1, r5);   // dòng ZZQA DACO (đã có phiếu tự lập, không mang mã sao kê) vẫn ghi được nếu cố gửi — trang không gửi dòng đó
    const r6 = await ev(`(async()=>{S.f.ltt_tab='dk';location.hash='#sap_tra';await new Promise(z=>setTimeout(z,2500));const tr=[...$$('#page tr')].find(t=>/ZZQA Lịch thẻ/.test(t.textContent));
      formLT(${lich.id});await new Promise(z=>setTimeout(z,300));const s=$('#f [name=tra_the]');return {pill:tr&&/Trả bằng thẻ/.test(tr.textContent),taoPhieu:tr&&/Tạo phiếu/.test(tr.textContent),chon:s&&s.value,opt:s&&[...s.options].map(o=>o.textContent)}})()`);
    ok('Lịch: khoản trả bằng thẻ hiện nhãn, không có nút Tạo phiếu; form có ô Trả bằng thẻ', r6 && r6.pill && !r6.taoPhieu && String(r6.chon) === String(the.id), r6);
    await chup('4-lich-form.png');
    const loi = await ev('window._qaLoi||[]'); ok('Không lỗi JS trên trang', !(loi || []).length, loi);
  } catch (e) { ok('Chạy kiểm', false, e.message); }
  finally {
    try { ws && ws.close(); } catch (e) {} try { ed.kill(); } catch (e) {}
    try { await ngu(500); require('./tat-trinh-duyet')(dir); } catch (e) {}
    await xoaTam('tam-qa-the'); await don(G);
    try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {}
    const sot = await sql(`select (select count(*) from kt_tai_khoan where ten like 'QA thử %') tk, (select count(*) from kt_lich_tt where khoan like 'ZZQA%') lich, (select count(*) from kt_the_goi_y where khoa like 'ZZQA%') gy`);
    for (const [a, b, c2] of kq) console.log(a, '·', b, c2 ? '· ' + c2.slice(0, 400) : '');
    console.log(`${kq.filter(x => x[0] === 'ĐẠT').length}/${kq.length} đạt · dọn sót: ${JSON.stringify(sot[0])} · ảnh: ${ANH}`);
  }
})();

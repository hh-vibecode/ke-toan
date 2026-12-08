// KIỂM BỘ LỌC TRANG DANH SÁCH (08/12/2026, anh: "mấy bộ lọc bên phiếu thu phiếu chi check hết chưa"). Edge headless, TK tạm, CHỈ ĐỌC.
// Lấy đúng danh sách sau lọc của trang (qua hàm xuất Excel S.cache.<trang>_xuat — giữ biến l), rồi kiểm:
//  (1) mỗi dòng đúng điều kiện lọc · (2) các lựa chọn của 1 ô lọc cộng lại = Tất cả (ô 1 giá trị) · (3) số trên tab = số dòng
//  (4) kỳ: cộng 12 tháng = cả năm · (5) cơ sở: mọi dòng thuộc cơ sở chọn · (6) ô tìm bỏ qua tab / bộ lọc · (7) thời gian vẽ lại (không gọi máy chủ).
// Chạy: Code.exe scripts/qa-loc.js [chi,thu] [YYYY-MM] — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
const DS = (process.argv[2] || 'chi,thu').split(','), THANG = process.argv[3] || '2026-11';
// điều kiện từng ô lọc (khoá S.f) → kiểm 1 dòng x với giá trị v
const DK = {
  tk: (x, v) => String(x.tai_khoan_id) === String(v), loai: (x, v) => String(x.loai_id) === String(v), bp: (x, v) => String(x.bo_phan_id) === String(v),
  dv: (x, v) => (x.phan_bo || []).some(p => String(p.don_vi_id) === String(v)), hdve: (x, v) => (x.hd_ve || '_') === v, ht: (x, v) => typeof htChi === 'function' ? htChi(x) === v : true,
  nguon: (x, v) => ['bo_sung', 'hoan_quy', 'tu_tru', 'claude', 'claude_soat'].includes(v) ? true : x.nguon === v,
};
const MOT = ['tk', 'loai', 'bp', 'hdve', 'ht'];   // ô 1 giá trị → các lựa chọn phải chia hết danh sách
(async () => {
  const tk = await taoTam('tam-qa-loc', 'admin', ['*'], 'THỬ HỆ THỐNG Kiểm lọc');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qaloc-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=()=>{};window.confirm=()=>false;</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1440,900', 'about:blank'], { stdio: 'ignore' });
  let ws; const out = []; let loi = 0; const ghi = (ok, s) => { if (!ok) loi++; out.push((ok ? '  ✓ ' : '  ✕ ') + s); };
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : { loi: JSON.stringify(r.result && r.result.exceptionDetails && (r.result.exceptionDetails.exception || {}).description || '').slice(0, 300) }; };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file:///' + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    await ev(`window.xuatCSV=(a,c,rows)=>{window.__r=rows};window.__rpc=0;(()=>{const o=rpc;rpc=async(...a)=>{window.__rpc++;return o(...a)}})();1`);
    for (const P of DS) {
      out.push(`\n■ ${P === 'chi' ? 'PHIẾU CHI' : 'PHIẾU THU'} · kỳ ${THANG}`);
      // đặt trạng thái gốc: mọi ô lọc trống, tab Tất cả, cơ sở + loại TK đủ
      const goc = `S.f.loc_cs=null;S.f.loc_tk=null;S.f.${P}_q='';S.f.${P}_tt='tat_ca';S.f.${P}_nhom='';['loai','tk','ht','hdve','bp','nguon','dv'].forEach(k=>S.f['${P}_'+k]='');`;
      const lay = async (lam, nhe) => { await ev(`window.__rpc=0;${lam};`); const t0 = Date.now(); await ev(`render()`); for (let i = 0; i < 40; i++) { const s = await ev(`(document.querySelector('#page')||{}).innerText?.slice(0,60)||''`); if (s && !/Đang (tải|tính)/.test(s)) break; await ngu(300); }
        const r = await ev(`(()=>{window.__r=null;const f=S.cache['${P}_xuat'];if(!f)return null;f();return (window.__r||[]).map(x=>({id:x.id,tt:x.trang_thai,tk:x.tai_khoan_id,loai:x.loai_id,bp:x.bo_phan_id,hd_ve:x.hd_ve,nguon:x.nguon,pb:(x.phan_bo||[]).map(p=>p.don_vi_id),dv:x.don_vi_id,st:+x.so_tien,ng:x.ngay_su_dung||x.ngay_de_nghi||x.ngay,ht:typeof htChi==='function'&&'${P}'==='chi'?htChi(x):null}))})()`);
        return { r, ms: Date.now() - t0, rpc: await ev('window.__rpc') }; };
      await ev(`chonKy('m:${THANG}');go('${P}')`); await ngu(5000);
      const tat = await lay(goc);
      if (!tat.r) { ghi(false, 'không lấy được danh sách'); continue; }
      ghi(true, `Tất cả: ${tat.r.length} phiếu · tổng ${tat.r.reduce((s, x) => s + x.st, 0).toLocaleString('vi')}`);
      // (3) tab trạng thái: số trên nút = số dòng; tab trạng thái đơn giản kiểm từng dòng
      const tabs = await ev(`[...document.querySelectorAll('#page [onclick*="S.f.${P}_tt="]')].map(b=>{const m=b.getAttribute('onclick').match(/S\\.f\\.${P}_tt='([a-z_]*)'/);const so=(b.innerText.match(/(\\d[\\d.]*)\\s*$/)||[])[1];return m?[m[1],b.innerText.trim().replace(/\\s+/g,' ').slice(0,40),so?+so.replace(/\\./g,''):null]:null}).filter(Boolean)`) || [];
      const TTD = { cho_duyet: ['cho_duyet'], cho_gd: ['cho_gd'], cho_tt: ['cho_tt'], da_tt: ['da_tt'], tu_choi: ['tu_choi', 'tu_choi_tt'], da_thu: ['da_duyet'], chua_thu: ['cho_duyet'] };
      const daThay = new Set();
      for (const [k, ten, so] of tabs) {
        if (daThay.has(k) || k === 'tat_ca' || k === 'cu_cho') continue; daThay.add(k);
        const x = await lay(goc + `S.f.${P}_tt='${k}';`);
        const sai = TTD[k] ? x.r.filter(z => !TTD[k].includes(z.tt)).length : 0;
        ghi((so == null || so === x.r.length) && !sai, `Tab "${ten}": ${x.r.length} dòng${so != null ? ' · số trên tab ' + so : ''}${sai ? ' · ' + sai + ' dòng SAI trạng thái' : ''} · ${x.ms} ms${x.rpc ? ' · gọi máy chủ ' + x.rpc : ''}`);
      }
      // (1)(2) ô lọc dạng chọn
      const sels = await ev(`[...document.querySelectorAll('#page select')].filter(s=>/S\\.f\\.${P}_[a-z]+=this\\.value/.test(s.getAttribute('onchange')||'')).map(s=>[(s.getAttribute('onchange').match(/S\\.f\\.${P}_([a-z]+)=/)||[])[1],[...s.options].map(o=>[o.value,o.text.slice(0,30)]).filter(o=>o[0])])`) || [];
      for (const [k, opts] of sels) {
        let cong = 0, sai = 0, cham = 0, goi = 0; const chi = [];
        for (const [v, t] of opts) {
          const x = await lay(goc + `S.f.${P}_${k}='${v}';`);
          const dk = DK[k], s = dk ? x.r.filter(z => !dk({ tai_khoan_id: z.tk, loai_id: z.loai, bo_phan_id: z.bp, hd_ve: z.hd_ve, nguon: z.nguon, phan_bo: z.pb.map(d => ({ don_vi_id: d })), __ht: z.ht }, v) && !(k === 'ht')).length : 0;
          const s2 = k === 'ht' ? x.r.filter(z => z.ht !== v).length : 0;
          sai += s + s2; cong += x.r.length; cham = Math.max(cham, x.ms); goi += x.rpc; if (s + s2) chi.push(`${t}: ${s + s2} dòng sai`);
        }
        const rong = MOT.includes(k) ? tat.r.filter(z => ({ tk: z.tk, loai: z.loai, bp: z.bp, hdve: 1, ht: z.ht })[k] == null || ({ tk: z.tk, loai: z.loai, bp: z.bp, hdve: 1, ht: z.ht })[k] === '').length : 0;
        const chia = !MOT.includes(k) || cong + rong === tat.r.length;
        ghi(!sai && chia, `Ô lọc "${k}" (${opts.length} lựa chọn): ${sai ? 'SAI ' + chi.join('; ') : 'mọi dòng đúng điều kiện'}${MOT.includes(k) ? ` · cộng các lựa chọn ${cong}${rong ? ' + ' + rong + ' dòng trống' : ''} ${chia ? '=' : '≠'} Tất cả ${tat.r.length}` : ''} · chậm nhất ${cham} ms${goi ? ' · gọi máy chủ ' + goi : ''}`);
      }
      // (5) cơ sở (menu trái)
      for (const cs of ['SD', 'HT', 'CT']) {
        const x = await lay(goc + `S.f.loc_cs=['${cs}'];`);
        const sai = await ev(`(()=>{const ids=new Set(${JSON.stringify(x.r.map(z => z.id))});return (S.cache.${P}||[]).filter(z=>ids.has(z.id)).filter(z=>${P === 'chi' ? `!(z.phan_bo||[]).some(p=>csCuaDV(p.don_vi_id)==='${cs}')` : `csCuaDV(z.don_vi_id)!=='${cs}'`}).length})()`);
        ghi(!sai, `Cơ sở ${cs}: ${x.r.length} dòng${sai ? ' · ' + sai + ' dòng KHÔNG thuộc cơ sở' : ' · đều thuộc cơ sở'} · ${x.ms} ms`);
      }
      // (4) kỳ: 12 tháng cộng lại = năm (tab Tất cả, không lọc)
      const nam = THANG.slice(0, 4); let cong = 0; const theo = [];
      for (let m = 1; m <= 12; m++) { const t = nam + '-' + String(m).padStart(2, '0'); await ev(`chonKy('m:${t}')`); await ngu(3500); const x = await lay(goc); cong += x.r.length; theo.push(m + ':' + x.r.length); }
      await ev(`chonKy('nam')`); await ngu(4500); const xn = await lay(goc);
      const ids = new Set(xn.r.map(z => z.id));
      ghi(cong === xn.r.length, `Kỳ: cộng 12 tháng ${cong} ${cong === xn.r.length ? '=' : '≠'} cả năm ${xn.r.length} (${theo.join(' ')})`);
      await ev(`chonKy('m:${THANG}')`); await ngu(4000);
      // (6) ô tìm: bỏ qua tab / bộ lọc, tìm mọi kỳ
      const mau = tat.r[0]; if (mau) { const q = (P === 'chi' ? 'PC' : 'PT') + String(mau.id).padStart(6, '0');
        const x = await lay(goc + `S.f.${P}_tt='da_tt';S.f.${P}_tk='-1';S.f.${P}_q='${q}';`);
        ghi(x.r.some(z => z.id === mau.id), `Ô tìm "${q}" khi đang lọc tab + tài khoản khác: ${x.r.length} dòng, ${x.r.some(z => z.id === mau.id) ? 'có' : 'KHÔNG có'} phiếu cần tìm`);
        await ev(goc); }
    }
  } catch (e) { out.push('LỖI MÁY KIỂM: ' + e.message); loi++; }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-loc'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  console.log(out.join('\n')); console.log(`\n${loi} điểm KHÔNG đạt`);
})();

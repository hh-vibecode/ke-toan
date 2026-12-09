// RÀ BỘ LỌC TOÀN APP (09/12/2026, anh: "xem lại filter hết đi ... hôm qua mà m sót nhiều thế, chỗ công nợ khách hàng cũng chưa thấy sửa filter").
// Hôm qua chỉ kiểm ô kỳ (qa-ky) + Phiếu chi / thu (qa-loc) → sót bộ lọc nhanh thanh trái, ô chọn trong từng trang. Công cụ này, MỌI trang trong menu:
//  (1) ô kỳ trên cùng: T10 / T11 / Năm → nội dung có đổi không · (2) ô cơ sở: hiện không, chọn 1 cơ sở có đổi không
//  (3) bộ lọc nhanh thanh trái: bỏ tick từng ô → trang có đổi không · (4) từng ô chọn / ô ngày / ô tìm trong trang (ô lọc): thử từng lựa chọn → đổi không, lỗi không
// TK tạm (admin), CHẶN mọi lệnh ghi (như ra-nut.js). Chạy: node scripts/qa-loc-toan-app.js [file.json] [trang1,trang2] — Monsieur Claude
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam'); const tatTrinhDuyet = require('./tat-trinh-duyet');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const OUT = process.argv[2] || path.join(os.tmpdir(), 'qa-loc-toan-app.json'), CHI = (process.argv[3] || '').split(',').filter(Boolean);
const ngu = ms => new Promise(r => setTimeout(r, ms));
const GHI = 'lap,tra_ho,luu,xoa,gui,duyet,gan,chot,khoa,them,sua,tao,chay,ghi,keo,nap,nhap,upsert,reset,doi_mk,dang_xuat,danh_dau,xac_nhan,tu_choi,xu_ly,dong_bo,cap_nhat,bao_kq,doc_chuong,da_doc,ap_dung,khong_can,bo_qua,tai_len,dat_lai,mo_lai,phan_hoi,dang_xem,hoan_tac,bo_gan,tach,gop,chuyen,xac,dong_y,ket_thuc,huy,ghep,day,nhac,danh_gia,doi', CHO = 'kt_po_gia_nhap';
(async () => {
  const tk = await taoTam('tam-qa-loc-all', 'admin', ['*'], 'THỬ HỆ THỐNG Rà bộ lọc');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qaloctoan-')), tep = path.join(dir, 'app.html');
  let html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  html = html.replace('<div id="app"></div>', `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});
    window.__qa=[];window.__pend=0;const __q=(k,m)=>window.__qa.push([k,String(m).slice(0,240)]);
    window.addEventListener('error',e=>__q('js',e.message+' @'+(e.lineno||'')));window.addEventListener('unhandledrejection',e=>{const m=(e.reason&&e.reason.message)||String(e.reason);if(!/CHẶN GHI/.test(m))__q('promise',m)});
    window.alert=m=>{if(!/CHẶN GHI/.test(String(m)))__q('alert',m)};window.confirm=()=>false;window.prompt=()=>null;window.open=()=>null;HTMLAnchorElement.prototype.click=function(){};
    const GH='${GHI}'.split(','),CH='${CHO}'.split(','),laGhi=n=>!CH.includes(n)&&!/^kt_doi_soat/.test(n)&&GH.some(v=>('_'+n+'_').includes('_'+v+'_'));
    const __f=window.fetch;window.fetch=async(u,o)=>{const s=String(u);
      if(o&&o.method&&o.method!=='GET'){const m=s.match(/rest\\/v1\\/rpc\\/([a-z0-9_]+)/);if(m&&laGhi(m[1]))throw new Error('CHẶN GHI '+m[1]);
        if(/functions\\/v1\\//.test(s)){let v='';try{v=JSON.parse(o.body).viec||''}catch(e){}if(!/^(xem|xem_dx|mau|ds)$/.test(v)&&!/kt-bao-cao-nang/.test(s))throw new Error('CHẶN GHI edge')}
        if(/rest\\/v1\\/(?!rpc)/.test(s))throw new Error('CHẶN GHI rest')}
      window.__pend++;try{return await __f(u,o)}finally{window.__pend--}};</script>`);
  fs.writeFileSync(tep, html);
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1600,1000', 'about:blank'], { stdio: 'ignore' });
  let ws; const KQ = [];
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async (expr, to = 30000) => { const r = await Promise.race([cdp('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }), ngu(to).then(() => ({ result: { result: { value: '__treo' } } }))]); return r.result && r.result.result ? r.result.result.value : undefined; };
    const yen = async (max = 20000) => { const t = Date.now(); let ok = 0; while (Date.now() - t < max) { await ngu(150); const v = await ev(`window.__pend===0&&!/Đang tải|Đang tính|Đang kiểm/.test(($('#page')||{}).innerText||'')`); ok = v ? ok + 1 : 0; if (ok >= 3) return true; } return false; };
    const txt = () => ev(`($('#page')||{}).innerText||''`);
    await cdp('Page.enable'); await cdp('Runtime.enable'); await cdp('Browser.setDownloadBehavior', { behavior: 'deny' }).catch(() => {});
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(8000); await yen();
    const trang = await ev(`Object.entries(PAGES).filter(([k,v])=>v.nv&&coXem(k)).map(([k,v])=>[k,v.ten])`);
    const DS = trang.filter(([k]) => !CHI.length || CHI.includes(k));
    for (const [k, ten] of DS) {
      const r = { k, ten, ky: '', cs: '', sb: [], o: [], loi: [] };
      await ev(`window.__qa=[];closeModal&&closeModal();S.f.loc_cs=null;S.f.loc_tk=null;S.f.loc_nhom=null;S.f.loc_ttno=null;chonKy('m:2026-11');go('${k}')`); await yen();
      const A = await txt(); r.dem = (A.match(/(\d[\d.]*)\s*\/\s*(\d[\d.]*)\s*dòng|Tổng\s+(\d[\d.]*)/) || [''])[0];
      // (1) kỳ (ô kỳ ẩn ở trang không theo ngày → ghi "ẩn")
      if (await ev(`(()=>{const e=document.querySelector('.hd .hd-ky');return !e||e.style.display==='none'})()`)) r.ky = 'ẩn'; else {
      await ev(`chonKy('m:2026-10')`); await yen(); const B = await txt();
      await ev(`chonKy('nam')`); await yen(30000); const C = await txt();
      await ev(`chonKy('m:2026-11')`); await yen();
      r.ky = (A !== B ? 'đổi theo tháng' : 'KHÔNG đổi theo tháng') + ' · ' + (A !== C ? 'đổi theo năm' : 'KHÔNG đổi theo năm'); }
      // (2) cơ sở
      const csHien = await ev(`(()=>{const d=document.querySelector('.hd-csd');return !!d&&d.style.display!=='none'})()`);
      if (csHien) { await ev(`csChon('CT')`); await yen(); const D = await txt(); await ev(`csChon(null)`); await ev(`document.querySelectorAll('.open').forEach(e=>e.classList.remove('open'))`); await yen(); r.cs = A !== D ? 'đổi' : 'KHÔNG đổi'; } else r.cs = 'ẩn';
      // (3) bộ lọc nhanh thanh trái
      const sb = await ev(`[...document.querySelectorAll('.sb-loc input[type=checkbox]')].map(c=>(c.closest('label')||{}).innerText.trim())`) || [];
      for (let i = 0; i < sb.length; i++) {
        const T0 = await txt();
        await ev(`(()=>{const c=[...document.querySelectorAll('.sb-loc input[type=checkbox]')][${i}];if(c){c.checked=!c.checked;c.dispatchEvent(new Event('change',{bubbles:true}))}})()`); await yen();
        const T1 = await txt(); r.sb.push([sb[i], T0 !== T1 ? 'đổi' : 'KHÔNG đổi']);
        await ev(`S.f.loc_cs=null;S.f.loc_tk=null;S.f.loc_nhom=null;S.f.loc_ttno=null;shell()`); await yen();
      }
      // (4) ô lọc trong trang: select có onchange gắn S.f / render (không phải ô nhập liệu của form), ô ngày, ô tìm
      const goc = await ev(`JSON.stringify(S.f)`);
      const ctl = await ev(`(()=>{const P=$('#page');const L=[...P.querySelectorAll('select,input[type=date],input[type=month],input[type=search]')].filter(e=>e.offsetParent&&!e.closest('#modal,#modal2,tr.click,.m-pn,form,.form')&&/S\\.f|render|loc|chonKy|go\\(/i.test((e.getAttribute('onchange')||'')+(e.getAttribute('oninput')||'')));
        window.__ctl=L;return L.map((e,i)=>{const lb=(e.closest('.m-f,label,.f')||{}).innerText||'';return {i,tag:e.tagName,type:e.type,nhan:(lb.split('\\n')[0]||e.placeholder||'').trim().slice(0,40),opts:e.tagName==='SELECT'?[...e.options].map(o=>o.text.trim().slice(0,30)):null,oc:((e.getAttribute('onchange')||'')+(e.getAttribute('oninput')||'')).slice(0,90)}})})()`) || [];
      for (const c of ctl) {
        const thu = [];
        const lam = c.tag === 'SELECT' ? c.opts.map((_, j) => j).slice(0, 8) : c.type === 'search' ? ['zzzz-khong-co'] : c.type === 'month' ? ['2026-10'] : ['2026-11-15'];
        for (const v of lam) {
          await ev(`S.f=JSON.parse(${JSON.stringify(goc)});render()`); await yen();   // mỗi lựa chọn thử từ trạng thái gốc
          const T0 = await txt();
          const ok = await ev(`(()=>{const P=$('#page');const L=[...P.querySelectorAll('select,input[type=date],input[type=month],input[type=search]')].filter(e=>e.offsetParent&&!e.closest('#modal,#modal2,tr.click,.m-pn,form,.form')&&/S\\.f|render|loc|chonKy|go\\(/i.test((e.getAttribute('onchange')||'')+(e.getAttribute('oninput')||'')));
            const e=L[${c.i}];if(!e)return false;if(e.tagName==='SELECT'){if(e.selectedIndex===${typeof v === 'number' ? v : -1})return 'dang';e.selectedIndex=${typeof v === 'number' ? v : 0}}else e.value=${JSON.stringify(String(v))};
            e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));return true})()`);
          if (ok === 'dang') continue; if (!ok) { thu.push([String(v), 'mất ô']); break; }
          await yen(); const T1 = await txt(); const q = await ev(`window.__qa.splice(0)`) || [];
          thu.push([typeof v === 'number' ? c.opts[v] : String(v), q.length ? 'LỖI ' + q.map(z => z.join(' ')).join(' | ') : T0 !== T1 ? 'đổi' : 'KHÔNG đổi', (T1.match(/(\d[\d.]*)\s*\/\s*(\d[\d.]*)\s*dòng|Tổng\s+(\d[\d.]*)/) || [''])[0]]);
        }
        r.o.push({ nhan: c.nhan, tag: c.tag, type: c.type, oc: c.oc, thu });
        await ev(`S.f=JSON.parse(${JSON.stringify(goc)});render()`); await yen();
      }
      r.loi = await ev(`window.__qa.splice(0)`) || [];
      KQ.push(r); fs.writeFileSync(OUT, JSON.stringify(KQ, null, 1));
      const chet = r.o.filter(o => o.thu.length && o.thu.every(t => t[1] === 'KHÔNG đổi')).map(o => o.nhan || o.oc.slice(0, 30));
      const loiO = r.o.filter(o => o.thu.some(t => /^LỖI/.test(t[1]))).map(o => o.nhan);
      const sbChet = r.sb.filter(s => s[1] !== 'đổi').map(s => s[0]);
      console.log(`${k} (${ten}) · kỳ: ${r.ky} · cơ sở: ${r.cs}${r.sb.length ? ` · thanh trái ${r.sb.length} ô${sbChet.length ? ' (KHÔNG tác dụng: ' + sbChet.join(', ') + ')' : ''}` : ''} · ô lọc ${r.o.length}${chet.length ? ' (KHÔNG tác dụng: ' + chet.join(', ') + ')' : ''}${loiO.length ? ' · LỖI: ' + loiO.join(', ') : ''}${r.loi.length ? ' · lỗi trang ' + JSON.stringify(r.loi).slice(0, 160) : ''}`);
    }
  } catch (e) { console.log('LỖI MÁY ĐO', e.message); }
  finally { try { ws && ws.close(); } catch (e) {} try { ed.kill(); } catch (e) {} await tatTrinhDuyet(dir); await xoaTam('tam-qa-loc-all'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} console.log('xong · kết quả', OUT); }
})();

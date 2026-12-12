// ĐO "NHẢY MÀN HÌNH" KHI GÕ (08/12/2026, kế toán: "các nút thao tác khi đánh thông tin vào cứ bị nhảy màn hình"; anh: "trải nghiệm người dùng làm kĩ").
// Edge headless, TK tạm, KHÔNG LƯU: mở form (PO, phiếu chi, phiếu thu…), cuộn giữa chừng, gõ vào từng ô nhập rồi rời ô (như người dùng bấm sang ô khác),
// ghi: vị trí cuộn của mọi vùng cuộn trước / sau, ô đang gõ còn con trỏ không, cửa sổ có bị vẽ lại không. Chạy: Code.exe scripts/qa-nhay-man.js
const fs = require('fs'), os = require('os'), path = require('path'), { spawn } = require('child_process');
const { taoTam, xoaTam } = require('./tk-tam');
const EDGE = process.platform === 'darwin' ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const ngu = ms => new Promise(r => setTimeout(r, ms));
// [tên, trang, lệnh mở form]
const CHI = process.argv[2] ? process.argv[2].split(',') : null;
const FORM0 = [
  ['PO nội địa (mới)', 'po_nd', "poForm(null,{loai:'noi_dia',dong:Array.from({length:12},(_,i)=>({ten:'Hàng thử '+i,sl:1,don_gia:1000}))})"],
  ['PO có sẵn', 'po_nd', "poDS().then(d=>poForm(d.po[0].id))"],
  ['Phiếu chi mới', 'chi', 'formChi()'],
  ['Phiếu thu mới', 'thu', 'formThu()'],
  ['Điều chuyển mới', 'dieu_chuyen', 'formDC()'],
  ['Báo giá NCC', 'bg_nd', 'bgForm()'],
  ['Thanh toán trung gian', 'tt_nn', 'ttForm()'],
  ['NCC mới', 'ncc_noi', 'formNCC()'],
  ['Vay mới', 'vay', 'formVay()'],
  ['Tạm ứng mới', 'tam_ung', 'formTU()'],
  ['Hồ sơ NK có sẵn', 'lo_nk', "rpc('kt_ds_lo_nk',{}).then(d=>lnkMo((d.lo||d)[0].id)).catch(()=>{})"],
];
const FORM = CHI ? FORM0.filter(f => CHI.some(c => f[0].includes(c))) : FORM0;
(async () => {
  const tk = await taoTam('tam-qa-nhay', 'admin', ['*'], 'THỬ HỆ THỐNG Đo nhảy');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'qanhay-')), tep = path.join(dir, 'app.html');
  fs.writeFileSync(tep, fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8').replace('<div id="app"></div>',
    `<div id="app"></div><script>sessionStorage.setItem("kt_phien",${JSON.stringify(tk.phien)});window.alert=()=>{};window.confirm=()=>false;</script>`));
  const port = 9300 + Math.floor(Math.random() * 500);
  const ed = spawn(EDGE, ['--headless=new', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}/ud`, '--window-size=1440,900', 'about:blank'], { stdio: 'ignore' });
  let ws; const kq = [];
  try {
    let list; for (let i = 0; i < 40; i++) { try { list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); if (list.find(t => t.type === 'page')) break; } catch (e) {} await ngu(300); }
    ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const cho = new Map(); ws.onmessage = m => { const j = JSON.parse(m.data); if (j.id && cho.has(j.id)) { cho.get(j.id)(j); cho.delete(j.id); } };
    const cdp = (method, params = {}) => new Promise(r => { const id = ++n; cho.set(id, r); ws.send(JSON.stringify({ id, method, params })); });
    const ev = async e => { const r = await cdp('Runtime.evaluate', { expression: e, awaitPromise: true, returnByValue: true }); return r.result && r.result.result ? r.result.result.value : (r.result && r.result.exceptionDetails ? { loi: r.result.exceptionDetails.text } : undefined); };
    await cdp('Page.enable'); await cdp('Runtime.enable');
    await cdp('Page.navigate', { url: 'file://' + (tep.startsWith('/') ? '' : '/') + tep.replace(/\\/g, '/') + '#tong_quan' }); await ngu(7000);
    // chặn mọi lệnh GHI (không lưu gì): rpc kt_luu_*/kt_xoa_* trả lỗi
    await ev(`(()=>{const o=rpc;rpc=async(fn,...a)=>{if(/^kt_(luu|xoa|them|gui|dat|ghi)/.test(fn))throw new Error('qa: chặn ghi');return o(fn,...a)}})()`);
    for (const [ten, trang, mo] of FORM) {
      await ev(`go('${trang}')`); await ngu(3500);
      await ev(`(async()=>{try{await (${mo})}catch(e){}})()`); await ngu(2500);
      const co = await ev(`!!document.querySelector('#modal')`); if (!co) { kq.push([ten, 'không mở được form']); continue; }
      const soO = await ev(`document.querySelectorAll('#modal input:not([type=file]):not([type=checkbox]):not([type=radio]):not([type=hidden]):not([disabled]):not([readonly]),#modal textarea:not([disabled])').length`);
      let nhay = 0, matTro = 0, veLai = 0, thu = 0; const vd = [], vl = [];
      for (let i = 0; i < Math.min(soO, 40); i++) {
        const r = await ev(`(async()=>{const m=document.querySelector('#modal');const O=[...m.querySelectorAll('input:not([type=file]):not([type=checkbox]):not([type=radio]):not([type=hidden]):not([disabled]):not([readonly]),textarea:not([disabled])')];const o=O[${i}];if(!o)return null;
          const vung=()=>[m.firstElementChild,...m.querySelectorAll('.scroll,[style*=overflow]')].map(e=>e.scrollTop+'/'+e.scrollLeft).join(',')+'|'+Math.round(window.scrollY);
          // cuộn sao cho ô nằm giữa khung (như người dùng đang làm ở giữa form)
          o.scrollIntoView({block:'center'});await new Promise(z=>setTimeout(z,60));
          const vt0=Math.round(o.getBoundingClientRect().top),cu=m.firstElementChild;o.dataset.qa='1';
          const ten=(o.getAttribute('onchange')||'').split('(')[0].slice(0,12)+':'+(((o.getAttribute('onchange')||'').match(/'([a-z_]+)'/)||[])[1]||(o.closest('label')||{}).innerText||('ô '+${i}));
          o.focus();const gt=o.type==='date'?'2026-12-01':o.type==='number'||/so|sl|gia|tien/.test(o.getAttribute('onchange')||'')?'12':(o.value||'')+'x';
          o.value=gt;o.dispatchEvent(new Event('input',{bubbles:true}));
          // rời ô sang ô kế tiếp (Tab) như người dùng
          const ke=O[${i}+1];document.dispatchEvent(new KeyboardEvent('keydown',{key:'Tab',bubbles:true}));o.dispatchEvent(new Event('change',{bubbles:true}));o.blur();if(ke&&ke.isConnected)ke.focus({preventScroll:true});
          await new Promise(z=>setTimeout(z,450));
          const m2=document.querySelector('#modal');const moi=!o.isConnected;const o2=moi?m2&&m2.querySelector('[data-qa]'):o;
          const cung=m2&&[...m2.querySelectorAll('input:not([type=file]):not([type=checkbox]):not([type=radio]):not([type=hidden]):not([disabled]):not([readonly]),textarea:not([disabled])')][${i}];
          const vt1=cung?Math.round(cung.getBoundingClientRect().top):null;
          const a=document.activeElement,dungO=m2&&a&&m2.contains(a)&&a!==document.body;
          if(o.dataset)delete o.dataset.qa;
          return {ten:String(ten).trim().slice(0,30),veLai:moi,lech:vt1==null?null:vt1-vt0,dungO}})()`);
        if (!r || r.loi) continue; thu++;
        if (r.veLai) { veLai++; if (vl.length < 8) vl.push(r.ten); } if (r.lech != null && Math.abs(r.lech) > 4) { nhay++; if (vd.length < 5) vd.push(r.ten + ' (' + r.lech + 'px)'); } if (!r.dungO) { matTro++; if (vl.length < 8) vl.push('mất trỏ ' + r.ten); }
      }
      kq.push([ten, `${thu} ô thử · vẽ lại cả form ${veLai} lần · NHẢY ${nhay} ô · mất con trỏ ${matTro} ô${vd.length ? ' · vd: ' + vd.join('; ') : ''}${vl.length ? ' · vẽ lại khi sửa: ' + vl.join(', ') : ''}`]);
      await ev(`typeof closeModal==='function'&&closeModal(1)`); await ngu(500);
    }
  } catch (e) { kq.push(['MÁY ĐO', e.message]); }
  finally { try { ws && ws.close(); } catch (e) {} ed.kill(); require('./tat-trinh-duyet')(dir); await xoaTam('tam-qa-nhay'); try { fs.rmSync(dir, { recursive: true, force: true }); } catch (e) {} }
  kq.forEach(([a, b]) => console.log(a + ': ' + b));
})();

const {docXlsx}=require('/Users/hoanghai/Desktop/#ke-toan/scripts/doc-xlsx.js');
const S=process.argv[2],out=[];
const num=v=>{if(v==null||v==='')return null;v=String(v).trim();if(/^-?\d+(\.\d+)?(E[+-]?\d+)?$/i.test(v))return +v;const t=v.replace(/\./g,'').replace(',', '.');return isFinite(+t)&&t!==''?+t:null};
const ngay=(v,th)=>{if(v==null)return '';v=String(v).trim();if(/^\d{5}(\.\d+)?$/.test(v)){const d=new Date(Date.UTC(1899,11,30)+Math.floor(+v)*864e5);return d.toISOString().slice(0,10)}
  const m=v.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})/);if(m){return `${m[3]}-${m[2].padStart(2,'0')}-${m[1].padStart(2,'0')}`}return ''};
for(let t=1;t<=8;t++){const x=docXlsx(`${S}/cp/T${t}.xlsx`),th=`2026-${String(t).padStart(2,'0')}`;
 for(const sh of x.sheets){const n=sh.name.toUpperCase();
  if(/RIÊNG/.test(n)){const d=x.load(sh);const H={};for(const [k,v] of Object.entries(d[1]||{})){const u=String(v).toUpperCase();if(/NGÀY THANH/.test(u))H.ntt=k;else if(/ĐƠN VỊ/.test(u))H.dv=k;else if(/NỘI DUNG/.test(u))H.nd=k;else if(/SỬ DỤNG/.test(u))H.nsd=k;else if(/SỐ TIỀN/.test(u))H.tien=k;else if(/TÌNH TRẠNG/.test(u))H.tt=k;else if(/NGUỒN/.test(u))H.nguon=k;else if(/GHI CHÚ/.test(u))H.gc=k}
     for(const r of Object.keys(d)){if(+r<2)continue;const o=d[r];if(!o[H.nd])continue;
     out.push({th,sheet:'RIENG',dong:+r,ngay:ngay(o[H.ntt])||ngay(o[H.nsd]),dv:o[H.dv]||'',nd:o[H.nd],tien:num(o[H.tien]),tt:o[H.tt]||'',nguon:o[H.nguon]||'',gc:o[H.gc]||''})}}
  else if(/TOÀN CÔNG TY|KHO KIẾN AN|KHO TỔNG/.test(n)){const d=x.load(sh);let hd=null,cot={};const tag=/TOÀN/.test(n)?'TOAN_CTY':/KIẾN/.test(n)?'KHO_KA':'KHO_TONG';
     for(const r of Object.keys(d)){const o=d[r];if(+r===3){cot=o;continue}if(+r<4)continue;
       if(o.A&&/^\d+\.\s*\D/.test(o.A)){hd=o.A;continue}if(/^TỔNG/i.test(o.A||''))continue;if(!o.C||/Không phát sinh/i.test(o.C))continue;
       const pb={};for(const k of 'GHIJKLMN'.split(''))if(cot[k]&&num(o[k]))pb[cot[k]]=num(o[k]);
       const sp=Object.values(pb).reduce((a,b)=>a+b,0);let tien=num(o.D);
       out.push({th,sheet:tag,dong:+r,muc:hd,ngay:ngay(o.B),nd:o.C,tien,tien_pb:sp||null,nguon:o.E||'',gc:o.F||'',pb})}}
  else if(/GIAO VẬN/.test(n)){const d=x.load(sh);for(const r of Object.keys(d)){const o=d[r];if(+r<4)continue;if(o.H&&num(o.H))out.push({th,sheet:'GIAO_VAN',dong:+r,ngay:ngay(o.B),nd:o.C||'Xăng dầu theo km',tien:num(o.H),km:num(o.F),raw:o})}}
 }x.xoa()}
require('fs').writeFileSync(`${S}/goc8.json`,JSON.stringify(out,null,0));
const g={};out.forEach(o=>{const k=o.th+' '+o.sheet;g[k]=g[k]||[0,0];g[k][0]++;g[k][1]+=o.tien||0});console.log(g);
console.log('thieu tien',out.filter(o=>o.tien==null).length);

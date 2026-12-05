const {docXlsx}=require('/Users/hoanghai/Desktop/#ke-toan/scripts/doc-xlsx.js');
const x=docXlsx(process.argv[2]);console.log(x.sheets.map(s=>s.name).join(' | '));
const sh=process.argv[3];if(sh){const d=x.load(x.tab(sh));Object.keys(d).slice(0,+process.argv[4]||60).forEach(r=>console.log(r,JSON.stringify(d[r])))}

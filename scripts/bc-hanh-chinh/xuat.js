const E=require(process.argv[2]),S=process.argv[3],OUT=process.argv[4];
const a=require(S+'/gom.json');
const HM=[['Mặt bằng','Văn phòng, kho, cửa hàng'],['Điện, nước','Theo từng địa điểm'],['Internet, điện thoại','Chi phí liên lạc'],['Văn phòng phẩm','Sử dụng và tồn kho'],['Phần mềm','Google Workspace, KiotViet, Misa…'],['Phương tiện','Xăng dầu, bảo dưỡng, vé cầu đường, bảo hiểm xe'],['Công tác phí','Di chuyển, lưu trú'],['Sửa chữa','Cơ sở vật chất, máy móc'],['Tiếp khách','Quà biếu, mời khách, tiếp đoàn'],['Đồng phục','Cấp phát, thu hồi'],['Sự kiện','Hội họp, tổng kết, nội bộ'],['Chi phí khác','Đồ cúng, nước uống, vệ sinh, mua sắm nhỏ, tuyển dụng…']];
const QN='Quỹ ngoài cửa hàng / kho (chưa tách hạng mục)';
const TH=Array.from({length:12},(_,i)=>`2026-${String(i+1).padStart(2,'0')}`);
const wb=new E.Workbook();wb.creator='App kế toán';
const F='Times New Roman',xanh='FF2E6B4F',nhat='FFEAF2EC',vien={top:{style:'thin',color:{argb:'FFB7C4BC'}},left:{style:'thin',color:{argb:'FFB7C4BC'}},bottom:{style:'thin',color:{argb:'FFB7C4BC'}},right:{style:'thin',color:{argb:'FFB7C4BC'}}};
const head=(r)=>r.eachCell(c=>{c.font={name:F,bold:true,color:{argb:'FFFFFFFF'},size:11};c.fill={type:'pattern',pattern:'solid',fgColor:{argb:xanh}};c.alignment={vertical:'middle',horizontal:'center',wrapText:true};c.border=vien});
// ---- Tổng hợp
const w=wb.addWorksheet('Tổng hợp',{views:[{state:'frozen',xSplit:3,ySplit:4}]});
w.mergeCells(1,1,1,17);w.getCell(1,1).value='BÁO CÁO CHI PHÍ HÀNH CHÍNH VÀ VẬN HÀNH NĂM 2026 (T1 – 05/12/2026)';w.getCell(1,1).font={name:F,bold:true,size:14,color:{argb:xanh}};
w.mergeCells(2,1,2,17);w.getCell(2,1).value='Đơn vị: đồng · Số liệu theo tháng phát sinh chi phí · Chi tiết từng khoản ở tab "Chi tiết"';w.getCell(2,1).font={name:F,italic:true,size:10,color:{argb:'FF666666'}};
const hr=w.getRow(4);hr.values=['STT','Nhóm chi phí','Nội dung kiểm tra',...TH.map((t,i)=>i===11?'T12\n(đến 5/12)':'T'+(i+1)),'Tổng cộng','Nhận xét'];head(hr);hr.height=32;
const sum=(h,t)=>a.filter(o=>o.hm===h&&o.th===t).reduce((s,o)=>s+o.tien,0);
const rows=[...HM.map(([h,nd],i)=>[i+1,h,nd,h]),['',QN,'Chi tiền mặt lặt vặt tại cửa hàng / kho, kế toán hoàn quỹ theo đợt (T9–T12 chưa có bảng kê từng khoản)','__QN']];
let r=5;for(const [stt,ten,nd,key] of rows){const row=w.getRow(r);const v=TH.map(t=>sum(key,t)||null);row.values=[stt,ten,nd,...v,null,''];
 row.getCell(16).value={formula:`SUM(D${r}:O${r})`,result:v.reduce((s,x)=>s+(x||0),0)};
 row.eachCell({includeEmpty:true},(c,ci)=>{if(ci>17)return;c.font={name:F,size:11,bold:ci===16,italic:key==='__QN'&&ci<=3};c.border=vien;c.alignment={vertical:'middle',wrapText:ci===3||ci===2||ci===17,horizontal:ci===1?'center':undefined};if(ci>=4&&ci<=16)c.numFmt='#,##0;-#,##0;""';if(r%2===0)c.fill={type:'pattern',pattern:'solid',fgColor:{argb:nhat}}});
 row.height=key==='__QN'?44:22;r++}
const tr=w.getRow(r);tr.values=['','TỔNG CỘNG',''];for(let c=4;c<=16;c++){const L=w.getColumn(c).letter;let t=0;for(let k=5;k<r;k++){const v=w.getCell(k,c).value;t+=typeof v==='number'?v:(v&&v.result)||0}tr.getCell(c).value={formula:`SUM(${L}5:${L}${r-1})`,result:t};}
tr.eachCell({includeEmpty:true},(c,ci)=>{if(ci>17)return;c.font={name:F,bold:true,size:11};c.border=vien;c.fill={type:'pattern',pattern:'solid',fgColor:{argb:'FFD5E5DA'}};if(ci>=4)c.numFmt='#,##0;-#,##0;""'});tr.height=24;
const ghi=['Ghi chú nguồn số liệu:',
'• T1–T8: file "CHI PHÍ CÔNG TY THÁNG 1…8/2026" (Drive kế toán) — sheet CP toàn công ty, CP kho Kiến An, CP riêng từng cơ sở; khoản đã nằm ở sheet phân bổ không cộng lại lần 2; dòng "thanh toán quỹ ngoài" không cộng vì từng khoản chi quỹ ngoài đã liệt kê.',
'• T9–T12: đề nghị thanh toán + phiếu chi Kiot đã duyệt trên app kế toán (gồm phiếu chờ chi); khoản trả theo quý (thuê kho) chia đều theo tháng.',
'• Không tính: lương / BHXH / hoa hồng, marketing, vận chuyển & đóng gói hàng, tiền hàng NCC, thuế & dịch vụ kế toán, ngân hàng - lãi vay, khấu hao, chi nhà hàng Saikung / Hongkong (danh sách ở tab "Không tính").',
'• Khoản chi chung toàn công ty ghi đủ số tiền (không trừ phần phân bổ sang cơ sở khác).',
'• T12 mới đến ngày 05/12/2026.'];
r+=2;for(const g of ghi){w.mergeCells(r,1,r,17);const c=w.getCell(r,1);c.value=g;c.font={name:F,size:10,bold:g.endsWith(':'),color:{argb:'FF444444'}};c.alignment={wrapText:true,vertical:'top'};w.getRow(r).height=g.length>120?28:16;r++}
w.getColumn(1).width=5;w.getColumn(2).width=22;w.getColumn(3).width=30;for(let c=4;c<=15;c++)w.getColumn(c).width=12.5;w.getColumn(16).width=15;w.getColumn(17).width=28;
w.pageSetup={orientation:'landscape',fitToPage:true,fitToWidth:1,fitToHeight:0,paperSize:9};
// ---- Chi tiết
const dt=wb.addWorksheet('Chi tiết',{views:[{state:'frozen',ySplit:1}]});
dt.columns=[{header:'Tháng',key:'th',width:9},{header:'Hạng mục',key:'hm',width:20},{header:'Ngày',key:'ngay',width:11},{header:'Đơn vị / bộ phận',key:'dv',width:22},{header:'Nội dung',key:'nd',width:62},{header:'Số tiền',key:'tien',width:14},{header:'Nguồn số liệu',key:'src',width:26},{header:'Sheet / số phiếu',key:'sheet',width:20},{header:'Nguồn thanh toán / người nhận',key:'nguon',width:28}];
head(dt.getRow(1));dt.getRow(1).height=22;
const ordHM=[...HM.map(x=>x[0]),'__QN'];const fmD=d=>d?d.slice(8,10)+'/'+d.slice(5,7)+'/'+d.slice(0,4):'';
a.filter(o=>o.hm).sort((p,q)=>ordHM.indexOf(p.hm)-ordHM.indexOf(q.hm)||p.th.localeCompare(q.th)||String(p.ngay).localeCompare(String(q.ngay))).forEach(o=>{
 const row=dt.addRow({th:'T'+(+o.th.slice(5)),hm:o.hm==='__QN'?'Quỹ ngoài (chưa tách)':o.hm,ngay:fmD(o.ngay),dv:o.dv,nd:o.nd,tien:o.tien,src:o.src,sheet:o.sheet,nguon:o.nguon});
 row.eachCell({includeEmpty:true},(c,ci)=>{c.font={name:F,size:10};c.border=vien;c.alignment={vertical:'top',wrapText:ci===5};if(ci===6)c.numFmt='#,##0'})});
dt.autoFilter={from:'A1',to:'I1'};
// ---- Không tính
const kt=wb.addWorksheet('Không tính',{views:[{state:'frozen',ySplit:1}]});
kt.columns=[{header:'Tháng',key:'th',width:9},{header:'Lý do không tính',key:'loai',width:34},{header:'Ngày',key:'ngay',width:11},{header:'Đơn vị / bộ phận',key:'dv',width:22},{header:'Nội dung',key:'nd',width:62},{header:'Số tiền',key:'tien',width:14},{header:'Nguồn số liệu',key:'src',width:26},{header:'Sheet / số phiếu',key:'sheet',width:20}];
head(kt.getRow(1));
a.filter(o=>o.loai).sort((p,q)=>p.loai.localeCompare(q.loai)||p.th.localeCompare(q.th)).forEach(o=>{const row=kt.addRow({th:'T'+(+o.th.slice(5)),loai:o.loai,ngay:fmD(o.ngay),dv:o.dv,nd:o.nd,tien:o.tien,src:o.src,sheet:o.sheet});row.eachCell({includeEmpty:true},(c,ci)=>{c.font={name:F,size:10,color:{argb:'FF555555'}};c.border=vien;c.alignment={vertical:'top',wrapText:ci===5};if(ci===6)c.numFmt='#,##0'})});
kt.autoFilter={from:'A1',to:'H1'};
wb.xlsx.writeBuffer().then(b=>{require("fs").writeFileSync(OUT,Buffer.from(b));console.log('ok',OUT);const T={};a.filter(o=>o.hm).forEach(o=>T[o.hm]=(T[o.hm]||0)+o.tien);console.log(T,Object.values(T).reduce((x,y)=>x+y,0))});

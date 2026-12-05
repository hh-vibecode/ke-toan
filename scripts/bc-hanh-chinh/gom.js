// Gom chi phí hành chính T1–T12/2026 theo 12 hạng mục mẫu HCNS. Monsieur Claude 05/12/2026
const fs=require('fs'),S=process.argv[2];
const goc=require(S+'/goc8.json'),chi=require(S+'/chi.json');
const HM=['Mặt bằng','Điện, nước','Internet, điện thoại','Văn phòng phẩm','Phần mềm','Phương tiện','Công tác phí','Sửa chữa','Tiếp khách','Đồng phục','Sự kiện','Chi phí khác'];
const R=(s)=>new RegExp(s,'iu');
const W=w=>`(?<![\\p{L}\\d])(?:${w})(?![\\p{L}\\d])`;
// thứ tự: loại trừ chắc chắn → hạng mục
const LOAI=[
 [R('nhà hàng|saikung|hongkong|amhp'),'Nhà hàng (đã dừng, không tính)'],
 [R('quỹ ngoài|qũy ngoài|quỹ kho|ứng quỹ|nhập két'),'__QN'],
 [R('lương|bhxh|bảo hiểm xã hội|hoa hồng|'+W('ctv')+'|thưởng khác|thưởng tháng|thưởng kpi|thưởng vượt|dịch vụ t\\d+/\\d+ cho anh nguyễn văn phước|chi luong'),'Lương / BHXH / hoa hồng'],
 [R('lãi vay|gốc vay|tín dụng|thẻ visa|visa business|sms banking|'+W('sme')+'|phí ngân hàng|thu phi|phí chuyển|chuyển khoản phí|phí ct vay|điều chuyển giữa|làm tròn|bsms|phí tt công nợ|thu nợ|thu no|thấu chi|sao kê|sao ke|tk vay|cân bằng lại stk'),'Ngân hàng - tài chính'],
 [R('khấu hao'),'Khấu hao (phân bổ, không chi tiền)'],
 [R('thuế|kế toán|kiểm toán|hoá đơn cty xuất|hóa đơn cty xuất'),'Thuế / dịch vụ kế toán'],
 [R('cá nhân|chưa rõ nguyên nhân|không rõ nguyên nhân'),'Cá nhân / chưa rõ'],
];
const SK=R('(?<![\\d/])(20/10|8/3|1/6)(?![\\d/])|mâm cỗ|lẩu|khai xuân|tân niên|yep|year end|tất niên|trung thu|liên hoan|tổng kết|team ?building|du lịch|sinh nhật|khai trương|hội họp|'+W('họp')+'|tiệc|lucky|giải thưởng|trao thưởng|'+W('mc')+'|mr & miss|hoa yep|tri ân nhân|rượu|trò chơi|cặp thi');
const HMR=[
 [R('đồng phục|pháp phục|'+W('áo')),'Đồng phục'],
 [SK,'Sự kiện'],
 [R('tiếp khách|quà|biếu|bồi dưỡng|tri ân|lẵng hoa|giỏ hoa|ql thuế|quản lý thuế|chiêu đãi|mời khách|tiếp đoàn|ủng hộ|viếng|đám |nước tiếp|pha cho khách|kẹo cho khách|mời khách'),'Tiếp khách'],
 [R('công tác|'+W('ctp')+'|vé máy bay|máy bay|khách sạn|lưu trú|xe khách|taxi|grab|be car|xanh sm|ở quá 12h|tiền xe 2 chiều'),'Công tác phí'],
 [R('xăng|đổ dầu|dầu xe|thay dầu|'+W('plx')+'|petrolimex|bảo dưỡng xe|đăng kiểm|lốp|vé cầu|đường cấm|giấy phép xe|giấy phép đường|lưu thông|gửi xe|vtracking|sửa xe|rửa xe|gương xe|bảo hiểm xe|phí đường bộ|xe tải|xe máy|ô tô|'+W('oto')),'Phương tiện'],
];
const HANG=[
 [R('quay chụp|quay, chụp|setup chụp|chụp|media|ads|quảng cáo|via cầm page|tài nguyên công ty|pancake|facebook|'+W('fb')+'|tiktok|'+W('kol')+'|'+W('seo')+'|thiết kế|quay dựng|quay video|chụp ảnh|in ấn|bảng biển|biển hiệu|hoading|standee|livestream|'+W('mkt')+'|marketing|gương mặt thương hiệu'),'Marketing'],
 [R('vận chuyển|v/c|túi nilong|túi bóng|túi đựng|'+W('vc')+'|cước|ship|giao hàng|gửi hàng|vào bến|tiền bến|thu hộ|'+W('cod')+'|nhất tín|viettel post|'+W('ghn')+'|ghtk|bao bì|băng dính|thùng|xốp|vật tư tiêu hao|đóng gói|kiện gỗ|đinh|bốc cont|bốc hàng|chở hàng|xe chở|bốc xếp|bọc hàng|súng bắn ghim|thiếc hàn'),'Đóng gói / vận chuyển hàng'],
 [R('đơn (c\\.|a\\.|cô|chị|anh|kl|kb|khách)|bảo hành đơn|tặng thêm đơn|khai quang|chiết khấu|hỗ trợ đơn|cọc cho khách|tiền cọc khách|thanh toán (tiền )?(hương|trầm)|hương trầm|thất bảo|bệ, ban|ban thờ|bát hương|nhà tro|ngũ cốc thử|quả gửi lên bếp|nhà hương|nước hoa|tiền hàng|nhập hàng|'+W('ncc')+'|giá vốn|mua hàng|hàng mã|hoàn tiền|trả lại|trả hàng|tiền thừa|giảm giá|đặt cọc|thanh toán trước|sản xuất|chuyển nhầm|thanh toán nhầm|hoàn về'),'Hàng hoá / trả khách / NCC'],
 [R('đào tạo|khoá học|khóa học'),'Đào tạo (không thuộc mẫu)'],
 [R('r&d|nghiên cứu|mẫu thử|làm mẫu'),'R&D'],
];
const HM2=[
 [R('top ?cv|tuyển dụng|mua máy tính|mua điện thoại|mua đth|máy hút bụi|nóng lạnh|mua điều hòa|mua điều hoà'),'Chi phí khác'],
 [R('tiền vệ sinh|tiền vs|chi phí vệ sinh|vỉa hè|thuê kho|thuê nhà|thuê cửa hàng|thuê mặt bằng|thuê văn phòng|tiền nhà|mặt bằng|trụ sở|phí quản lý toà|phí quản lý tòa|vệ sinh môi trường|tiền rác|thu gom rác'),'Mặt bằng'],
 [R('tiền điện|điện kho|điện lực|điện vp|điện văn phòng|điện cửa hàng|tiền nước|nước sạch|cấp nước|tiền nước'),'Điện, nước'],
 [R('internet|wifi|ftth|cáp quang|cước điện thoại|tiền điện thoại|điện thoại|di động|'+W('sim')+'|homephone|hotline|'+W('sms')+'|vnpt|viettel|mobifone|liên lạc|tiền mạng'),'Internet, điện thoại'],
 [R('phần mềm|kiotviet|kiot viet|misa|google|email|workspace|trello|chat ?gpt|canva|zalo|tên miền|domain|hosting|server|license|bản quyền|'+W('app')+'|claude|capcut|gói cao cấp'),'Phần mềm'],
 [R('văn phòng phẩm|'+W('vpp')+'|giấy in|giấy a4|đổ mực|mực in|'+W('mực')+'|'+W('bút')+'|photo|in tài liệu|kẹp|bìa hồ sơ'),'Văn phòng phẩm'],
 [R('sửa|bảo dưỡng|bảo trì|thay thế|'+W('thay')+'|lắp|điện lạnh|chống thấm|keo dán|máy phát|camera|thợ|vòi nước|quạt|áp tô mát|aptomat|dây điện|dây mạng|bóng đèn|máy tính|'+W('sơn')+'|bột bả|vít|cờ lê|'+W('cle')+'|dỡ mái|mái tôn|giàn giáo|cút nước|ống nối|đèn trần|silicon|thanh ren|nở sắt|ổ cắm|đá cắt|lưỡi|mũi khoan|đầu hàn|keo|giấy giáp|nẹp|thanh ray|bơm ga|pccc|chữa cháy|điều khiển tời|sắt|xi măng|cắt khung|lăn sơn|cưa'),'Sửa chữa'],
 [R('thắp hương|hương hoa|'+W('hoa')+'|ban thần tài|ban tt|ban phật|ban cô|đồ cúng|cúng|đi lễ|lễ tạ|nước uống|lavie|lavi|nước lau|nước rửa|giấy wc|giấy vệ sinh|giấy ướt|khăn ướt|vim|vin|bột giặt|thơm|chổi|cây lau|bẫy chuột|côn trùng|túi rác|đựng rác|cốc|bát|đũa|cafe|thuốc lá|bật lửa|trang trí|tiểu cảnh|setup|sỏi|đèn rọi|đèn lồng|rèm|móc treo|treo tranh|giá đựng|giá kệ|máy hút bụi|nóng lạnh|cơm|đồ ăn|nước cho|hồ sơ|nhận thư|công chứng|photo|pin|led|tháp oản'),'Chi phí khác'],
];
function phanLoai(text,goiY){
 for(const [r,l] of LOAI)if(r.test(text))return l==='__QN'?{qn:1}:{loai:l};
 for(const [r,h] of HMR)if(r.test(text))return {hm:h};
 for(const [r,l] of HANG)if(r.test(text))return {loai:l};
 for(const [r,h] of HM2)if(r.test(text))return {hm:h};
 return goiY;
}
const out=[];
const them=(o,goiY)=>{const p=phanLoai(o.nd+' ',goiY);out.push({...o,...p})};
const norm=t=>String(t||'').toLowerCase().replace(/\s+/g,' ').trim();
const REF=goc.filter(o=>o.sheet==='TOAN_CTY'||o.sheet==='KHO_KA').map(o=>({...o,tien:o.tien??o.tien_pb}));
// ---- T1–T8: file chi phí công ty
for(const o of goc){ if(o.sheet==='KHO_TONG'){continue}
 const tien=o.tien??o.tien_pb; if(!tien)continue;
 const base={th:o.th,src:'File chi phí công ty T'+(+o.th.slice(5)),sheet:{TOAN_CTY:'CP toàn công ty',KHO_KA:'CP kho Kiến An',RIENG:'CP riêng từng cơ sở',GIAO_VAN:'CP giao vận'}[o.sheet],ngay:o.ngay,dv:o.dv||{TOAN_CTY:'Toàn công ty',KHO_KA:'Kho Kiến An (Shidai)',GIAO_VAN:'Giao vận'}[o.sheet]||'',nd:String(o.nd).replace(/\s+/g,' ').trim(),tien:Math.round(tien),nguon:o.nguon||'',muc:o.muc||o.gc||''};
 if(o.sheet==='RIENG'){
   if(/phân bổ tháng/i.test(o.gc)){out.push({...base,loai:'Trùng (đã phân bổ ở tháng trước)'});continue}
   if(REF.some(r=>Math.abs(r.tien-tien)<=1000&&Math.abs(+r.th.slice(5)-(+o.th.slice(5)))<=1&&norm(r.nd).slice(0,15)===norm(o.nd).slice(0,15))){out.push({...base,loai:'Trùng sheet phân bổ (CP toàn công ty / kho Kiến An)'});continue}
   if(/^(toàn công ty|công ty|kho tổng kiến an)$/i.test(o.dv.trim())){out.push({...base,loai:'Trùng sheet phân bổ (CP toàn công ty / kho Kiến An)'});continue}
   if(/^(KHÁC|Khác|)$/.test(o.dv.trim())&&!o.dv){}
   const p=phanLoai(base.nd+' '+base.dv,{loai:'Chưa rõ (kế toán xem lại)'});
   out.push({...base,...(p.qn?{loai:'Hoàn quỹ ngoài (từng khoản đã có trong sheet)'}:p)});continue}
 if(o.sheet==='GIAO_VAN'){out.push({...base,hm:'Phương tiện'});continue}
 const m=String(o.muc||'').toUpperCase();
 if(/TRUYỀN THÔNG NỘI BỘ/.test(m)&&!LOAI.some(([r])=>r.test(base.nd))){out.push({...base,hm:'Sự kiện'});continue}
 if(!LOAI.some(([r])=>r.test(base.nd))){const h=HMR.find(([r])=>r.test(base.nd));if(h){out.push({...base,hm:h[1]});continue}}
 let goiY={loai:'Không thuộc hành chính'};
 if(/VĂN PHÒNG|PHẦN MỀM|TRUYỀN THÔNG NỘI BỘ|CHI PHÍ KHÁC|MẶT BẰNG|THUÊ KHO|SỬA CHỮA/.test(m))goiY={hm:'Chi phí khác'};
 if(/TRUYỀN THÔNG NỘI BỘ/.test(m))goiY={hm:'Sự kiện'};
 if(/PHẦN MỀM/.test(m))goiY={hm:'Phần mềm'};
 if(/LƯƠNG/.test(m)){out.push({...base,loai:'Lương / BHXH / hoa hồng'});continue}
 if(/NGÂN HÀNG/.test(m)){out.push({...base,loai:'Ngân hàng - tài chính'});continue}
 if(/KẾ TOÁN/.test(m)){out.push({...base,loai:'Thuế / dịch vụ kế toán'});continue}
 if(/TRUYỀN THÔNG CÔNG TY/.test(m)){out.push({...base,loai:'Marketing'});continue}
 if(/NGHIÊN CỨU/.test(m)){out.push({...base,loai:'R&D'});continue}
 if(/ĐÀO TẠO/.test(m)){out.push({...base,loai:'Đào tạo (không thuộc mẫu)'});continue}
 const p=phanLoai(base.nd+' ',goiY);out.push({...base,...(p.qn?{loai:'Hoàn quỹ ngoài (từng khoản đã có trong sheet)'}:p)});
}
// ---- T9–T12: app (đề nghị thanh toán + phiếu chi Kiot), đã duyệt (đã chi / chờ chi)
const ky=x=>x.thang_ht||String(x.ngay_su_dung||x.ngay_de_nghi||x.ngay_tt||'').slice(0,7);
const ADMIN=/văn phòng & hành chính|khác tổng công ty|chi phí khác|các chi phí khác|cửa hàng|thuê|tiền điện|tiền nước|điện thoại|internet|sửa chữa|truyền thông nội bộ|phần mềm & hệ thống|văn phòng phẩm|khác kho/i;
for(const x of chi){ if(x.kht||x.cn)continue;
 const pb=(x.phan_bo_thang||[]).length?x.phan_bo_thang:[{thang:ky(x),so_tien:x.tien}];
 for(const p of pb){ if(!p.thang||p.thang<'2026-09'||p.thang>'2026-12')continue;
  const nhom=(x.con||x.nhom);
  const base={th:p.thang,src:x.nguon==='kiot'?'App · phiếu chi Kiot':'App · đề nghị thanh toán',sheet:'#'+x.id+(x.tt==='cho_tt'?' (chờ chi)':''),ngay:x.ngay_tt||x.ngay_su_dung||x.ngay_de_nghi||'',dv:x.bp||'',nd:String(x.noi_dung||'').replace(/\s+/g,' ').trim()+(pb.length>1?' (phân bổ '+pb.length+' tháng)':''),tien:Math.round(+p.so_tien),nguon:x.th||'',muc:nhom};
  const goiY=ADMIN.test(nhom)?{hm:'Chi phí khác'}:{loai:'Không thuộc hành chính ('+nhom+')'};
  const r=phanLoai(base.nd+' ',goiY);
  out.push({...base,...(r.qn?{hm:'__QN'}:r)});
 }}
// điều chỉnh theo loại app khi từ khoá không bắt được
for(const o of out){ if(!o.src.startsWith('App')||o.hm!=='Chi phí khác')continue;
 const m=o.muc||''; if(/^Tiền điện|^Tiền nước/.test(m))o.hm='Điện, nước';else if(/điện thoại|Internet/.test(m))o.hm='Internet, điện thoại';else if(/thuê/i.test(m))o.hm='Mặt bằng';else if(/phần mềm/i.test(m))o.hm='Phần mềm';else if(/Văn phòng phẩm/.test(m))o.hm='Văn phòng phẩm';else if(/sửa chữa/i.test(m))o.hm='Sửa chữa';else if(/truyền thông nội bộ/i.test(m))o.hm='Sự kiện'}
fs.writeFileSync(S+'/gom.json',JSON.stringify(out));
const T={};out.filter(o=>o.hm).forEach(o=>{T[o.hm]=T[o.hm]||{};T[o.hm][o.th]=(T[o.hm][o.th]||0)+o.tien});
for(const h of [...HM,'__QN'])console.log(h.padEnd(22),Object.keys(T[h]||{}).sort().map(k=>k.slice(5)+':'+Math.round((T[h][k])/1e5)/10).join(' '));
const L={};out.filter(o=>o.loai).forEach(o=>{L[o.loai]=(L[o.loai]||0)+1});console.log(L);

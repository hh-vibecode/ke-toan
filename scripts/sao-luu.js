// Sao lưu trước đợt sửa lớn (anh 22/12/2026: "nhớ làm backup trước khi làm"). CHỈ ĐỌC CSDL. Monsieur Claude
// Dùng: Code.exe scripts/sao-luu.js [thư mục gốc, mặc định D:/backup-ke-toan]  → <gốc>/<ngày-giờ>/bang/<bảng>.json + ham.sql + view.sql + cau-truc.json + index.html
// Dữ liệu tài chính thật: KHÔNG để trong repo (repo công khai). Bỏ kt_phien (mã phiên đăng nhập).
// Lấy lại 1 bảng: insert into <bảng> select * from jsonb_populate_recordset(null::<bảng>, '<nội dung tệp>'::jsonb) — so với bảng hiện tại trước, không xoá đè.
const fs = require('fs'), path = require('path'), { sql } = require('./sql');
const p2 = n => String(n).padStart(2, '0'), d = new Date();
const goc = process.argv[2] || 'D:/backup-ke-toan', repo = path.join(__dirname, '..');
if (path.resolve(goc).toLowerCase().startsWith(path.resolve(repo).toLowerCase())) { console.error('Không sao lưu vào trong repo (repo công khai)'); process.exit(1); }
const dir = path.join(goc, `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())}-${p2(d.getHours())}${p2(d.getMinutes())}`), BO = ['kt_phien'];
const thu = async q => { for (let i = 0; ; i++) try { return await sql(q); } catch (e) { if (i >= 4) throw e; await new Promise(r => setTimeout(r, 3000 * (i + 1))); } };
(async () => {
  fs.mkdirSync(path.join(dir, 'bang'), { recursive: true });
  const bang = (await thu(`select c.relname t, pg_total_relation_size(c.oid) b from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname like 'kt\\_%' and c.relkind='r' order by 1`)).filter(x => !BO.includes(x.t));
  let tong = 0, lech = [];
  for (const { t, b } of bang) {
    const n = +(await thu(`select count(*) n from public."${t}"`))[0].n, co = Math.max(20, Math.min(2000, Math.floor(1.5e6 / Math.max(1, b / Math.max(1, n))))), ra = [];
    let cuoi = '(0,0)';   // đi theo ctid: không sót, không trùng khi bảng không có khoá sắp xếp
    while (n) { const r = await thu(`select ctid::text c, to_jsonb(x) j from public."${t}" x where ctid > '${cuoi}'::tid order by ctid limit ${co}`); if (!r.length) break; for (const y of r) ra.push(y.j); cuoi = r[r.length - 1].c; if (r.length < co) break; }
    fs.writeFileSync(path.join(dir, 'bang', t + '.json'), JSON.stringify(ra)); tong += ra.length;
    if (ra.length !== n) lech.push(`${t}: đếm ${n}, lưu ${ra.length}`);
  }
  const ham = await thu(`select p.proname, pg_get_functiondef(p.oid) d from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'kt\\_%' and p.prokind='f' order by 1, p.oid`);
  fs.writeFileSync(path.join(dir, 'ham.sql'), ham.map(x => x.d + ';').join('\n\n'));
  const view = await thu(`select c.relname, c.relkind, pg_get_viewdef(c.oid) d from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname like 'kt\\_%' and c.relkind in ('v','m') order by 1`);
  fs.writeFileSync(path.join(dir, 'view.sql'), view.map(x => `create or replace ${x.relkind === 'm' ? 'materialized ' : ''}view public.${x.relname} as\n${x.d}`).join('\n\n'));
  const ct = {
    cot: await thu(`select table_name, column_name, data_type, column_default, is_nullable from information_schema.columns where table_schema='public' and table_name like 'kt\\_%' order by 1, ordinal_position`),
    rang_buoc: await thu(`select conrelid::regclass::text bang, conname, pg_get_constraintdef(oid) d from pg_constraint where conrelid::regclass::text like 'kt\\_%' order by 1,2`),
    chi_muc: await thu(`select tablename, indexname, indexdef from pg_indexes where schemaname='public' and tablename like 'kt\\_%' order by 1,2`),
    trigger: await thu(`select tgrelid::regclass::text bang, pg_get_triggerdef(oid) d from pg_trigger where not tgisinternal and tgrelid::regclass::text like 'kt\\_%'`),
    lich: await thu(`select jobname, schedule, active from cron.job where jobname like 'kt-%' order by 1`) };
  fs.writeFileSync(path.join(dir, 'cau-truc.json'), JSON.stringify(ct, null, 1));
  fs.copyFileSync(path.join(repo, 'index.html'), path.join(dir, 'index.html'));
  console.log(`Đã sao lưu ${dir}: ${bang.length} bảng, ${tong} dòng, ${ham.length} hàm, ${view.length} view, ${ct.lich.length} lịch · ${lech.length ? 'LỆCH ' + lech.join('; ') : 'số dòng khớp'}`);
})().catch(e => { console.error('LỖI', e.message); process.exit(1); });

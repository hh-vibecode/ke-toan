// kt-bao-cao-nang — chạy hộ trang các báo cáo nặng vượt trần 3 giây / lệnh của vai anon (trình duyệt). 08/12/2026, đánh giá skill kt-kiem-thu.
// Chỉ các hàm trong DANH_SACH; gọi lại CHÍNH hàm có kiểm phiên + quyền trang (kt_chan) bằng phiên người dùng → phân quyền giữ nguyên.
// Khoá máy chủ chỉ nằm trong Edge (biến môi trường sẵn có), không ra trình duyệt. — Monsieur Claude
const SB = Deno.env.get('SUPABASE_URL')!, SK = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Access-Control-Allow-Headers': 'content-type' };
const DANH_SACH: Record<string, string[]> = { kt_bc_hoa_hong: ['p_tu', 'p_den'] };
const traJ = (o: unknown, st = 200) => new Response(JSON.stringify(o), { status: st, headers: { ...CORS, 'Content-Type': 'application/json' } });
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
  try {
    const { fn, phien, args } = await req.json();
    const ten = DANH_SACH[fn];
    if (!ten) return traJ({ message: 'Hàm không được phép' }, 400);
    if (typeof phien !== 'string' || phien.length < 10) return traJ({ message: 'Chưa đăng nhập' }, 401);
    const a: Record<string, unknown> = { p_phien: phien };
    for (const k of ten) { const v = args && args[k]; if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return traJ({ message: 'Tham số sai: ' + k }, 400); a[k] = v; }
    const r = await fetch(`${SB}/rest/v1/rpc/${fn}`, { method: 'POST', headers: { apikey: SK, Authorization: 'Bearer ' + SK, 'Content-Type': 'application/json' }, body: JSON.stringify(a) });
    return new Response(await r.text(), { status: r.status, headers: { ...CORS, 'Content-Type': 'application/json' } });
  } catch (e) { return traJ({ message: String((e as Error).message || e) }, 500); }
});

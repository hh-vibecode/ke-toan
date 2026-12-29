// Khung app Kế toán để cài ra màn hình chính (chỉ điện thoại đăng ký). KHÔNG đụng Supabase, chứng từ, phien-ban.txt — số liệu không nằm lại trên máy.
// Tên miền hh-vibecode.github.io dùng chung nhiều app → chỉ xoá kho tên bắt đầu bằng "kt-khung-". Monsieur Claude 29/12/2026
const KHO = 'kt-khung-1';   // đổi danh sách TINH thì tăng số
const GOC = new URL('./', self.location).href;
const TINH = ['manifest.json', 'favicon.svg', 'icon-180.png', 'icon-192.png', 'icon-512.png'].map(x => GOC + x);

self.addEventListener('install', e => e.waitUntil((async () => {
  const c = await caches.open(KHO);
  await c.addAll([GOC, ...TINH].map(u => new Request(u, { cache: 'reload' })));
  await self.skipWaiting();
})()));

self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith('kt-khung-') && k !== KHO) await caches.delete(k);
  await self.clients.claim();
})()));

// Hỏi mạng trước. Mất mạng, hoặc quá 6 giây chưa có trả lời, thì dùng bản đã lưu.
// Bấm "Tải lại" bản mới (có ?v=) thì đợi mạng, không giới hạn 6 giây (nếu không sẽ kẹt ở bản cũ).
function trang(e, doi) {
  const mang = fetch(doi ? e.request.url : GOC, { cache: 'no-cache' });
  e.waitUntil(mang.then(async r => { if (!r.ok) return; const b = r.clone(); await (await caches.open(KHO)).put(GOC, b); }).catch(() => {}));
  const luu = async () => (await caches.open(KHO)).match(GOC);
  return (async () => {
    const r = await Promise.race([mang, ...(doi ? [] : [new Promise(x => setTimeout(x, 6000, null))])]).catch(() => null);
    return r && r.ok ? r : (await luu()) || r || mang;
  })();
}

self.addEventListener('fetch', e => {
  const q = e.request, u = q.url.split(/[?#]/)[0];
  if (q.method !== 'GET') return;
  if (q.mode === 'navigate' && (u === GOC || u === GOC + 'index.html')) return e.respondWith(trang(e, /[?&]v=/.test(q.url)));
  if (TINH.includes(u)) e.respondWith(fetch(q).catch(async () => (await caches.match(u)) || Response.error()));
});

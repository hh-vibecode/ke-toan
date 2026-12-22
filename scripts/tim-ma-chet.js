// Dò mã không ai gọi trong index.html bằng cây cú pháp (22/12/2026, VIEC 515). Chỉ đọc; thêm tham số tệp ra thì ghi bản đã bỏ mã chết để so trước khi áp.
// Chạy: Code.exe scripts/tim-ma-chet.js [tep_ra.html] — Monsieur Claude
const fs=require('fs'),path=require('path'),VS='D:/Microsoft VS Code';
const TS=[VS,...fs.readdirSync(VS).map(x=>VS+'/'+x)].map(x=>x+'/resources/app/extensions/node_modules/typescript/lib/typescript.js').find(x=>fs.existsSync(x));
if(!TS)throw new Error('Không thấy typescript.js trong VS Code');const ts=require(TS),src=fs.readFileSync(path.join(__dirname,'..','index.html'),'utf8');
// ghép mọi <script> nội tuyến, giữ vị trí
const re=/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g;let m,ds=[];while(m=re.exec(src)){const o=m.index+m[0].indexOf('>')+1;ds.push([o,m[1]])}
const top=new Map(),nodes=[];
for(const [o,t] of ds){const sf=ts.createSourceFile('a.js',t,ts.ScriptTarget.Latest,true,ts.ScriptKind.JS);if(sf.parseDiagnostics.length)console.log('LOI PARSE',sf.parseDiagnostics.length);
 for(const s of sf.statements){const a=o+s.getStart(sf),b=o+s.end;let names=[];if(ts.isFunctionDeclaration(s)&&s.name)names=[s.name.text];else if(ts.isVariableStatement(s))names=s.declarationList.declarations.filter(d=>ts.isIdentifier(d.name)).map(d=>d.name.text);nodes.push({a,b,names,fn:ts.isFunctionDeclaration(s),full:o+s.getFullStart(),txt:src.slice(a,b)})}}
// phần ngoài các khai báo = gốc sống
let ngoai='',p=0;for(const n of nodes){ngoai+=src.slice(p,n.a).replace(/\/\/[^\n]*/g,'')+' ';p=n.b}ngoai+=src.slice(p);
const def=new Map();nodes.forEach(n=>n.names.forEach(x=>def.set(x,n)));
const ids=t=>new Set(t.replace(/\/\/[^\n'"`]*$/gm,'').match(/[A-Za-z_$][\w$]*/g)||[]);
const song=new Set(),hang=[];const them=t=>{for(const i of ids(t))if(def.has(i)&&!song.has(def.get(i))){song.add(def.get(i));hang.push(def.get(i))}};
them(ngoai);nodes.filter(n=>!n.names.length).forEach(n=>{song.add(n);them(n.txt)});
while(hang.length)them(hang.pop().txt);
const chet=nodes.filter(n=>!song.has(n));console.log('tổng khối',nodes.length,'chết',chet.length,'ký tự',chet.reduce((s,n)=>s+n.b-n.a,0));
chet.forEach(n=>console.log((n.fn?'fn ':'var ')+n.names.join(',')+' @'+src.slice(0,n.a).split('\n').length+' '+(n.b-n.a)));
const rp=t=>new Set([...t.matchAll(/['"`](kt_[a-z0-9_]+)['"`]/g)].map(x=>x[1]));const sg=rp(ngoai+nodes.filter(n=>song.has(n)).map(n=>n.txt).join('\n')),ch=rp(chet.map(n=>n.txt).join('\n'));
console.log('RPC chỉ mã chết gọi:',[...ch].filter(x=>!sg.has(x)).join(' '));
if(process.argv[2]){let r=src;for(const n of [...chet].sort((x,y)=>y.a-x.a)){let e=n.b;while(r[e]===' '||r[e]===';')e++;if(r[e]==='\r')e++;if(r[e]==='\n'&&(n.a===0||r[n.a-1]==='\n'))e++;r=r.slice(0,n.a)+r.slice(e)}fs.writeFileSync(process.argv[2],r);console.log('ghi',src.length-r.length)}

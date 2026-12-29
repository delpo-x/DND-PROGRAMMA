// Phone pages: text contrast 4.5:1 (3:1 large), field borders 3:1, targets of 44 px, names, 16 px fields, nothing past the
// edge, also with the text spacing of WCAG 1.4.12. 402x874 is the iPhone 18 Pro. Exits 1 on a failure.
// godot --headless --path . -s tests/turn_phone.gd -- --serve-for 300   (prints CHAR <id>), then
// node tests/phone_audit.js <chrome.exe> <outdir> <id> [port]
const { spawn } = require('child_process'); const fs = require('fs'), path = require('path');
const [,, chrome, out, char, web = '8080'] = process.argv; const port = 9358; const sleep = ms => new Promise(r => setTimeout(r, ms));
const proc = spawn(chrome, ['--headless=new', '--disable-gpu', '--remote-debugging-port=' + port, '--user-data-dir=' + path.join(out, 'prof' + Date.now()), 'about:blank'], { stdio: 'ignore' });
const AUDIT = `(() => {
 const cv=document.createElement('canvas');cv.width=cv.height=1;const cx=cv.getContext('2d',{willReadFrequently:true});
 const memo={};const rgba=s=>{if(memo[s])return memo[s];cx.clearRect(0,0,1,1);cx.fillStyle='#000';cx.fillStyle=s;cx.fillRect(0,0,1,1);const d=cx.getImageData(0,0,1,1).data;return memo[s]=[d[0],d[1],d[2],d[3]/255]};
 const over=(a,b)=>[0,1,2].map(i=>a[i]*a[3]+b[i]*(1-a[3])).concat(1);
 const L=c=>{const f=c.slice(0,3).map(v=>{v/=255;return v<=.03928?v/12.92:Math.pow((v+.055)/1.055,2.4)});return .2126*f[0]+.7152*f[1]+.0722*f[2]};
 const cr=(a,b)=>{const x=L(a),y=L(b);return (Math.max(x,y)+.05)/(Math.min(x,y)+.05)};
 const bgOf=el=>{let st=[],img=false;for(let e=el;e;e=e.parentElement){const s=getComputedStyle(e);if(s.backgroundImage!=='none')img=true;const c=rgba(s.backgroundColor);if(c[3]>0){st.push(c);if(c[3]>=.999)break}}let b=[14,18,23,1];while(st.length)b=over(st.pop(),b);return [b,img]};
 const vis=el=>{const r=el.getBoundingClientRect(),s=getComputedStyle(el);if(r.width<2||r.height<2||s.visibility!=='visible')return false;for(let e=el;e;e=e.parentElement)if(+getComputedStyle(e).opacity===0)return false;return true};
 const nm=el=>(el.id?'#'+el.id:'')+'.'+String(el.className.baseVal??el.className).slice(0,24)+' "'+(el.textContent||el.value||'').trim().replace(/\\s+/g,' ').slice(0,28)+'"';
 const R={text:0,low:[],img:0,targets:0,small:[],tiny:[],over:[],font:[],noname:[],input:[],edge:[]};const W=document.documentElement.clientWidth;
 R.w=W;R.scrollW=document.documentElement.scrollWidth;
 const tw=document.createTreeWalker(document.body,4);const seen=new Set();
 while(tw.nextNode()){const t=tw.currentNode;if(!t.data.trim())continue;const el=t.parentElement;if(seen.has(el)||['SCRIPT','STYLE','OPTION'].includes(el.tagName)||!vis(el))continue;seen.add(el);
  const s=getComputedStyle(el),px=parseFloat(s.fontSize);R.text++;const [b,img]=bgOf(el);if(img)R.img++;let c=rgba(s.color);let o=1;for(let e=el;e;e=e.parentElement)o*=+getComputedStyle(e).opacity;c=[c[0],c[1],c[2],c[3]*o];
  const v=cr(over(c,b),b),big=px>=24||(px>=18.66&&+s.fontWeight>=700);const dis=el.closest(':disabled');if(v<(big?3:4.5)&&!dis)R.low.push(v.toFixed(2)+' '+nm(el));
  if(px<12)R.font.push(px+' '+nm(el));
  const r=document.createRange();r.selectNodeContents(t);for(const q of r.getClientRects())if(q.right>W+1&&!inScroll(el)){R.over.push(Math.round(q.right-W)+'px '+nm(el));break}}
 function inScroll(e){for(;e;e=e.parentElement){const s=getComputedStyle(e);if(/auto|scroll|hidden/.test(s.overflowX)&&e!==document.body&&e!==document.documentElement)return true}return false}
 for(const el of document.querySelectorAll('button,a[href],input,select,textarea,summary,[role=button]')){if(!vis(el)||el.type==='file')continue;let q=el;if(/checkbox|radio/.test(el.type)&&el.closest('label'))q=el.closest('label');const r=q.getBoundingClientRect();R.targets++;const d=Math.round(r.width)+'x'+Math.round(r.height)+' '+nm(el);
  if(r.width<24||r.height<24)R.tiny.push(d);else if(r.width<43.5||r.height<43.5)R.small.push(d);
  const lab=el.getAttribute('aria-label')||el.getAttribute('aria-labelledby')||el.title||(el.labels&&el.labels.length)||el.textContent.trim();if(!lab)R.noname.push(nm(el));
  if(/INPUT|SELECT|TEXTAREA/.test(el.tagName)){if(parseFloat(getComputedStyle(el).fontSize)<16)R.input.push(nm(el));if(!/checkbox|radio|range|color/.test(el.type)){const p=bgOf(el.parentElement)[0],e=over(rgba(getComputedStyle(el).borderTopColor),p),v=cr(e,p);if(v<3)R.edge.push(v.toFixed(2)+' '+nm(el))}}}
 for(const k in R)if(Array.isArray(R[k])){const n=R[k].length;R[k]=[...new Set(R[k])].slice(0,7);if(n>7)R[k].push('... tot '+n)}
 return JSON.stringify(R)})()`;
async function page(url,w,h){const r=await fetch(`http://127.0.0.1:${port}/json/new?${encodeURIComponent('about:blank')}`,{method:'PUT'});const t=await r.json();const ws=new WebSocket(t.webSocketDebuggerUrl);await new Promise(r=>ws.onopen=r);let id=0;const P={};
 ws.onmessage=e=>{const m=JSON.parse(e.data);if(P[m.id]){P[m.id](m);delete P[m.id]}};const send=(method,params={})=>new Promise(r=>{P[++id]=r;ws.send(JSON.stringify({id,method,params}))});
 await send('Emulation.setDeviceMetricsOverride',{width:w,height:h,deviceScaleFactor:2,mobile:true});await send('Emulation.setTouchEmulationEnabled',{enabled:true});
 const sa=await send('Emulation.setSafeAreaInsetsOverride',{insets:w>h?{left:62,right:62,bottom:20}:{top:0,bottom:34}});if(sa.error)console.log('safe area not emulated:',sa.error.message);
 await send('Page.enable');await send('Page.navigate',{url});await sleep(2500);
 const ev=async x=>{const r=await send('Runtime.evaluate',{expression:x,returnByValue:true,awaitPromise:true});return r.result.exceptionDetails?JSON.stringify({ERR:r.result.exceptionDetails.exception?.description}):r.result.result.value};
 const shot=async f=>{const r=await send('Page.captureScreenshot',{format:'png'});fs.writeFileSync(path.join(out,f+'.png'),Buffer.from(r.result.data,'base64'))};return{send,ev,shot}}
const SPACING = `(()=>{const s=document.createElement('style');s.id='sp';s.textContent='*{line-height:1.5!important;letter-spacing:.12em!important;word-spacing:.16em!important}';document.head.append(s)})()`;
const press = t => `(()=>{const b=[...document.querySelectorAll('button,summary')].find(b=>b.offsetParent&&b.textContent.trim().startsWith('${t}'));if(b)b.click();return !!b})()`;
const NO_TOAST = `document.head.insertAdjacentHTML('beforeend','<style>#toast{display:none!important}</style>')`;
let views = 0, bad = 0;
const report = (name, json, spacing) => {
  const r = JSON.parse(json); views++;
  const l = r.ERR ? ['error: ' + r.ERR] : Object.entries(r).filter(([k, v]) => Array.isArray(v) && v.length && (!spacing || k === 'over')).map(([k, v]) => k + ': ' + v.join(' | '));
  if (!r.ERR && r.scrollW > r.w) l.push(`page ${r.scrollW} px wide on ${r.w}`);
  if (!r.ERR && !r.text) l.push('empty page');
  if (l.length) { bad++; console.log('FAIL ' + name + '\n   ' + l.join('\n   ')); }
};
(async () => {
  try {
    for (let i = 0; i < 40; i++) { try { await fetch(`http://127.0.0.1:${port}/json/version`); break; } catch (e) { await sleep(250); } }
    const B = 'http://127.0.0.1:' + web, tabs = ['dice', 'sheet', 'init', 'map', 'quests', 'log'];
    const tab = t => `document.querySelector('[data-tab=${t}]').click()`;
    for (const u of ['/giocatore', '/schermo']) { const p = await page(B + u, 402, 874); report('402x874 ' + u, await p.ev(AUDIT)); }
    await Promise.all([[402, 874], [874, 402], [440, 956], [375, 667], [360, 780], [320, 640]].map(async ([w, h]) => {
      const n = w + 'x' + h, p = await page(B + '/giocatore?char=' + char, w, h); await p.ev(NO_TOAST);
      for (const t of tabs) {
        await p.ev(tab(t)); await sleep(400);
        if (t === 'sheet') await p.ev("document.querySelector('.hpctl .val').textContent='128/128'");
        await p.shot(n + '_' + t); report(n + ' ' + t, await p.ev(AUDIT));
      }
      await p.ev(tab('dice'));
      for (const t of ['Incantesimi', 'Capacit', 'Altre az', 'Dadi liberi']) {
        const found = await p.ev(press(t)); await sleep(300);
        report(n + ' ' + t, found ? await p.ev(AUDIT) : '{"ERR":"button not found"}');
      }
      await p.ev("document.querySelector('#top button').click()"); await sleep(300); report(n + ' messages', await p.ev(AUDIT));
      await p.ev("document.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape',bubbles:true}))"); await p.ev(SPACING);
      for (const t of tabs) { await p.ev(tab(t)); await sleep(250); report(n + ' ' + t + ' spaced', await p.ev(AUDIT), true); }
    }));
  } catch (e) { bad++; console.log('FAIL', e); }
  proc.kill(); console.log(`${views} views, FAILS ${bad}`); process.exit(bad ? 1 : 0);
})();

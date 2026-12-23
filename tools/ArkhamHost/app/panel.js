'use strict';
const el = id => document.getElementById(id);
const session = 'room-control-key';
if (location.hash) {
  sessionStorage.setItem(session, location.hash.slice(1));
  history.replaceState(null, '', '/');
}
const key = sessionStorage.getItem(session) || '';
let current = null, pending = false, reading = false, finished = false, fails = 0, seq = 0;
const label = (id, text) => { if (el(id).textContent !== text) el(id).textContent = text; };
const show = (id, on) => { el(id).hidden = !on; };
const setError = text => { label('lost', text); show('lost', !!text); };
const disabled = (id, value) => { el(id).disabled = !!value; };
function timeName(name) {
  const m = name.match(/^arkham_(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)(\d\d)_/);
  return m ? m[1]+'/'+m[2]+'/'+m[3]+' '+m[4]+':'+m[5]+':'+m[6] : '';
}
function invitation(raw, local, external) {
  if (!external || !/^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/.test(external)) throw Error('外部連線尚未就緒。');
  if (!raw.trim()) return external+'/';
  let parsed;
  try { parsed = new URL(raw.trim()); } catch { throw Error('請貼上大廳裡的完整邀請連結。'); }
  const known = [local, local.replace('127.0.0.1','localhost'), external];
  if (!known.includes(parsed.origin) || parsed.username || parsed.password || parsed.search || !['/','//'].includes(parsed.pathname)) {
    throw Error('請使用這台主機目前的大廳邀請連結。');
  }
  const uuid = '[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}';
  const pattern = new RegExp('^#/games/'+uuid+'/(?:join|claim-seat)(?:[?]event='+uuid+')?$','i');
  if (!pattern.test(parsed.hash)) throw Error('請按遊戲大廳的「複製」取得加入或認領連結。');
  return external+'/'+parsed.hash;
}
function convert() {
  if (!current?.public) { el('result').value=''; disabled('copy',true); return; }
  const raw = el('invite').value;
  try {
    const url = invitation(raw,current.local,current.public);
    if (el('result').value !== url) { el('result').value = url; label('copied',''); }
    label('linkHint', raw.trim() ? '這桌的邀請網址' : '遊戲首頁網址，供註冊或續玩');
    disabled('copy', current.busy || pending || fails);
  } catch(e) {
    label('linkHint', e.message);
    el('result').value='';
    label('copied','');
    disabled('copy',true);
  }
}
function render(data) {
  const old=current;
  current=data;
  const busy=data.busy || pending || fails || finished;
  const published=!!data.public;
  label('badge',published?'開放邀請':data.up?'本機執行中':data.busy?'準備中':'尚未開房');
  el('badge').classList.toggle('active', data.up);
  label('message',data.error || data.status);
  el('notice').className = 'notice'+(data.error?' error':data.busy?' working':'');
  show('trouble',data.error.includes('Docker Desktop'));
  show('compile',data.build && !data.up && !data.busy);
  show('releaseChoice',data.release && !data.up && !data.busy);
  label('build', data.localSource ? '從本機原始碼建置' : '從發佈版本的原始碼建置');
  show('off', !data.up);
  show('on',data.up);
  label('gameNote', data.translation
    ? '繁中版已就緒。核心至第四循環共 '+data.translation.primary.names.toLocaleString('zh-TW')+' 個卡號。首次遊玩請先註冊。'
    : '尚未確認繁中卡表。若正在使用舊版，請先備份並關房，再啟動遊戲。');
  show('sharing',published);
  show('privatePanel',!published);
  label('allowed', data.count+' 個受邀信箱');
  if (!published && old?.public) { el('invite').value=''; label('copied',''); }
  if (published && !old?.public) el('emails').value='';
  if (published) el('publicDecks').href=data.public+'/try-decks/';
  else el('publicDecks').removeAttribute('href');
  for (const id of ['open','new','starter']) {
    const enabled = data.up && !['stop','restore'].includes(data.busy) && !fails && !finished;
    el(id).setAttribute('aria-disabled',String(!enabled));
    if(enabled) el(id).href=data.local+(id==='open'?'/':id==='starter'?'/try-decks/':'/#/new-game');
    else el(id).removeAttribute('href');
  }
  for (const id of ['start','build','release','private','files','stop','emails','invite']) disabled(id,busy);
  disabled('share',busy || !data.up || !el('emails').value.trim());
  disabled('test',busy || published);
  el('test').title=published?'請先停止分享':'使用獨立資料庫，測完即關閉';
  disabled('backup',busy || !data.up);
  disabled('exit',busy || data.up);
  el('exit').title=data.up?'請先備份並關房':'結束本機管理程式';
  disabled('restore',busy || !data.up || published);
  disabled('dumps',busy);
  show('tested',data.tested==='ok'||data.tested==='failed');
  label('tested',data.tested==='ok' ? '本機三人自測通過' : '自測中斷，請查看執行紀錄。');
  label('last',data.latest.length?'最近一次　'+timeName(data.latest[0]):'尚無備份');
  show('restoreLine',data.latest.length);
  if (data.latest.join()!==old?.latest.join()) {
    el('dumps').replaceChildren(...data.latest.map(name=>new Option(timeName(name),name)));
  }
  label('revision', '版本 '+data.version);
  label('project', 'Docker 專案 '+data.project+'　·　資料格式 '+data.schema+'　·　圖檔 '+(data.art?'離線模式':'本機快取，可向 CDN 下載'));
  if (JSON.stringify(old?.log)!==JSON.stringify(data.log)) {
    const records = data.log.map(record=>{
      const div=document.createElement('div'), t=document.createElement('time');
      t.textContent=record.time;
      div.append(t, document.createTextNode(record.text));
      return div;
    });
    el('log').replaceChildren(...(records.length ? records : ['目前沒有執行紀錄。']));
  }
  convert();
}
async function request(path,body) {
  const options = {cache:'no-store', redirect:'error', credentials:'omit',
    headers:{'X-Host-Key':key},signal:AbortSignal.timeout(6500)};
  if (body) {
    options.method='POST';
    options.headers['Content-Type']='application/json';
    options.body=JSON.stringify(body);
  }
  const res=await fetch(path,options);
  if (res.status===403) throw Error('此分頁沒有管理權限，請在房主電腦雙擊 Start.cmd 重新開啟。');
  const data=await res.json();
  if(!res.ok) throw Error(data.message||'操作未完成，請重試。');
  return data;
}
async function refresh() {
  if(finished || reading || pending) return;
  const id=seq;
  reading=true;
  try {
    const data=await request('/state');
    if (id!==seq || finished) return;
    if(fails) setError('');
    fails=0;
    render(data);
  } catch(e) {
    if(id!==seq || finished) return;
    fails++;
    if(current) render(current);
    setError(e.message.includes('管理權限')?e.message:'控制台已離線。請雙擊 Start.cmd 重新連線，確認分享狀態。');
  } finally { reading=false; }
}
async function run(action, value='') {
  if (pending||current?.busy||finished||fails) return;
  pending=true;
  seq++;
  setError('');
  if(current) render(current);
  try{
    await request('/action',{action,value});
    if(action==='exit') {
      finished=true;
      label('message','已關閉控制台，可以關閉此分頁。');
      label('badge','已關閉');
      sessionStorage.removeItem(session);
    }
  } catch(e) { setError(e.message || '操作失敗。'); }
  finally { pending=false; await refresh(); }
}
function confirmAction(title, detail, action, value='') {
  label('ask',title);
  label('detail',detail);
  el('accept').onclick=()=>{el('confirm').close();run(action,value);};
  el('confirm').showModal();
  el('cancel').focus();
}
el('cancel').onclick=()=>el('confirm').close();
el('help').onclick=()=>el('guide').showModal();
for (const id of ['start','backup','files','exit']) el(id).onclick=()=>run(id);
el('share').onclick=()=>run('share',el('emails').value);
el('private').onclick=()=>confirmAction('停止分享？','所有遠端玩家會中斷連線。重新開放時會取得新網址。','private');
el('test').onclick=()=>confirmAction('測試三人房間？','另開一組臨時服務，建立三個測試帳號並檢查座位、連線與備份還原。測試會多用一些記憶體，只檢查本機。','test');
el('build').onclick=()=>{
  const source = current.localSource ? 'Docker 會使用這個 Git 專案目前的原始碼，包含尚未提交的修改。'
    : 'Docker 會使用 KiringYJ 已發佈版本的原始碼。';
  confirmAction('從原始碼建置？',source+'首次建置可能需要數十 GB 磁碟、數小時與大量記憶體。請保持啟動視窗開啟。','build');
};
el('release').onclick=()=>confirmAction('改用已發佈版本？','啟動前會先檢查已套用的資料庫更新。','release');
el('stop').onclick=()=>confirmAction('備份並關房？','請先等所有玩家停止操作。會先中斷外部連線，暫停遊戲，完成備份後停止資料庫。','stop');
el('restore').onclick=()=>{
  const file=el('dumps').value;
  confirmAction('切換到之前的進度？','即將還原 '+timeName(file)+' 的所有帳號和戰役。會先備份目前狀態，原資料庫也會保留。請先關閉遊戲分頁。','restore',file);
};
el('emails').oninput=()=>disabled('share',pending||fails||current?.busy||!current?.up||!el('emails').value.trim());
el('invite').oninput=convert;
el('result').onclick=()=>el('result').select();
el('copy').onclick=async()=>{
  const text=el('result').value;
  if (!current?.public || !text || !text.startsWith(current.public+'/')) return;
  try {
    await navigator.clipboard.writeText(text);
    label('copied',el('invite').value.trim()?'已複製房間邀請。若驗證後停在首頁，請再開一次同一連結。':'已複製遊戲首頁網址。新玩家入座請另傳這桌的邀請。');
  } catch {
    el('result').select();label('copied','已選取網址，請按 Ctrl + C 複製。');
  }
};
document.querySelectorAll('main button:not(#help)').forEach(b=>b.disabled=true);
refresh();
setInterval(refresh,1200);

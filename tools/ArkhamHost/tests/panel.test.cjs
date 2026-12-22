// Offline tests, using a minimal DOM adapter and synthetic state.
'use strict';
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const assert=require('node:assert/strict');
const test=require('node:test');
const dir=path.join(__dirname,'..','app');
const html=fs.readFileSync(path.join(dir,'index.html'),'utf8');
const script=fs.readFileSync(path.join(dir,'panel.js'),'utf8');
const local='http://127.0.0.1:3000', external='https://test-one-two.trycloudflare.com';
const gid='1aa1263d-3d04-4da9-8d9b-711baa52e22e';
const fake=()=>({textContent:'',value:'',hidden:false,classList:{toggle(){}},focus(){},append(){},setAttribute(){},
  removeAttribute(){},replaceChildren(){},showModal(){},close(){}});
function panel(){
  const nodes=Object.fromEntries(Array.from(html.matchAll(/\bid="([^"]+)"/g),m=>[m[1],fake()]));
  const state={local,up:false,public:'',count:0,busy:'',status:'',error:'',build:false,latest:[],log:[],art:false};
  const ctx={document:{getElementById:id=>{assert.ok(nodes[id],id+' absent');return nodes[id];},
    createElement:fake,createTextNode:fake,querySelectorAll:()=>[]}, sessionStorage:{getItem:()=>'',removeItem(){}},
    location:{hash:''},URL,setInterval(){},AbortSignal,Option:function(){},fetch:async()=>({ok:true,json:async()=>state})};
  vm.createContext(ctx);
  vm.runInContext(script,ctx);
  return {ctx,nodes,state};
}
test('unique DOM targets and clipboard action',async()=>{
  const ids=Array.from(html.matchAll(/\bid="([^"]+)"/g),m=>m[1]);
  assert.equal(ids.length,new Set(ids).size);
  assert.match(html,/<button [^>]*id="copy"/);
  const {ctx,nodes:n,state:s}=panel();
  await new Promise(setImmediate);
  let written;
  ctx.navigator={clipboard:{writeText:async t=>{written=t;}}};
  ctx.render({...s,up:true,public:external,count:2});
  n.invite.value=local+'/#/games/'+gid+'/join';n.invite.oninput();
  await n.copy.onclick();
  assert.equal(written,external+'/#/games/'+gid+'/join');
  assert.match(n.copied.textContent,/已複製房間邀請/);
});
test('preserves join, claim and optional event paths and uses HTTPS',()=>{
  const {ctx}=panel();
  for(const route of ['join','claim-seat','join?event='+gid]){
    const fragment='#/games/'+gid+'/'+route;
    for(const prefix of [local,'http://localhost:3000',external]){
      assert.equal(ctx.invitation(prefix+'/'+fragment,local,external),external+'/'+fragment);
    }
  }
  assert.equal(ctx.invitation('',local,external),external+'/');
});
test('rejects irrelevant URLs, malformed IDs, query strings containing credentials and control links',()=>{
  const {ctx}=panel();
  const p='/#/games/'+gid+'/join';
  for(const bad of ['file:///a','javascript:alert(0)','http://127.0.0.1:10423'+p,local+'/?password=1'+p.slice(1),
     'http://a@127.0.0.1:3000'+p,'https://unrelated.example'+p,local+p+'?token=test', local+'/#/admin',local+'/#/games/'+gid,local+'/#/games/xx/join']){
    assert.throws(()=>ctx.invitation(bad,local,external));
  }
  assert.throws(()=>ctx.invitation(local+p,local,'https://login.example.net'));
});
test('share button, link conversion and stopping clear stale invites',async()=>{
  const {ctx,nodes:n,state:s}=panel();
  await new Promise(setImmediate);
  assert.equal(n.start.disabled,false);
  assert.equal(n.share.disabled,true);
  ctx.render({...s,up:true});
  assert.equal(n.share.disabled,true);
  n.emails.value='a@example.test';n.emails.oninput();
  assert.equal(n.share.disabled,false);
  ctx.render({...s,up:true,public:external,count:1});
  assert.equal(n.emails.value,'');
  assert.equal(n.sharing.hidden,false);
  assert.equal(n.result.value,external+'/');
  n.invite.value=local+'/#/games/'+gid+'/claim-seat';n.invite.oninput();
  assert.equal(n.result.value,external+'/#/games/'+gid+'/claim-seat');
  n.invite.value='bad';n.invite.oninput();
  assert.equal(n.copy.disabled,true);assert.equal(n.result.value,'');
  ctx.render({...s,up:true});
  assert.equal(n.invite.value,'');
  assert.equal(n.sharing.hidden,true);
  assert.equal(n.result.value,'');
  assert.equal(n.copy.disabled,true);
});
test('phase changes prevent competing actions and display user-facing errors',async()=>{
  const {ctx,nodes:n,state:s}=panel();
  await new Promise(setImmediate);
  ctx.render({...s,up:true,busy:'restore'});
  for(const b of ['test','share','stop','backup','restore','exit'])assert.equal(n[b].disabled,true);
  ctx.render({...s,error:'Docker Desktop'});
  assert.equal(n.trouble.hidden,false);
  assert.equal(n.message.textContent,'Docker Desktop');
  ctx.render({...s,build:true,error:'denied'});
  assert.equal(n.compile.hidden,false);
  assert.equal(n.build.disabled,false);
});

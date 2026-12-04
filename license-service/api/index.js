import { LOADER } from "./assets.js";
import {minifySource,encodeSource} from "./protection.js";
import {signTicket,readTicket} from "./tickets.js";
const ENC = new TextEncoder();
const STATE = 'state-v1.json';
const fail = (message,status=400)=>Object.assign(new Error(message),{status});
const response = (data,status=200)=>new Response(JSON.stringify(data),{status,headers:{'content-type':'application/json; charset=utf-8','cache-control':'no-store','x-content-type-options':'nosniff'}});
export const digest = async value=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',ENC.encode(value))),n=>n.toString(16).padStart(2,'0')).join('');
const now = ()=>Math.floor(Date.now()/1000);
const empty = ()=>({schema:1,keys:{},bans:{},releases:[],active:null,audit:[]});
export async function mutate(bucket,fn){
 for(let i=0;i<10;i++){
  const obj=await bucket.get(STATE),data=obj?await obj.json():empty();
  const result=await fn(data);
  if(result?.readOnly)return result.value;
  const saved=await bucket.put(STATE,JSON.stringify(data),{onlyIf:obj?{etagMatches:obj.etag}:{etagDoesNotMatch:'*'},httpMetadata:{contentType:'application/json'}});
  if(saved)return result;
 }
 throw fail('Conflit de mise à jour. Réessaie.',409);
}
const audit=(s,action,id,actor='admin')=>{s.audit.unshift({at:now(),action,id,actor});s.audit=s.audit.slice(0,1000);};
const hexRandom=()=>Array.from(crypto.getRandomValues(new Uint8Array(20)),n=>n.toString(16).padStart(2,'0')).join('').toUpperCase();
async function body(req,max=16384){if(Number(req.headers.get('content-length'))>max)throw fail('Requête trop volumineuse.',413);const t=await req.text();if(ENC.encode(t).length>max)throw fail('Requête trop volumineuse.',413);try{return JSON.parse(t);}catch{throw fail('JSON invalide.');}}
function clean(value,max=100){return String(value??'').trim().slice(0,max);}
function integer(value,min,max){const n=Number(value);if(!Number.isSafeInteger(n)||n<min||n>max)throw fail('Valeur numérique invalide.');return n;}
async function credential(b){const key=clean(b.key,100).toUpperCase(),hwid=clean(b.hwid,256);if(!/^ZYON-[A-F0-9]{40}$/.test(key)||hwid.length<8)throw fail('Clé ou identifiant invalide.',401);return {id:await digest(key),device:await digest(hwid)};}
function authorize(s,id,device){const k=s.keys[id];if(!k)throw fail('Clé inconnue.',401);if(s.bans[device])throw fail('Appareil banni.',403);if(k.status!=='active')throw fail(k.status==='banned'?'Clé bannie.':'Clé révoquée ou suspendue.',403);if(k.expiresAt&&k.expiresAt<=now())throw fail('Clé expirée.',403);if(k.device&&k.device!==device)throw fail('Clé liée à un autre appareil.',403);return k;}
export async function verify(env,b){const {id,device}=await credential(b);return mutate(env.BUCKET,async s=>{
 const k=authorize(s,id,device),time=now();let changed=false;
 if(!k.device){k.device=device;k.activatedAt=time;if(k.starts==='activation'&&k.duration>0&&!k.expiresAt)k.expiresAt=time+k.duration;audit(s,'activation',id,'client');changed=true;}
 if(!k.lastSeen||time-k.lastSeen>=60){k.lastSeen=time;changed=true;}
 const release=s.releases.find(r=>r.id===s.active)||null;
 const value={ok:true,expiresAt:k.expiresAt||0,serverTime:time,pollSeconds:30,release};
 if(b.download===true&&release){value.ticket=await signTicket(env.ADMIN_TOKEN,{id,device,release:release.id,epoch:k.epoch||0,exp:time+60,nonce:hexRandom()});}
 return changed?value:{readOnly:true,value};
});}
const attempts=new Map();
function throttle(req){const ip=req.headers.get('cf-connecting-ip')||'unknown',t=Date.now(),old=attempts.get(ip);if(attempts.size>10000)attempts.clear();const v=old&&old.until>t?old:{n:0,until:t+60000};v.n++;attempts.set(ip,v);if(v.n>180)throw fail('Trop de requêtes, réessaie dans une minute.',429);}
async function admin(req,env,path){
 if(!env.ADMIN_TOKEN||req.headers.get('authorization')!==`Bearer ${env.ADMIN_TOKEN}`)throw fail('Accès refusé.',401);
 if(req.method==='GET'&&path==='/admin/state'){
  const o=await env.BUCKET.get(STATE),s=o?await o.json():empty();
  return response({keys:Object.values(s.keys).sort((a,b)=>b.createdAt-a.createdAt),releases:s.releases,active:s.active,audit:s.audit,bans:s.bans});
 }
 if(req.method!=='POST')throw fail('Méthode non autorisée.',405);
 const b=await body(req,path==='/admin/releases'?1500000:16384);
 if(path==='/admin/keys'){
  const count=integer(b.count??1,1,100),days=integer(b.days??30,0,36500),starts=b.starts==='creation'?'creation':'activation';
  const made=[];for(let i=0;i<count;i++){const key='ZYON-'+hexRandom();made.push({key,id:await digest(key)});}
  return response(await mutate(env.BUCKET,s=>{
   if(Object.keys(s.keys).length+count>5000)throw fail('Limite de 5 000 clés atteinte.',409);
   for(const item of made){const t=now();s.keys[item.id]={id:item.id,prefix:item.key.slice(0,13),label:clean(b.label),status:'active',createdAt:t,duration:days*86400,starts,expiresAt:starts==='creation'&&days?t+days*86400:0,device:null,activatedAt:null,lastSeen:null};audit(s,'création',item.id);}
   return {ok:true,created:made};
  }));
 }
 const m=path.match(/^\/admin\/keys\/([a-f0-9]{64})\/(status|delete|reset|extend|ban-device)$/);
 if(m){const [,id,action]=m;return response(await mutate(env.BUCKET,s=>{
  const k=s.keys[id];if(!k)throw fail('Clé introuvable.',404);
  if(action==='delete')delete s.keys[id];
  if(action==='status'){if(!['active','suspended','revoked','banned'].includes(b.status))throw fail('Statut invalide.');k.status=b.status;}
  if(action==='reset')k.device=null;
  if(['reset','status','ban-device'].includes(action))k.epoch=(k.epoch||0)+1;
  if(action==='ban-device'){if(!k.device)throw fail('Aucun appareil lié.');s.bans[k.device]={at:now(),reason:clean(b.reason,200)};k.status='banned';}
  if(action==='extend'){const d=integer(b.days,1,36500)*86400;if(k.starts==='activation'&&!k.activatedAt){k.duration+=d;}else if(!k.expiresAt){throw fail('Cette clé est déjà permanente.');}else{k.expiresAt=Math.max(now(),k.expiresAt)+d;}}
  audit(s,action+(action==='status'?':'+b.status:''),id);return {ok:true};
 }));}
 if(path==='/admin/unban'){const id=clean(b.device,64);return response(await mutate(env.BUCKET,s=>{delete s.bans[id];audit(s,'déban-appareil',id);return {ok:true};}));}
 if(path==='/admin/releases'){
  const source=String(b.source||''),version=clean(b.version,64),notes=clean(b.notes,1000);
  if(!/^[\w.-]{1,64}$/.test(version)||source.length<1000||(!source.includes('ZYON-BUILD:')||!source.includes('ZYON-MANAGED: 1')))throw fail('Version ou fichier Lua invalide.');
  let minified;try{minified=minifySource(source);}catch{throw fail('Syntaxe non prise en charge par la protection. Publication refusée.');}
  const id=await digest(source),release={id,version,notes,createdAt:now(),size:ENC.encode(source).length};
  await env.BUCKET.put('releases/'+id+'.lua',source,{onlyIf:{etagDoesNotMatch:'*'},httpMetadata:{contentType:'text/plain'}});
  await env.BUCKET.put('protected-v1/'+id+'.lua',minified,{httpMetadata:{contentType:'text/plain'}});
  return response(await mutate(env.BUCKET,s=>{if(!s.releases.some(r=>r.id===id))s.releases.unshift(release);s.active=id;audit(s,'publication',id);return {ok:true,release};}));
 }
 if(path==='/admin/releases/activate'){return response(await mutate(env.BUCKET,s=>{if(!s.releases.some(r=>r.id===b.id))throw fail('Version introuvable.',404);s.active=b.id;audit(s,'activation-version',b.id);return {ok:true};}));}
 throw fail('Route introuvable.',404);
}
export default {async fetch(req,env){try{
 const path=new URL(req.url).pathname;
 if(path==='/loader.lua'&&req.method==='GET')return new Response(LOADER,{headers:{'content-type':'text/plain; charset=utf-8','cache-control':'no-store'}});
 if(path==='/health')return response({ok:true,service:'ZYON licences'});
 if(!env.BUCKET)throw fail('Stockage non configuré.',503);
 if(path.startsWith('/admin/'))return await admin(req,env,path);
 if(path==='/v1/verify'&&req.method==='POST'){throttle(req);return response(await verify(env,await body(req)));}
 if(path==='/v1/script')return response({ok:false,message:'Protection renforcée : relance le chargeur depuis son URL habituelle.'},410);
 if(path==='/v2/script'&&req.method==='POST'){
  throttle(req);const b=await body(req),{id,device}=await credential(b),claims=await readTicket(env.ADMIN_TOKEN,b.ticket);
  if(claims.id!==id||claims.device!==device||claims.release!==b.release)throw fail('Jeton non valable pour cette licence, cet appareil ou cette version.',403);
  const ticketId=await digest(b.ticket);
  await mutate(env.BUCKET,s=>{
   const k=authorize(s,id,device);if(k.device!==device||(k.epoch||0)!==claims.epoch)throw fail('Autorisation révoquée.',403);
   if(s.active!==claims.release)throw fail('Version active modifiée, réessaie.',409);
   s.usedTickets=Object.fromEntries(Object.entries(s.usedTickets||{}).filter(([,exp])=>exp>now()));
   if(s.usedTickets[ticketId])throw fail('Jeton déjà utilisé.',409);
   k.downloads=(k.downloads||[]).filter(t=>t>now()-600);
   if(k.downloads.length>=12)throw fail('Limite : 12 téléchargements en 10 minutes par licence.',429);
   k.downloads.push(now());s.usedTickets[ticketId]=claims.exp;return {ok:true};
  });
  const cache='protected-v1/'+claims.release+'.lua';let obj=await env.BUCKET.get(cache),minified;
  if(obj)minified=await obj.text();
  else{const raw=await env.BUCKET.get('releases/'+claims.release+'.lua');if(!raw)throw fail('Version indisponible.',404);minified=minifySource(await raw.text());await env.BUCKET.put(cache,minified);}
  const source=encodeSource(minified,id.slice(0,16),claims.release.slice(0,16));
  return response({ok:true,source,sha256:await digest(source),release:claims.release});
 }

 return response({ok:false,message:'Route introuvable.'},404);
 }catch(e){return response({ok:false,message:e.status?e.message:'Erreur serveur.'},e.status||500);}}};

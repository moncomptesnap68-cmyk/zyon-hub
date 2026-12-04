import {PAGE,LOADER,MANAGED,ORIGINAL} from './assets.js';
const headers={'cache-control':'no-store','x-content-type-options':'nosniff','referrer-policy':'no-referrer'};
const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{...headers,'content-type':'application/json; charset=utf-8'}});
async function upstream(env,path,method='GET',body,diagnostic=false){
 if(!env.ADMIN_TOKEN||!env.API_URL)return json({ok:false,code:'CONFIG_MISSING',message:'La liaison au serveur de licences n’est pas configurée.'},503);
 try{
  const r=await fetch(env.API_URL.replace(/\/$/,'')+'/admin/'+path,{method,headers:{authorization:'Bearer '+env.ADMIN_TOKEN,'content-type':'application/json','accept':'application/json','user-agent':'ZYON-Administration/2.0'},body,redirect:'manual'});
  if(r.status>=300&&r.status<400)return json({ok:false,code:'API_REDIRECT',message:'L’adresse du serveur de licences redirige vers une autre page. La liaison doit être corrigée.'},502);
  const text=await r.text();let data;
  try{data=JSON.parse(text)}catch{return json({ok:false,code:'UPSTREAM_FORMAT',upstreamStatus:r.status,message:'Le serveur de licences a renvoyé une réponse inattendue (HTTP '+r.status+'). Réessaie dans un instant.'},502);}
  if(!r.ok){const message=r.status===401?'La liaison sécurisée au serveur doit être rétablie.':data?.message||'Le serveur de licences a refusé cette action.';return json({ok:false,code:r.status===401?'API_AUTH':'API_REQUEST',message,upstreamStatus:r.status},r.status>=500?502:r.status);}
  return json(data);
 }catch(e){return json({ok:false,code:'API_UNREACHABLE',message:'Le tableau ne peut pas joindre le serveur de licences. Tes données sont conservées ; réessaie dans un instant.',...(diagnostic?{diagnostic:String(e.message).split(env.ADMIN_TOKEN).join('[redacted]').slice(0,300)}:{})},502);}
}
export default {async fetch(req,env){
 const u=new URL(req.url),path=u.pathname;
 // Service diagnostic requires both platform-private access and the server secret.
 if(path==='/internal/health'&&req.method==='GET'&&env.ADMIN_TOKEN&&req.headers.get('authorization')==='Bearer '+env.ADMIN_TOKEN){
  const r=await upstream(env,'state','GET',undefined,true),data=await r.json();return json(r.ok?{ok:true,keys:data.keys.length,activeVersion:data.active}:data,r.status);
 }
 if(path==='/internal/self-test'&&req.method==='POST'&&env.ADMIN_TOKEN&&req.headers.get('authorization')==='Bearer '+env.ADMIN_TOKEN){
  const created=await upstream(env,'keys','POST',JSON.stringify({count:1,days:1,label:'Diagnostic temporaire — suppression automatique'}));
  const result=await created.json();if(!created.ok)return json(result,created.status);
  const id=result.created?.[0]?.id;if(!id)return json({ok:false,message:'La création de test n’a pas renvoyé de référence.'},502);
  const removed=await upstream(env,'keys/'+id+'/delete','POST','{}');
  if(!removed.ok)return json({ok:false,message:'Clé de test créée mais nettoyage à terminer.',testKeyId:id},502);
  return json({ok:true,message:'Création et suppression de clé vérifiées depuis le tableau.'});
 }
 const email=req.headers.get('oai-authenticated-user-email')?.trim().toLowerCase();
 if(!req.headers.get('oai-authenticated-user-id'))return json({ok:false,code:'SIGN_IN_REQUIRED',message:'Ta session a expiré. Reconnecte-toi avec ton compte ChatGPT.'},401);
 if(!env.OWNER_EMAIL)return json({ok:false,code:'OWNER_NOT_CONFIGURED',message:'Le compte propriétaire doit être configuré.'},503);
 if(email!==env.OWNER_EMAIL.trim().toLowerCase())return json({ok:false,code:'OWNER_ONLY',message:'Ce tableau est réservé à son propriétaire.'},403);
 if(path==='/control-api/profile')return json({ok:true,email,owner:true});
 const prefix=path.startsWith('/control-api/')?'/control-api/':path.startsWith('/api/')?'/api/':null;
 if(prefix){
  if(!['GET','POST'].includes(req.method))return json({ok:false,message:'Méthode refusée.'},405);
  if(req.method==='POST'&&req.headers.get('origin')!==u.origin)return json({ok:false,code:'ORIGIN_REJECTED',message:'Cette action doit être effectuée depuis le tableau ouvert dans ton navigateur.'},403);
  const route=path.slice(prefix.length);
  if(req.method==='GET'&&route!=='state')return json({ok:false,message:'Introuvable.'},404);
  const text=req.method==='POST'?await req.text():undefined;
  if(text&&new TextEncoder().encode(text).length>1500000)return json({ok:false,message:'Fichier trop volumineux.'},413);
  return upstream(env,route,req.method,text);
 }
 const files={'/download/loader.lua':LOADER,'/download/managed.lua':MANAGED,'/download/original.lua':ORIGINAL};
 if(req.method==='GET'&&files[path])return new Response(files[path],{headers:{...headers,'content-type':'text/plain; charset=utf-8','content-disposition':'attachment; filename="ZYON_'+path.split('/').pop()+'"'}});
 if(path!=='/'||req.method!=='GET')return json({ok:false,message:'Introuvable.'},404);
 return new Response(PAGE,{headers:{...headers,'content-type':'text/html; charset=utf-8','content-security-policy':"default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'"}});
}};

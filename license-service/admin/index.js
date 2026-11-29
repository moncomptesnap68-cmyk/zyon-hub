import {PAGE,LOADER,MANAGED,ORIGINAL} from './assets.js';
const headers={'cache-control':'no-store','x-content-type-options':'nosniff','referrer-policy':'no-referrer'};
const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{...headers,'content-type':'application/json'}});
export default {async fetch(req,env){
 const u=new URL(req.url),path=u.pathname;
 if(!req.headers.get('oai-authenticated-user-id'))return json({ok:false,message:'Connecte-toi avec ton compte ChatGPT.'},401);
 if(path.startsWith('/api/')){
  if(!env.ADMIN_TOKEN||!env.API_URL)return json({ok:false,message:'Liaison serveur non configurée.'},503);
  if(!['GET','POST'].includes(req.method))return json({ok:false,message:'Méthode refusée.'},405);
  if(req.method==='POST'&&req.headers.get('origin')!==u.origin)return json({ok:false,message:'Origine refusée.'},403);
  const route='/admin/'+path.slice(5);
  try{
   const r=await fetch(env.API_URL+route,{method:req.method,headers:{'authorization':'Bearer '+env.ADMIN_TOKEN,'content-type':'application/json'},body:req.method==='POST'?req.body:undefined,redirect:'error'});
   return new Response(r.body,{status:r.status,headers:{...headers,'content-type':'application/json'}});
  }catch{return json({ok:false,message:'API indisponible. Réessaie.'},502);}
 }
 const files={'/download/loader.lua':LOADER,'/download/managed.lua':MANAGED,'/download/original.lua':ORIGINAL};
 if(req.method==='GET'&&files[path])return new Response(files[path],{headers:{...headers,'content-type':'text/plain; charset=utf-8','content-disposition':'attachment; filename="ZYON_'+path.split('/').pop()+'"'}});
 if(path!=='/'||req.method!=='GET')return json({ok:false,message:'Introuvable.'},404);
 return new Response(PAGE,{headers:{...headers,'content-type':'text/html; charset=utf-8','content-security-policy':"default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'"}});
}};

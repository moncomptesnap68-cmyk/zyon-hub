import {luaparse,luamin} from './vendor.js';
const opts={luaVersion:'5.3',scope:true,comments:false};
// Normalize only simple Luau compound assignments, outside strings/comments.
// More complex Luau syntax is rejected instead of silently transformed.
export function minifySource(source){
 luaparse.parse(source,{...opts,wait:true});let token,prev=null,beforePrev=null,changes=[];
 for(;;){token=luaparse.lex();if(token.type===luaparse.tokenTypes.EOF)break;
  if(['+','-','*','/'].includes(token.value)&&source[token.range[1]]==='='){
   if(!prev||prev.type!==luaparse.tokenTypes.Identifier||beforePrev?.value==='.'||beforePrev?.value===':')throw Error('Affectation Luau complexe non prise en charge.');
   changes.push({start:token.range[0],end:token.range[1]+1,text:'= '+prev.value+' '+token.value});
  }beforePrev=prev;prev=token;
 }
 for(const c of changes.reverse())source=source.slice(0,c.start)+c.text+source.slice(c.end);
 const result=luamin.minify(luaparse.parse(source,opts));
 luaparse.parse(result,opts);return result;
}
export function encodeSource(minified,recipient,release){
 const key=crypto.getRandomValues(new Uint8Array(16)),bytes=new TextEncoder().encode(minified);
 const hex=Array.from(bytes,(b,i)=>(b^key[i%key.length]).toString(16).padStart(2,'0')).join('');
 return `-- ZYON protected-v1 | recipient ${recipient} | release ${release}\nreturn (function() local k={${Array.from(key).join(',')}} local h="${hex}" local t={} for i=1,#h,2 do local n=(i+1)/2 t[n]=string.char(bit32.bxor(tonumber(h:sub(i,i+1),16),k[(n-1)%#k+1])) end local s=table.concat(t) local f,e=loadstring(s,"=ZYON") assert(f,e) return f() end)()`;
}

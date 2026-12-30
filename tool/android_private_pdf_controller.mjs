// Local prototype only. No network request, persistent storage, UI, or native
// bridge callback. Host transfers bounded base64 slices via evaluateJavascript.
import {extractPrivatePdf} from "./bridge.mjs";
const MAX_BYTES=256*1024;
const MAX_B64=Math.ceil(MAX_BYTES/3)*4;
const MAX_REPLY=2*1024*1024;
let input="", reply=null, started=false;
const status=code=>JSON.stringify({status:code});
globalThis.studyDeckNativePdfAppend=part=>{
  if(started||typeof part!=="string"||part.length<1||part.length>16*1024||
     !/^[A-Za-z0-9+/]+={0,2}$/.test(part)||input.length+part.length>MAX_B64)return false;
  if(input.includes("="))return false;
  input+=part;return true;
};
globalThis.studyDeckNativePdfStart=()=>{
  if(started||!input)return false;
  started=true;
  try{
    const decoded=atob(input);input="";
    if(decoded.length>MAX_BYTES){reply=status("too_large");return true;}
    const bytes=Uint8Array.from(decoded, c=>c.charCodeAt(0));
    void extractPrivatePdf(bytes).then(result=>{
      const raw=JSON.stringify(result);reply=raw.length<=MAX_REPLY?raw:status("too_complex");
    },()=>{reply=status("unavailable");});
  }catch(_){input="";reply=status("invalid");}
  return true;
};
globalThis.studyDeckNativePdfLength=()=>reply===null?-1:reply.length;
globalThis.studyDeckNativePdfRead=(offset,count)=>
  reply!==null&&Number.isSafeInteger(offset)&&Number.isSafeInteger(count)&&
  offset>=0&&count>0&&count<=8192&&offset<=reply.length-count?
    reply.slice(offset,offset+count):null;

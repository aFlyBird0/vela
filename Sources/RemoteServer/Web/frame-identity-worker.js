'use strict';
// Read only Vela's user-data SEI. Encoded video is always forwarded unchanged.
const velaIdentityUuid=[86,101,108,97,70,114,97,109,101,73,68,45,118,49,0,1];
const velaTextDecoder=typeof TextDecoder==='function'?new TextDecoder():null;
function velaFrameIdentity(buffer,rtpTimestamp){
  const bytes=new Uint8Array(buffer,0,Math.min(buffer.byteLength,65536));
  const limit=bytes.length;
  function nextStart(from){
    for(let p=from;p+3<limit;p++){
      if(bytes[p]===0&&bytes[p+1]===0){
        if(bytes[p+2]===1)return [p,p+3];
        if(bytes[p+2]===0&&bytes[p+3]===1)return [p,p+4];
      }
    }
    return null;
  }
  let current=nextStart(0);
  while(current&&current[1]<limit){
    const next=nextStart(current[1]);
    const start=current[1],end=next?next[0]:limit;
    const nalType=bytes[start]&31;
    if(nalType===6){
      const rbsp=[];let zeros=0;
      for(let j=start+1;j<end;j++){const byte=bytes[j];if(zeros>=2&&byte===3){zeros=0;continue;}rbsp.push(byte);zeros=byte===0?zeros+1:0;}
      let cursor=0;
      while(cursor+2<=rbsp.length){
        let type=0,size=0;
        while(cursor<rbsp.length&&rbsp[cursor]===255){type+=255;cursor++;}
        if(cursor>=rbsp.length)break;type+=rbsp[cursor++];
        while(cursor<rbsp.length&&rbsp[cursor]===255){size+=255;cursor++;}
        if(cursor>=rbsp.length)break;size+=rbsp[cursor++];
        if(size>rbsp.length-cursor)break;
        if(type===5&&size>16&&size<=528){
          let match=true;
          for(let k=0;k<16;k++){if(rbsp[cursor+k]!==velaIdentityUuid[k]){match=false;break;}}
          if(match&&velaTextDecoder){
            try{const marker=JSON.parse(velaTextDecoder.decode(Uint8Array.from(rbsp.slice(cursor+16,cursor+size))));return {...marker,type:'frame',rtpTimestamp};}catch{}
          }
        }
        cursor+=size;
      }
    }else if(nalType>=1&&nalType<=5){
      break;
    }
    current=next;
  }
  return null;
}
if(typeof module!=='undefined')module.exports={velaFrameIdentity};
if(typeof self!=='undefined'){
  let enabled=false;
  const pipe=(readable,writable)=>readable.pipeThrough(new TransformStream({transform(frame,controller){
    if(enabled){try{const timestamp=frame.getMetadata?.().rtpTimestamp??frame.timestamp;
      const marker=velaFrameIdentity(frame.data,timestamp);if(marker)self.postMessage(marker);
    }catch{}}
    controller.enqueue(frame);
  }})).pipeTo(writable).catch(()=>self.postMessage({type:'unavailable'}));
  self.onmessage=event=>{
    if(event.data.type==='enabled')enabled=event.data.enabled===true;
    if(event.data.type==='streams')pipe(event.data.readable,event.data.writable);
  };
  self.onrtctransform=event=>pipe(event.transformer.readable,event.transformer.writable);
}

// Browser integration checks for the synthetic session fixture (no real desktop input).
// Load after client-core.js/app.js with __inputs populated by the mock control channel,
// then await runTouchChecks(). Synthetic pointer capture is stubbed explicitly below.
window.runTouchChecks=async()=>{
 const screen=document.getElementById('screen'),$=id=>document.getElementById(id),results=[];
 const assert=(ok,label)=>{if(!ok)throw Error(label);results.push(label);};
 const wait=ms=>new Promise(r=>setTimeout(r,ms));
 // Synthetic PointerEvents do not register active browser pointer IDs.
 screen.setPointerCapture=()=>{};
 $('password').value='fixture';$('login-form').requestSubmit();await wait(200);
 assert(!$('desktop').hidden,'fixture connected');
 const reset=()=>{$('release').click();window.__inputs.length=0;};
 const event=(type,id,x,y)=>screen.dispatchEvent(new PointerEvent(type,{pointerId:id,pointerType:'touch',clientX:x,clientY:y,bubbles:true,cancelable:true}));
 const points=()=>{const r=$('surface').getBoundingClientRect();return [0,1,2,3].map(i=>({x:r.left+Math.min(r.width*.3,100)+i*30,y:r.top+Math.min(r.height*.55,240)}));};
 const down=(ps,n=4)=>ps.slice(0,n).forEach((p,i)=>event('pointerdown',i+1,p.x,p.y));
 const move=(ps,dx,dy,n=4)=>ps.slice(0,n).forEach((p,i)=>event('pointermove',i+1,p.x+dx,p.y+dy));
 const up=ps=>ps.forEach((p,i)=>event('pointerup',i+1,p.x,p.y));
 const arrows=()=>__inputs.filter(e=>e.type==='key'&&e.action==='down'&&e.code.startsWith('Arrow'));
 for(const mode of ['trackpad','direct']){
  $('touch-mode').value=mode;$('touch-mode').dispatchEvent(new Event('change'));
  for(const [dx,dy,code] of [[-80,0,'ArrowRight'],[80,0,'ArrowLeft'],[0,-80,'ArrowUp']]){
   reset();const ps=points();down(ps);move(ps,dx,dy);move(ps,dx*2,dy*2);up(ps);await wait(20);
   assert(arrows().length===1&&arrows()[0].code===code&&arrows()[0].modifiers.join()==='control',`${mode} ${code} exactly once with control`);
   assert(!__inputs.some(e=>e.type==='scroll'||e.type==='pointer'),`${mode} ${code} no scroll, click or drag`);
   assert(__inputs.filter(e=>e.type==='key').map(e=>`${e.action}:${e.code}`).join()==='down:ControlLeft,down:'+code+',up:'+code+',up:ControlLeft',`${mode} ${code} releases keys`);
  }
 }
 for(const [dx,dy,label] of [[0,80,'down'],[30,0,'short'],[80,80,'diagonal']]){
  reset();const ps=points();down(ps);move(ps,dx,dy);up(ps);assert(!arrows().length&&!__inputs.some(e=>e.type==='pointer'||e.type==='scroll'),`${label} motion ignored`);
 }
 reset();let ps=points();down(ps);move(ps,-120,0,1);up(ps);assert(!arrows().length,'one moving finger cannot trigger four-finger action');
 reset();ps=points();down(ps,3);move(ps,-100,0,3);up(ps);assert(!arrows().length&&!__inputs.some(e=>e.type==='scroll'),'three fingers ignored');
 reset();ps=points();down(ps);event('pointerdown',5,ps[0].x+130,ps[0].y);event('pointerup',5,ps[0].x+130,ps[0].y);move(ps,-100,0);up(ps);assert(!arrows().length,'five-finger chord cannot become four-finger action');
 reset();ps=points();down(ps);event('pointerup',4,ps[3].x,ps[3].y);event('pointerdown',4,ps[3].x,ps[3].y);move(ps,-100,0);up(ps);assert(!arrows().length,'lifting and replacing a finger cannot retrigger');
 reset();ps=points();down(ps);event('pointercancel',1,ps[0].x,ps[0].y);move(ps,-100,0);up(ps);assert(!arrows().length,'cancel stops gesture');
 reset();ps=points();down(ps);window.dispatchEvent(new Event('blur'));move(ps,-100,0);up(ps);assert(!arrows().length,'blur stops gesture');
 for(const [action,code] of [['previous','ArrowLeft'],['next','ArrowRight'],['overview','ArrowUp']]){
  reset();document.querySelector(`[data-desktop-action="${action}"]`).click();assert(arrows().length===1&&arrows()[0].code===code,`${action} button sends shortcut`);
 }
 reset();$('view-only').click();__inputs.length=0;ps=points();down(ps);move(ps,-100,0);up(ps);document.querySelector('[data-desktop-action="next"]').click();assert(!__inputs.length&&[...document.querySelectorAll('[data-desktop-action]')].every(b=>b.disabled),'view-only disables gestures and buttons');$('view-only').click();
 for(const mode of ['trackpad','direct']){
  $('touch-mode').value=mode;$('touch-mode').dispatchEvent(new Event('change'));reset();ps=points();down(ps,2);await wait(140);move(ps,0,-40,2);up(ps);
  assert(__inputs.some(e=>e.type==='scroll'&&e.deltaY>0)&&!__inputs.some(e=>e.type==='pointer'||e.type==='key'),`${mode} two-finger scroll preserved`);
  reset();ps=points();down(ps,1);up(ps);assert(__inputs.filter(e=>e.type==='pointer').map(e=>e.action).join()==='down,up',`${mode} tap preserved`);
 }
 reset();ps=points();down(ps,1);move(ps,20,10,1);await wait(30);up(ps);assert(__inputs.filter(e=>e.type==='pointer'&&e.action!=='move').map(e=>e.action).join()==='down,up','direct drag preserved');
 reset();ps=points();down(ps,1);await wait(650);up(ps);assert(__inputs.filter(e=>e.type==='pointer').map(e=>`${e.action}:${e.button}`).join()==='down:2,up:2','long press right click preserved');
 reset();$('drag-toggle').click();__inputs.length=0;ps=points();down(ps);move(ps,-80,0);up(ps);assert(__inputs.some(e=>e.type==='pointer'&&e.action==='up')&&!__inputs.some(e=>e.type==='pointer'&&e.action==='down')&&arrows().length===1&&$('drag-toggle').getAttribute('aria-pressed')==='false','four fingers release active drag');
 reset();return {passed:results.length,results};
};

window.runTrackpadAreaChecks=async()=>{
 const $=id=>document.getElementById(id),results=[],pad=$('trackpad-area');
 const assert=(value,label)=>{if(!value)throw Error(label);results.push(label);};
 const wait=ms=>new Promise(resolve=>setTimeout(resolve,ms));
 const mode=$('touch-mode').value,peer=__peer;
 const open=document.querySelector('[data-panel="mouse-panel"]');
 const reset=()=>{$('release').click();__inputs.length=0;};
 pad.setPointerCapture=()=>{};
 const event=(type,id,x,y)=>pad.dispatchEvent(new PointerEvent(type,{pointerId:id,pointerType:'touch',clientX:x,clientY:y,bubbles:true,cancelable:true}));
 try{
  if($('mouse-panel').hidden)open.click();
  document.querySelector('[data-touch-mode="trackpad"]').click();
  await wait(60);
  assert(!pad.hidden&&pad.clientHeight>=100,'trackpad mode exposes a usable dedicated control area');
  assert(localStorage.getItem('vela.touchMode')==='trackpad','trackpad selection is remembered');
  const rect=pad.getBoundingClientRect(),x=rect.left+30,y=rect.top+30;
  const origin={...lastPoint};reset();
  event('pointerdown',101,x,y);event('pointermove',101,x+25,y+10);await wait(25);event('pointerup',101,x+25,y+10);
  assert(lastPoint.x>origin.x&&__inputs.some(input=>input.type==='pointer'&&input.action==='move'),'sliding moves the remote pointer relatively');
  assert(!__inputs.some(input=>input.type==='pointer'&&input.action!=='move'),'sliding alone does not click or drag');
  reset();event('pointerdown',101,x,y);event('pointerup',101,x,y);
  assert(__inputs.filter(input=>input.type==='pointer').map(input=>input.action).join()==='down,up','tap produces a left click');
  reset();event('pointerdown',101,x,y);event('pointerdown',102,x+50,y);event('pointerup',101,x,y);event('pointerup',102,x+50,y);
  assert(__inputs.filter(input=>input.type==='pointer').map(input=>input.button).join()==='2,2','two-finger tap produces one right click');
  const zoom=$('zoom').value;$('zoom').value='2';$('zoom').dispatchEvent(new Event('change'));reset();
  event('pointerdown',101,x,y);event('pointerdown',102,x+50,y);await wait(140);
  event('pointermove',101,x+10,y-30);event('pointermove',102,x+60,y-30);await wait(25);
  event('pointerup',101,x+10,y-30);event('pointerup',102,x+60,y-30);
  assert(__inputs.some(input=>input.type==='scroll'&&input.deltaY>0&&input.deltaX<0)&&$('zoom').value==='2','two-finger pad motion scrolls both axes even when the video is zoomed');
  reset();$('drag-toggle').click();__inputs.length=0;
  event('pointerdown',101,x,y);event('pointermove',101,x+20,y);event('pointerup',101,x+20,y);
  assert(!$('mouse-panel').hidden&&$('drag-toggle').getAttribute('aria-pressed')==='true','drag stays active while using the pad');
  document.querySelector('[data-touch-mode="direct"]').click();
  assert(pad.hidden&&__inputs.some(input=>input.type==='release')&&$('drag-toggle').getAttribute('aria-pressed')==='false','switching to direct mode hides the pad and releases dragging');
  document.querySelector('[data-touch-mode="trackpad"]').click();reset();
  event('pointerdown',101,x,y);event('pointercancel',101,x,y);event('pointerup',101,x,y);
  assert(!__inputs.some(input=>input.type==='pointer'),'canceled pad input cannot become a click');
  $('view-only').click();__inputs.length=0;event('pointerdown',101,x,y);event('pointerup',101,x,y);
  assert(!__inputs.length&&pad.getAttribute('aria-disabled')==='true','view-only blocks the pad');$('view-only').click();
  for(const language of ['zh-Hans','en']){
   await VelaI18n.setLanguage(language);
   assert(pad.getAttribute('aria-label')===VelaI18n.t('Remote trackpad')&&$('mouse-panel').scrollWidth<=$('mouse-panel').clientWidth+1,`${language}: pad labels localize and fit the panel`);
  }
  $('zoom').value=zoom;$('zoom').dispatchEvent(new Event('change'));
  assert(__peer===peer,'trackpad operations preserve the existing peer');
 }finally{
  reset();$('touch-mode').value=mode;$('touch-mode').dispatchEvent(new Event('change'));
  if(!$('mouse-panel').hidden)open.click();
 }
 return {passed:results.length,results};
};

window.runTrackpadMultiFingerChecks=async()=>{
 const $=id=>document.getElementById(id),pad=$('trackpad-area'),results=[];
 const assert=(value,label)=>{if(!value)throw Error(label);results.push(label);};
 const wait=ms=>new Promise(resolve=>setTimeout(resolve,ms));
 if($('mouse-panel').hidden)openPanel('mouse-panel');
 $('touch-mode').value='trackpad';$('touch-mode').dispatchEvent(new Event('change'));
 pad.setPointerCapture=()=>{};
 const rect=pad.getBoundingClientRect(),points=[0,1,2,3,4].map(i=>({x:rect.left+25+i*25,y:rect.top+65}));
 const event=(type,i,dx=0,dy=0)=>pad.dispatchEvent(new PointerEvent(type,{pointerId:200+i,pointerType:'touch',clientX:points[i].x+dx,clientY:points[i].y+dy,bubbles:true,cancelable:true}));
 const reset=()=>{release();setPoint({x:.5,y:.5});__inputs.length=0;};
 const down=n=>{for(let i=0;i<n;i++)event('pointerdown',i);};
 const move=(n,dx,dy)=>{for(let i=0;i<n;i++)event('pointermove',i,dx,dy);};
 const up=n=>{for(let i=0;i<n;i++)event('pointerup',i);};
 const clicks=()=>__inputs.filter(input=>input.type==='pointer'&&input.action!=='move');
 try{
  reset();down(1);up(1);down(1);up(1);
  assert(clicks().map(input=>input.action).join()==='down,up,down,up','two one-finger taps emit two complete left clicks');
  reset();down(3);move(3,30,12);await wait(25);up(3);
  assert(clicks().map(input=>input.action).join()==='down,up'&&clicks().every(input=>input.button===0),'three-finger movement holds and releases the left button');
  assert(__inputs.some(input=>input.type==='pointer'&&input.action==='move')&&!__inputs.some(input=>input.type==='scroll'||input.type==='key'),'three-finger drag moves without scrolling or switching desktops');
  reset();down(3);up(3);assert(!__inputs.length,'three-finger tap causes no accidental click');
  reset();down(3);event('pointermove',0,40,0);await wait(25);up(3);assert(!clicks().length,'one moving finger does not start a three-finger drag');
  for(const [dx,dy,code] of [[-80,0,'ArrowRight'],[80,0,'ArrowLeft'],[0,-80,'ArrowUp'],[0,80,'ArrowDown']]){
   reset();down(4);move(4,dx,dy);move(4,dx*2,dy*2);up(4);
   assert(__inputs.filter(input=>input.type==='key'&&input.action==='down').map(input=>input.code).join()===`ControlLeft,${code}`,`four fingers send ${code} once`);
   assert(!clicks().length&&!__inputs.some(input=>input.type==='scroll'),`${code} emits no mouse action`);
  }
  reset();down(3);move(3,25,0);await wait(25);event('pointerdown',3);move(4,-80,0);up(4);
  assert(clicks().map(input=>input.action).join()==='down,up'&&!__inputs.some(input=>input.type==='key'),'adding a fourth finger ends a committed drag without changing desktops');
  reset();down(3);move(3,25,0);await wait(25);event('pointerup',2);move(2,40,0);up(2);
  assert(clicks().map(input=>input.action).join()==='down,up'&&!__inputs.some(input=>input.type==='scroll'),'lifting one drag finger releases without turning the remaining pair into scrolling');
  reset();down(2);await wait(140);move(2,0,-30);await wait(25);event('pointerdown',2);move(3,30,0);up(3);
  assert(!clicks().length&&__inputs.some(input=>input.type==='scroll'),'adding a third finger to committed scrolling cannot start a drag');
  reset();down(5);move(4,-80,0);up(5);
  assert(!__inputs.some(input=>input.type==='key'||input.type==='pointer'||input.type==='scroll'),'five-finger input is ignored');
  reset();down(3);move(3,25,0);await wait(25);window.dispatchEvent(new Event('blur'));up(3);
  assert(__inputs.some(input=>input.type==='release')&&touchGesture===null,'blur releases an active three-finger drag');
  reset();down(3);move(3,25,0);await wait(25);event('pointercancel',0);up(3);
  assert(__inputs.some(input=>input.type==='release')&&touchGesture===null,'pointer cancellation releases a three-finger drag');
  reset();$('view-only').click();__inputs.length=0;down(3);move(3,30,0);up(3);down(4);move(4,-80,0);up(4);
  assert(!__inputs.length,'view-only rejects three- and four-finger actions');$('view-only').click();
 }finally{release();closePanels();}
 return {passed:results.length,results};
};

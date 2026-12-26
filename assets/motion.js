'use strict';
/* How things move. Everything here is short, and is left out when the phone is set to remove animations. */
const still=matchMedia('(prefers-reduced-motion:reduce)').matches,EASE='cubic-bezier(.2,.75,.25,1)',BP=window.Phone;
const act=(el,frames,ms,o)=>still||!el||!el.animate?null:el.animate(frames,{duration:ms,easing:EASE,fill:'backwards',...o});
const tap=firm=>{if(BP&&BP.tick)BP.tick(!!firm)};
/* move: -1 comes from the left, 1 from the right, 0 rises in place. busy: until when a new drawing would cut a movement short. */
let move=0,busy=0,waiting=[],hello=document.getElementById('hello');
const quietFor=ms=>busy=Math.max(busy,performance.now()+ms);
/* Work that should start only once the opening screen lifts. */
const later=fn=>hello?waiting.push(fn):fn();
document.addEventListener('touchstart',()=>{},{passive:true});
document.addEventListener('click',e=>{const b=e.target.closest&&e.target.closest('button,summary');if(!b||b.disabled)return;if(b.matches('.kc-btn-primary:not(.plus)'))tap(true);else if(b.matches('nav button,summary,[role=switch],[aria-pressed],.cg button,.seg button,.key'))tap(false)},true);

/* A switch or a chosen part is drawn again after a tap. It then slides from where it was. */
let flip='',flipAt=0;
const flipped=k=>{flip=k;flipAt=performance.now()};
function swt(on,k){const t=document.createElement('span'),s=document.createElement('span');t.className='kc-switch-thumb';s.className='kc-switch';s.setAttribute('aria-checked',String(on));s.setAttribute('data-tone','accent');s.append(t);if(k&&k===flip&&performance.now()-flipAt<900){const x=['none','translateX(20px)'];act(t,[{transform:x[on?0:1]},{transform:x[on?1:0]}],240)}return s}

/* Review: the sorted card leaves, the next one comes up. */
let dealt=false;
function fly(dir,from=0){const c=document.querySelector('.one');dealt=true;quietFor(380);if(still||!c)return;const r=c.getBoundingClientRect(),g=c.cloneNode(true);g.className='kc-surface ghost';g.setAttribute('aria-hidden','true');g.inert=true;g.style.cssText=`left:${r.left-from}px;top:${r.top}px;width:${r.width}px;height:${r.height}px`;document.body.append(g);const a=act(g,[{transform:`translateX(${from}px) rotate(${from/40}deg)`,opacity:1},{transform:`translateX(${dir*innerWidth}px) rotate(${dir*5}deg)`,opacity:0}],330,{fill:'both'});if(a)a.onfinish=()=>g.remove();else g.remove()}
/* A card can be pushed to the left to skip it. */
function swipe(c,skip){let x,y,d=0,on=null;c.addEventListener('touchstart',e=>{x=e.touches[0].clientX;y=e.touches[0].clientY;d=0;on=e.touches.length>1?false:null},{passive:true});
 c.addEventListener('touchmove',e=>{if(on===false)return;const a=e.touches[0].clientX-x,b=e.touches[0].clientY-y;if(on===null){if(Math.abs(a)<8&&Math.abs(b)<8)return;on=Math.abs(a)>Math.abs(b)*1.4;if(!on)return}d=a<0?a:a*.15;c.style.transition='none';c.style.transform=`translateX(${d}px) rotate(${d/40}deg)`},{passive:true});
 const end=()=>{if(!on)return;on=null;if(d<-90){tap(false);skip(d)}else{c.style.transition='';c.style.transform=''}};c.addEventListener('touchend',end);c.addEventListener('touchcancel',()=>{d=0;end()})}

/* A sheet follows the finger down, and closes when it is let go far enough down. */
function pull(dlg,close){let x,y,t,d=0,on=false;const back=()=>{dlg.style.transition='';dlg.style.transform=''};
 dlg.addEventListener('touchstart',e=>{on=null;d=0;x=e.touches[0].clientX;y=e.touches[0].clientY;t=performance.now();if(e.touches.length>1||dlg.scrollTop>0||e.target.closest('input[type=range],.pick'))on=false},{passive:true});
 dlg.addEventListener('touchmove',e=>{if(on===false)return;const a=e.touches[0].clientX-x,b=e.touches[0].clientY-y;if(on===null){if(Math.abs(a)<7&&Math.abs(b)<7)return;on=b>0&&b>Math.abs(a)&&dlg.scrollTop<=0;if(!on)return}if(e.cancelable)e.preventDefault();d=Math.max(0,b);dlg.style.transition='none';dlg.style.transform=`translateY(${d}px)`},{passive:false});
 const end=()=>{if(!on)return;on=false;const go=d>130||d>40&&d/(performance.now()-t)>.6;back();if(go){tap(false);close()}};dlg.addEventListener('touchend',end);dlg.addEventListener('touchcancel',()=>{d=0;end()})}

/* The opening screen: the logo as on the icon, a payment drops into the ring, gets its tick, and the ring grows into the one on Home.
   A tap goes straight in. While a finger rests on it, the logo leans towards the finger and waits. */
function lift(fast){if(!hello)return;const x=hello,g=x.querySelector('svg'),home=document.querySelector('.ringb .dn');hello=null;x.style.pointerEvents='none';x.classList.add('off');document.documentElement.classList.remove('wait');quietFor(900);waiting.splice(0).forEach(f=>f());
 if(still){x.remove();return}const r=g.getBoundingClientRect(),h=!fast&&home&&home.getBoundingClientRect(),u=r.width/108;let to='scale(1.12)';if(h&&h.width)to=`translate(${h.left+h.width/2-r.left-54*u}px,${h.top+h.height/2-r.top-56*u}px) scale(${h.width/2/(26.5*u)})`;
 g.style.transformOrigin=`${54/1.08}% ${56/1.08}%`;const at=getComputedStyle(g).transform;act(g,[{transform:at,opacity:1},{transform:to,opacity:h?.9:0,offset:h?.62:1},...(h?[{transform:to,opacity:0}]:[])],h?620:220,{fill:'forwards'});act(x.querySelector('.veil'),[{opacity:1},{opacity:0}],h?300:200,{fill:'forwards',delay:h?170:0});setTimeout(()=>x.remove(),h?640:240)}
function opening(load){const x=hello,off=BP&&BP.mid?BP.mid():0;if(!x){load();return}document.documentElement.classList.add('wait');x.style.setProperty('--mid',(typeof off==='number'?off:0)+'px');
 let held=false,over=false;const g=x.querySelector('svg'),lean=e=>{const t=e.touches[0],a=t.clientX-innerWidth/2,b=t.clientY-innerHeight/2;g.style.setProperty('--lx',a*.07+'px');g.style.setProperty('--ly',b*.07+'px')};
 x.addEventListener('touchstart',e=>{held=performance.now();lean(e)},{passive:true});x.addEventListener('touchmove',lean,{passive:true});
 const up=()=>{g.style.setProperty('--lx','0px');g.style.setProperty('--ly','0px');held=false;if(ready)lift(!over)};x.addEventListener('touchend',up);x.addEventListener('touchcancel',up);
 let ready=false;requestAnimationFrame(()=>requestAnimationFrame(()=>{if(BP&&BP.drawn)BP.drawn();
  /* Loading comes first, while the logo stands still, so that nothing stutters. */
  setTimeout(()=>{try{load()}finally{ready=true;if(still||view!=='home'||document.getElementById('dlg').open){lift(true);return}x.classList.add('go');setTimeout(()=>{over=true;if(!held)lift(false)},820)}},30)}))}

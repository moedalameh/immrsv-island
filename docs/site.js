{
const calm=matchMedia('(prefers-reduced-motion:reduce)').matches,start=v=>v.play().catch(()=>{});
// Recordings play while you can see them. A click or the space bar stops one, or starts it again.
const seen=new IntersectionObserver(l=>l.forEach(({target:v,isIntersecting:on})=>on&&!v.dataset.off?start(v):v.pause()),{threshold:.6});
document.querySelectorAll('.clip,#film').forEach(v=>{
  const still='still'in v.dataset;
  if(!calm&&!still)seen.observe(v);
  if(still){const mouse=e=>e.pointerType==='mouse';v.onpointerenter=e=>mouse(e)&&!calm&&start(v);v.onpointerleave=e=>{if(mouse(e)){v.pause();v.load()}}}
  const turn=e=>{if(v.closest('a'))return;e.preventDefault();if(v.paused){delete v.dataset.off;start(v)}else{v.dataset.off=1;v.pause()}};
  if(v.closest('a'))v.removeAttribute('tabindex');
  v.onclick=turn;v.onkeydown=e=>{if(e.key===' '||e.key==='Enter')turn(e)};
});
// Browsers show a recording's colours a little lighter than the page's. Its first corner is the ground, so this takes the difference out.
const film=document.getElementById('film');
if(film?.requestVideoFrameCallback){const c=film.nextElementSibling,pen=c.getContext('2d'),paint=()=>{pen.drawImage(film,0,0,c.width,c.height);film.style.opacity=0;film.requestVideoFrameCallback(paint)};film.requestVideoFrameCallback(paint)}
// Every state: one kind at a time.
const kinds=[...document.querySelectorAll('.kind')];
if(kinds.length){const pick=()=>{const k=kinds.find(x=>'#'+x.id===location.hash)||kinds[0];kinds.forEach(x=>x.hidden=x!==k);document.querySelectorAll('.kinds a').forEach(a=>a.hash==='#'+k.id?a.setAttribute('aria-current','true'):a.removeAttribute('aria-current'));
  const top=document.querySelector('.kinds').parentElement.querySelector('.head').getBoundingClientRect().bottom+scrollY-120;if(location.hash&&scrollY>top)scrollTo({top,behavior:'instant'})};pick();addEventListener('hashchange',pick)}
document.querySelectorAll('[data-copy]').forEach(b=>b.onclick=async()=>{const t=document.getElementById(b.dataset.copy);try{await navigator.clipboard.writeText(t.textContent);b.textContent='Copied'}catch{getSelection().selectAllChildren(t);b.textContent='Press ⌘C'}setTimeout(()=>b.textContent='Copy',2000)});
}

(() => {
  'use strict';
  const $=id=>document.getElementById(id), root=$('store');
  let data=null,locale={},language='en',kind='weapon',busy=false,pending=null,deadline=null,attempt=0;
  const quantities=new Map();
  const text=(key,fallback)=>locale[key]||fallback||key;
  const money=n=>'$'+Number(n||0).toFixed(2);
  const normalize=s=>String(s).replace(/[٠-٩۰-۹]/g,c=>String(c.charCodeAt(0)-(c<='٩'?1632:1776)));
  const post=(name,payload={})=>fetch(`https://${typeof GetParentResourceName==='function'?GetParentResourceName():'jrs_weapons'}/${name}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(payload)}).then(r=>r.json());
  function status(message,style=''){ $('status').textContent=message||'';$('status').className=style; }
  function buttons(){document.querySelectorAll('.buy,.controls input').forEach(el=>el.disabled=busy);}
  function clearPending(){attempt++;busy=false;pending=null;clearTimeout(deadline);deadline=null;buttons();}
  function render(){
    if(!data)return;
    $('title').textContent=text('title','JRS Weapon Store');$('location').textContent=data.label;
    $('weaponsTab').textContent=text('weapons','Weapons');$('ammoTab').textContent=text('ammo','Ammunition');
    $('cashLabel').textContent=text('balance','Cash');$('cash').textContent=money(data.cash);
    $('close').setAttribute('aria-label',text('close','Close'));$('search').placeholder=text('search','Search products...');
    const needle=$('search').value.trim().toLocaleLowerCase();
    const list=data.items.filter(p=>p.kind===kind&&[p.label,p.label_en,p.label_ar].some(s=>String(s||'').toLocaleLowerCase().includes(needle)));
    $('products').replaceChildren();$('empty').hidden=list.length>0;$('empty').textContent=text('empty');
    document.querySelectorAll('[data-kind]').forEach(el=>el.classList.toggle('active',el.dataset.kind===kind));
    for(const p of list){
      const card=document.createElement('article');card.className='product';card.dataset.product=p.id;
      const art=document.createElement('div');art.className='art';
      const fallback=()=>{art.replaceChildren();const icon=document.createElement('span');icon.className='fallback';icon.textContent=p.kind==='weapon'?'⚔':'▥';art.append(icon);};
      if(p.image&&/^images\/[a-z0-9_]+\.png$/i.test(p.image)){const img=document.createElement('img');img.src=p.image;img.alt='';img.onerror=fallback;art.append(img);}else fallback();
      const title=document.createElement('h2');title.textContent=language==='ar'?(p.label_ar||p.label):(p.label_en||p.label);
      const price=document.createElement('div');price.className='price';price.textContent=money(p.price)+' / '+text(p.kind==='ammo'?'box':'each','each');
      const detail=document.createElement('div');detail.className='detail';detail.textContent=p.rounds?text('rounds','%d rounds per box').replace('%d',p.rounds):'';
      const controls=document.createElement('div');controls.className='controls';
      let input;
      if(p.kind==='ammo'){
        input=document.createElement('input');input.type='text';input.inputMode='numeric';input.maxLength=4;input.value=quantities.get(p.id)||1;input.setAttribute('aria-label',text('quantity','Quantity'));
        input.addEventListener('input',()=>quantities.set(p.id,input.value));controls.append(input);
      }
      const buy=document.createElement('button');buy.type='button';buy.className='buy';buy.textContent=text('buy','Buy');
      buy.addEventListener('click',async()=>{
        if(busy)return;
        const quantity=input?Number(normalize(input.value)):1;
        if(!Number.isSafeInteger(quantity)||quantity<1||quantity>(p.kind==='weapon'?1:data.maxAmmo)){status(text('invalid'),'error');return;}
        busy=true;buttons();status(text('pending'));const token=data.token,currentAttempt=++attempt;
        try{
          const reply=await post('buy',{id:p.id,quantity});
          if(!data||data.token!==token||currentAttempt!==attempt)return;
          if(!reply.ok){clearPending();status(text('invalid'),'error');return;}
          pending=reply.request;
          deadline=setTimeout(()=>{if(data&&data.token===token&&busy){status(text('review'),'error');}},20000);
        }catch{clearPending();status(text('not_ready'),'error');}
      });
      controls.append(buy);card.append(art,title,price,detail,controls);$('products').append(card);
    }
    buttons();
  }
  function close(){root.hidden=true;data=null;clearPending();status('');post('close').catch(()=>{});}
  $('close').addEventListener('click',close);document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!root.hidden)close();});
  $('search').addEventListener('input',render);
  document.querySelectorAll('[data-kind]').forEach(el=>el.addEventListener('click',()=>{kind=el.dataset.kind;render();}));
  window.addEventListener('message',event=>{
    const msg=event.data||{};
    if(msg.action==='store:close'){root.hidden=true;data=null;clearPending();status('');return;}
    if(msg.action==='store:open'&&msg.data&&Array.isArray(msg.data.items)){
      const fresh=!data||data.token!==msg.data.token;
      if(fresh){clearPending();quantities.clear();$('search').value='';kind='weapon';status('');}
      data=msg.data;locale=msg.locale||{};language=msg.language||'en';
      document.documentElement.lang=language;document.documentElement.dir=msg.rtl?'rtl':'ltr';root.hidden=false;render();
    }
    if(msg.action==='store:result'&&data&&msg.data&&msg.data.token===data.token){
      // A result can arrive before the NUI fetch callback assigns its request id.
      if(pending&&msg.data.request!==pending)return;
      clearPending();data.cash=msg.data.cash;status(msg.data.message,msg.data.ok?'success':'error');$('cash').textContent=money(data.cash);
    }
  });
  post('ready').catch(()=>{});
})();

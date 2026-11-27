let token = '', generation = 0;
const $ = id => document.getElementById(id);
const msg = text => { $('message').textContent = text; };
async function api(path, options = {}) {
  const headers = {...options.headers};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (options.body && !(options.body instanceof FormData)) headers['Content-Type'] = 'application/json';
  const r = await fetch('/api'+path, {...options,headers});
  if (!r.ok) { const e = await r.json().catch(()=>({})); throw Error(typeof e.detail==='string'?e.detail:`Erreur ${r.status}`); }
  return r;
}
function action(fn) { return async e => { e?.preventDefault(); try { msg(''); await fn(e); } catch(err) { msg(err.message); } }; }
function button(label, fn) { const b=document.createElement('button'); b.textContent=label; b.onclick=action(fn); return b; }
function paragraph(text) { const p=document.createElement('p'); p.textContent=text; return p; }
$('loginForm').onsubmit=action(async e=>{ const body=Object.fromEntries(new FormData(e.target)); token=(await (await api('/login',{method:'POST',body:JSON.stringify(body)})).json()).token; e.target.reset(); $('login').hidden=true; $('app').hidden=false; $('logout').hidden=false; await refresh(); });
$('logout').onclick=()=>{generation++;token='';$('app').hidden=true;$('login').hidden=false;$('logout').hidden=true;};
$('addForm').onsubmit=action(async e=>{await api('/books',{method:'POST',body:JSON.stringify(Object.fromEntries(new FormData(e.target)))});e.target.reset();await refresh();});
$('search').onchange=action(refresh);
async function refresh() {
  const current=++generation;
  const books=await (await api('/books?q='+encodeURIComponent($('search').value))).json();
  const loans=await (await api('/loans')).json();
  if(current!==generation)return;
  $('count').textContent=`${books.length} livre(s)`; $('available').textContent=`${books.filter(b=>!b.loan_id).length} disponible(s)`;
  $('books').replaceChildren();
  for(const b of books){const card=document.createElement('article');card.className='book';const h=document.createElement('strong');h.textContent=b.title;card.append(h,paragraph(b.author),paragraph(b.loan_id?'Emprunté':'Disponible'));
    if(b.cover){const img=document.createElement('img');img.alt='Couverture';const blob=await (await api(`/books/${b.id}/cover`)).blob();img.src=URL.createObjectURL(blob);img.onload=()=>URL.revokeObjectURL(img.src);card.append(img);}
    card.append(button(b.loan_id?'Rendre':'Emprunter',async()=>{await api(`/books/${b.id}/${b.loan_id?'return':'borrow'}`,{method:'POST'});await refresh();}));
    card.append(button('Modifier',async()=>{const title=prompt('Titre',b.title),author=prompt('Auteur',b.author);if(title&&author){await api(`/books/${b.id}`,{method:'PUT',body:JSON.stringify({title,author})});await refresh();}}));
    const file=document.createElement('input');file.type='file';file.accept='image/png,image/jpeg';file.setAttribute('aria-label','Couverture');file.onchange=action(async()=>{const data=new FormData();data.append('file',file.files[0]);await api(`/books/${b.id}/cover`,{method:'POST',body:data});await refresh();});card.append(file);$('books').append(card);
  }
  $('loans').replaceChildren(...loans.map(l=>paragraph(`${l.title} — ${l.returned_at?'Rendu':'En cours'}`)));
}
$('report').onclick=action(async()=>{const b=$('report');b.disabled=true;try{const {job}=await (await api('/reports',{method:'POST'})).json();for(let i=0;i<60;i++){const {state}=await (await api('/reports/'+job)).json();$('reportStatus').textContent=state;if(state==='FAILURE')throw Error('Échec du rapport');if(state==='SUCCESS'){const blob=await (await api('/reports/'+job+'/download')).blob();const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download='emprunts.pdf';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000);return;}await new Promise(r=>setTimeout(r,1000));}throw Error('Rapport encore en attente');}finally{b.disabled=false;}});

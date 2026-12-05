const menuButton=document.querySelector('.menu-toggle');
const navigation=document.querySelector('.main-nav');
if(menuButton&&navigation){
  menuButton.addEventListener('click',()=>{
    const open=navigation.classList.toggle('open');
    menuButton.setAttribute('aria-expanded',String(open));
  });
  navigation.querySelectorAll('a').forEach(link=>link.addEventListener('click',()=>{
    navigation.classList.remove('open');
    menuButton.setAttribute('aria-expanded','false');
  }));
}
const year=document.querySelector('#year');
if(year)year.textContent=new Date().getFullYear();

const apiBase=(window.AKWAABA_CONFIG?.apiBaseUrl||'').replace(/\/$/,'');
const escapeHtml=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const initials=value=>String(value||'P').trim().split(/\s+/).slice(0,2).map(part=>part[0]||'').join('').toUpperCase();
async function getJson(path){
  if(!apiBase)throw new Error('Competition service is not configured.');
  const response=await fetch(apiBase+path,{headers:{Accept:'application/json'},cache:'no-store'});
  if(!response.ok)throw new Error('Competition data is temporarily unavailable.');
  return response.json();
}
function renderRankings(players){
  const root=document.querySelector('#rank-list');
  const status=document.querySelector('#rank-status');
  if(!root)return;
  if(status)status.textContent='LIVE DATA';
  if(!players.length){
    root.innerHTML='<p class="preview-foot">No rated rapid players yet. Complete a rated game to appear here.</p>';
    return;
  }
  root.innerHTML=players.slice(0,5).map((player,index)=>`
    <div class="rank-row">
      <span class="rank-no">${String(index+1).padStart(2,'0')}</span>
      <span class="rank-avatar">${escapeHtml(initials(player.display_name))}</span>
      <span class="rank-name">${escapeHtml(player.display_name||player.username||'Player')}</span>
      <span class="rank-type">${Number(player.rating)||1200}</span>
    </div>`).join('');
}
function renderSchools(schools){
  const root=document.querySelector('#school-list');
  if(!root)return;
  if(!schools.length){
    root.innerHTML='<p>No schools have registered yet. School listings will appear here when the first team joins.</p>';
    return;
  }
  root.innerHTML=schools.slice(0,3).map((school,index)=>`
    <div class="school-stat">
      <strong>${String(index+1).padStart(2,'0')}</strong>
      <span><b>${escapeHtml(school.name)}</b><small>${escapeHtml(school.region||'Ghana')} · ${Number(school.members)||0} players · ${Number(school.average_rating)||0} avg. rapid</small></span>
    </div>`).join('');
}
function renderTournaments(items){
  const root=document.querySelector('#tournament-list');
  if(!root)return;
  if(!items.length){
    root.innerHTML='<div class="empty-state"><div class="empty-symbol">♜</div><div><h3>No public tournaments yet.</h3><p>When an organiser opens registration, the event and its details will appear here.</p></div></div>';
    return;
  }
  root.innerHTML=items.map(event=>{
    const date=event.starts_at?new Intl.DateTimeFormat(undefined,{dateStyle:'medium'}).format(new Date(event.starts_at)):'Date to be announced';
    const status=String(event.status||'').replace(/_/g,' ');
    return `<article class="event-row">
      <div class="event-mark">♜</div>
      <div class="event-copy"><span class="event-meta">${escapeHtml(status)} · ${escapeHtml(event.format||'tournament')}</span><h3>${escapeHtml(event.name)}</h3><p>${escapeHtml(event.description||'Open the tournament hub for standings and pairings.')}</p></div>
      <div class="event-side"><strong>${Number(event.participants)||0}</strong><small>players</small><span>${escapeHtml(date)}</span></div>
      <a class="event-link" href="play.html">VIEW EVENT ↗</a>
    </article>`;
  }).join('');
}
async function loadCompetitionData(){
  const jobs=[
    getJson('/api/leaderboard?timeControl=rapid').then(data=>renderRankings(data.players||[])).catch(()=>{
      const root=document.querySelector('#rank-list');const status=document.querySelector('#rank-status');
      if(root)root.innerHTML='<p class="preview-foot">Rankings are temporarily unavailable. Please try again later.</p>';
      if(status)status.textContent='UNAVAILABLE';
    }),
    getJson('/api/schools/leaderboard').then(data=>renderSchools(data.schools||[])).catch(()=>{
      const root=document.querySelector('#school-list');
      if(root)root.innerHTML='<p>School standings are temporarily unavailable.</p>';
    }),
    getJson('/api/tournaments').then(data=>renderTournaments(data.tournaments||[])).catch(()=>{
      const root=document.querySelector('#tournament-list');
      if(root)root.innerHTML='<div class="empty-state"><div class="empty-symbol">♜</div><div><h3>Events could not be loaded.</h3><p>Please check back shortly.</p></div></div>';
    })
  ];
  await Promise.all(jobs);
}
loadCompetitionData();

const toast=document.querySelector('.toast');
document.querySelectorAll('a[href="#account"],a[href="#players"]').forEach(link=>link.addEventListener('click',event=>{
  event.preventDefault();
  if(!toast)return;
  toast.textContent='Player accounts and live rankings are available through the Play area.';
  toast.classList.add('show');
  window.setTimeout(()=>toast.classList.remove('show'),3200);
}));

(()=> {
'use strict';
const KEY='ulpFeaturePackV1';
const defaults={profile:{name:'Player',avatar:'🧩'},coins:100,unlockedThemes:['aurora'],theme:'aurora',achievements:[],inventory:{undo:0,shuffle:0,clear:0},stats:{wins:0,totalMoves:0,totalLines:0,bestScore:0,highestLevel:1,maxCombo:0,dailyClaims:0},daily:{}};
let data;
let lastMoveFeatureSnapshot=null;
try{data={...defaults,...JSON.parse(localStorage.getItem(KEY)||'{}')};data.profile={...defaults.profile,...(data.profile||{})};data.coins=Number.isFinite(Number(data.coins))?Math.max(0,Number(data.coins)):defaults.coins;data.stats={...defaults.stats,...(data.stats||{})};data.unlockedThemes=data.unlockedThemes||['aurora'];data.achievements=data.achievements||[];data.inventory={undo:0,shuffle:0,clear:0,...(data.inventory||{})};data.daily=data.daily||{}}catch{data=JSON.parse(JSON.stringify(defaults))}
const $=id=>document.getElementById(id);
function syncCornerProfile(){const logo=document.querySelector('.head .brand .logo');if(!logo)return;const avatar=data.profile?.avatar||'🧩';logo.textContent=avatar;logo.setAttribute('aria-label','Player avatar '+avatar);logo.title=(data.profile?.name||'Player')+' · ULM Puzzle Online'}
const save=()=>{localStorage.setItem(KEY,JSON.stringify(data));window.ulpFeatureData=data;syncCornerProfile()};
const escape=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const toast=t=>{const el=$('toast');if(el){el.textContent=t;el.classList.add('show');setTimeout(()=>el.classList.remove('show'),1800)}};
const dayKey=()=>{const d=new Date();return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')};
const challenges=[
 {id:'score',title:'SCORE HUNTER',desc:'এক লেভেলে ১০০ পয়েন্ট অর্জন করুন',target:100,unit:'POINTS'},
 {id:'lines',title:'LINE MASTER',desc:'আজ মোট ৬টি Row বা Column পরিষ্কার করুন',target:6,unit:'LINES'},
 {id:'moves',title:'BLOCK BUILDER',desc:'আজ ২০টি ব্লক বসান',target:20,unit:'MOVES'}
];
function challenge(){const day=dayKey(),n=Math.floor(Date.parse(day+'T00:00:00Z')/86400000);return challenges[((n%challenges.length)+challenges.length)%challenges.length]}
function daily(){const k=dayKey();if(!data.daily[k])data.daily[k]={progress:0,claimed:false};return data.daily[k]}
const themes=[
 {id:'aurora',name:'AURORA',hue:190,price:0,desc:'Classic cyan glow'},
 {id:'sunset',name:'SUNSET',hue:24,price:150,desc:'Warm orange and gold'},
 {id:'ocean',name:'DEEP OCEAN',hue:215,price:250,desc:'Blue ocean energy'},
 {id:'galaxy',name:'GALAXY',hue:278,price:350,desc:'Purple cosmic light'},
 {id:'emerald',name:'EMERALD',hue:138,price:450,desc:'Fresh green arena'},
 {id:'ruby',name:'RUBY',hue:345,price:600,desc:'Crimson champion'}
];
const badges=[
 {id:'first_win',icon:'🏆',name:'FIRST VICTORY',desc:'Complete your first level',reward:25},
 {id:'line_25',icon:'💠',name:'LINE COLLECTOR',desc:'Clear 25 lines in total',reward:40},
 {id:'combo_5',icon:'🔥',name:'COMBO MASTER',desc:'Reach a 5× line-clear combo',reward:50},
 {id:'level_10',icon:'🥇',name:'LEVEL 10',desc:'Complete level 10',reward:75},
 {id:'boss_win',icon:'👑',name:'BOSS SLAYER',desc:'Defeat a 10-level boss',reward:100},
 {id:'score_500',icon:'💎',name:'500 CLUB',desc:'Reach the 500-point score cap',reward:60},
 {id:'daily_7',icon:'📅',name:'DAILY PLAYER',desc:'Claim 7 daily challenges',reward:100},
 {id:'level_50',icon:'🌟',name:'LEGEND',desc:'Complete level 50',reward:250}
];
function unlock(id){if(data.achievements.includes(id))return;const b=badges.find(x=>x.id===id);if(!b)return;data.achievements.push(id);data.coins+=b.reward;save();toast('🏆 '+b.name+' · +'+b.reward+' COINS')}
function checkBadges(){if(data.stats.wins>=1)unlock('first_win');if(data.stats.totalLines>=25)unlock('line_25');if(data.stats.maxCombo>=5)unlock('combo_5');if(data.stats.bestScore>=500)unlock('score_500');if(data.stats.dailyClaims>=7)unlock('daily_7')}
function progressDaily(detail){const c=challenge(),d=daily();if(c.id==='score')d.progress=Math.max(d.progress,Number(detail.score)||0);if(c.id==='lines')d.progress+=Number(detail.lines)||0;if(c.id==='moves')d.progress+=1;d.progress=Math.min(c.target,d.progress);save()}
function rewardCoins(n,reason){if(n<=0)return;data.coins+=n;save();toast(reason+' · +'+n+' COINS')}
function open(tab='profile'){$('featureHub').classList.add('show');$('featureHub').setAttribute('aria-hidden','false');render(tab)}
function close(){$('featureHub').classList.remove('show');$('featureHub').setAttribute('aria-hidden','true')}
function setTab(tab){document.querySelectorAll('#featureTabs button').forEach(b=>b.classList.toggle('active',b.dataset.tab===tab));render(tab)}
function row(label,value){return '<div class="feature-row"><span>'+label+'</span><b>'+value+'</b></div>'}
async function refreshProfileAccount(){
 const status=$('profileAccountStatus'),tag=$('profilePlayerTag');if(!status)return;
 const c=window.ulpCloud;if(!c?.ready){status.textContent='Cloud account service unavailable';if(tag)tag.textContent='Offline';return}
 const [account,player]=await Promise.all([c.ready(),c.playerTag?c.playerTag():Promise.resolve({error:'Player ID service unavailable'})]);
 if(!document.getElementById('profileAccountStatus'))return;
 const u=account?.user;
 if(u){const linked=!!(u.email&&!u.is_anonymous);status.textContent=(linked?'EMAIL ACCOUNT':'GUEST ACCOUNT')+' · '+(u.email||'Guest player')+(u.email_confirmed_at?' · VERIFIED':'');status.dataset.accountType=linked?'email':'guest';const create=$('createAccount');if(create&&linked){create.disabled=true;create.textContent='ACCOUNT ALREADY SECURED ✓';const emailInput=$('accountEmail'),passwordInput=$('accountPassword'),confirmInput=$('accountPasswordConfirm');if(emailInput)emailInput.disabled=true;if(passwordInput)passwordInput.disabled=true;if(confirmInput)confirmInput.disabled=true}}
 else status.textContent=account?.error||'Account unavailable · connect to internet';
 const d=player?.data||{};const playerTag=d.player_tag||d.playerTag||d.tag||(Array.isArray(d)?d[0]?.player_tag:null);
 if(tag)tag.textContent=playerTag||player?.error||'Not available';
}
function profileCloudPayload(){return {platform:JSON.parse(localStorage.getItem('ulpUltimatePlatformV1')||'{}'),features:data,gameSave:localStorage.getItem('ulpSoloSaveV1')||null,adventureSave:localStorage.getItem('ulpAdventureSaveV1')||null,soloMeta:{currentLevel:localStorage.getItem('ulpCurrentLevel')||'1',unlockedLevel:localStorage.getItem('ulpUnlockedLevel')||'1',bestScore:localStorage.getItem('ulpBest')||'0'}}}
function render(tab){
 setTabButtons(tab);
 const el=$('featureContent');if(!el)return;
 if(tab==='profile'){
  el.innerHTML='<div class="feature-tile profile-brand-card"><div class="profile-brand-icon">'+escape(data.profile.avatar)+'</div><div><b>ULM PUZZLE ONLINE</b><small>YOUR PLAYER IDENTITY · PROFILE & REWARDS</small></div></div><div class="feature-grid"><div class="feature-tile"><small>WALLET BALANCE</small><b>🪙 '+data.coins+' COINS</b></div><div class="feature-tile"><small>LEVEL COMPLETED</small><b>'+data.stats.wins+'</b></div><div class="feature-tile"><small>BEST SCORE</small><b>'+data.stats.bestScore+' / 500</b></div><div class="feature-tile"><small>LINES CLEARED</small><b>'+data.stats.totalLines+'</b></div></div><div class="feature-tile" style="margin-top:10px"><b>PLAYER PROFILE</b><div class="feature-row"><span class="feature-avatar">'+escape(data.profile.avatar)+'</span><span class="feature-pill">ULM PLAYER</span></div><label class="feature-muted">PLAYER NAME</label><input id="profileName" class="feature-input" maxlength="24" value="'+escape(data.profile.name)+'"><label class="feature-muted" style="display:block;margin-top:8px">CHOOSE YOUR AVATAR</label><input type="hidden" id="profileAvatar" value="'+escape(data.profile.avatar)+'"><div class="avatar-picker" id="profileAvatarChoices">'+['🧩','👑','🚀','🐉','🦊','🐼','⚡','💎','🦁','🐺','🤖','🌟','🔥','🎮','👾','🦄'].map(a=>'<button type="button" class="avatar-choice '+(a===data.profile.avatar?'selected':'')+'" data-avatar-choice="'+a+'" aria-label="Choose '+a+' avatar" aria-pressed="'+(a===data.profile.avatar)+'">'+a+'</button>').join('')+'</div><p class="feature-muted">আপনার Avatar গেমের উপরের বাম কোণের Logo-তে দেখা যাবে।</p><button class="feature-btn" id="saveProfile" style="margin-top:10px">SAVE PROFILE</button></div><div class="feature-tile" style="margin-top:10px"><b>🔐 ULM ACCOUNT</b><div id="profileAccountStatus" class="feature-note" style="margin-top:8px">Checking account status…</div><label class="feature-muted" style="display:block;margin-top:10px">EMAIL ADDRESS</label><input id="accountEmail" class="feature-input" type="email" autocomplete="email" placeholder="Enter your email"><label class="feature-muted" style="display:block;margin-top:8px">PASSWORD (MINIMUM 8 CHARACTERS)</label><input id="accountPassword" class="feature-input" type="password" autocomplete="new-password" minlength="8" placeholder="Create a strong password"><label class="feature-muted" style="display:block;margin-top:8px">CONFIRM PASSWORD</label><input id="accountPasswordConfirm" class="feature-input" type="password" autocomplete="new-password" minlength="8" placeholder="Re-enter password"><button class="feature-btn" id="createAccount" style="margin-top:12px">CREATE ACCOUNT & SECURE PROGRESS</button><p class="feature-muted">এটি আপনার বর্তমান Guest Account-কে Email Account-এ রূপান্তর করবে—একই Player ID ও বর্তমান ডিভাইসের প্রগ্রেস রাখার জন্য। Email verification চাইলে Inbox চেক করুন।</p></div><div class="feature-tile" style="margin-top:10px"><b>🌐 PLAYER ID & SOCIAL</b><div class="feature-row"><span class="feature-muted">YOUR PLAYER TAG</span><b id="profilePlayerTag">Loading…</b></div><button class="feature-btn" id="refreshPlayerTag" style="margin-top:8px">REFRESH PLAYER TAG</button> <button class="feature-btn" id="copyPlayerTag">COPY PLAYER TAG</button><p class="feature-muted">বন্ধুদের সঙ্গে এই Player Tag শেয়ার করে Friends Search-এ খুঁজে পাওয়া যাবে।</p></div><div class="feature-grid" style="margin-top:10px"><div class="feature-tile"><small>TOTAL MOVES</small><b>'+data.stats.totalMoves+'</b></div><div class="feature-tile"><small>HIGHEST LEVEL</small><b>'+data.stats.highestLevel+'</b></div><div class="feature-tile"><small>MAX COMBO</small><b>'+data.stats.maxCombo+'</b></div><div class="feature-tile"><small>UNLOCKED THEMES</small><b>'+data.unlockedThemes.length+'</b></div><div class="feature-tile"><small>TROPHIES</small><b>'+data.achievements.length+'</b></div><div class="feature-tile"><small>BOOSTERS</small><b>'+Object.values(data.inventory).reduce((a,v)=>a+Number(v||0),0)+'</b></div></div><div class="feature-tile" style="margin-top:10px"><b>☁️ CLOUD BACKUP</b><p class="feature-muted">আপনার Profile, Coins, XP, Battle Pass, Solo ও Adventure progress Cloud-এ সেভ করুন।</p><button class="feature-btn" id="profileCloudBackup">BACK UP MY PROGRESS</button><p class="feature-muted" id="profileCloudStatus">Cloud backup কেবল অনলাইনে কাজ করবে।</p></div>';
  refreshProfileAccount();
 }else if(tab==='daily'){
  const c=challenge(),d=daily(),pct=Math.min(100,d.progress/c.target*100);
  el.innerHTML='<div class="feature-note">📆 DAILY CHALLENGE · '+dayKey()+'<br>প্রতিদিন নতুন লক্ষ্য। সম্পন্ন করলে ৫০ কয়েন পাবেন।</div><div class="feature-tile" style="margin-top:10px"><small>CHALLENGE OF THE DAY</small><b>'+c.title+'</b><p class="feature-muted">'+c.desc+'</p><div class="feature-row"><span>'+d.progress+' / '+c.target+' '+c.unit+'</span><b>'+Math.round(pct)+'%</b></div><div class="feature-progress"><i style="width:'+pct+'%"></i></div><button class="feature-btn" id="claimDaily" style="margin-top:12px" '+(pct<100||d.claimed?'disabled':'')+'>'+(d.claimed?'REWARD CLAIMED ✓':'CLAIM 50 COINS')+'</button></div><div class="feature-tile" style="margin-top:10px"><small>DAILY STREAK</small><b>'+data.stats.dailyClaims+' CLAIMS</b><p class="feature-muted">৭টি Daily Challenge claim করলে Daily Player trophy আনলক হবে।</p></div>';
 }else if(tab==='trophies'){
  const passBadges=(data.passBadges||[]).map(id=>'<div class="feature-badge"><em>🏅</em><div><b>'+escape(id.replace(/_/g,' ').toUpperCase())+'</b><small>SEASON 01 BATTLE PASS REWARD</small><small>UNLOCKED ✓</small></div></div>').join('');
  el.innerHTML='<div class="feature-grid">'+badges.map(b=>{const yes=data.achievements.includes(b.id);return '<div class="feature-badge '+(yes?'':'locked')+'"><em>'+b.icon+'</em><div><b>'+b.name+'</b><small>'+b.desc+'</small><small>'+(yes?'UNLOCKED':'REWARD '+b.reward+' COINS')+'</small></div></div>'}).join('')+passBadges+'</div>';
 }else if(tab==='power'){
  const undo=!!(window.ulpGame&&window.ulpGame.getUndoSnapshot());
  el.innerHTML='<div class="feature-note">Power-Ups কয়েন দিয়ে ব্যবহার করুন। Undo শুধু সর্বশেষ বৈধ চালটি ফিরিয়ে আনবে।</div><div class="feature-grid" style="margin-top:10px"><div class="feature-tile"><b>↶ UNDO MOVE</b><small>সর্বশেষ চাল ফিরিয়ে নিন</small><p>🪙 ৩৫ COINS</p><button class="feature-btn" data-power="undo" '+(undo?'':'disabled')+'>USE UNDO</button></div><div class="feature-tile"><b>🔀 SHUFFLE</b><small>অব্যবহৃত ব্লক বদলে দিন</small><p>🪙 ২০ COINS</p><button class="feature-btn" data-power="shuffle">SHUFFLE BLOCKS</button></div><div class="feature-tile"><b>🔨 CLEAR LINE</b><small>সবচেয়ে ভরা Row/Column পরিষ্কার</small><p>🪙 ৬০ COINS</p><button class="feature-btn" data-power="clear">CLEAR LINE</button></div></div><p class="feature-muted">Clear Line-এর জন্য অন্তত ৪টি ব্লক থাকা Row বা Column প্রয়োজন।</p>';
 }else if(tab==='themes'){
  el.innerHTML='<div class="feature-grid">'+themes.map(t=>{const owned=data.unlockedThemes.includes(t.id),selected=data.theme===t.id;return '<div class="feature-tile"><div style="height:25px;border-radius:8px;background:linear-gradient(100deg,hsl('+t.hue+' 95% 70%),hsl('+(t.hue+45)+' 90% 45%));margin-bottom:8px"></div><b>'+t.name+(selected?' · ACTIVE':'')+'</b><small>'+t.desc+'</small><p>🪙 '+(t.price||'FREE')+'</p><button class="feature-btn" data-theme="'+t.id+'">'+(selected?'SELECTED':owned?'USE THEME':'UNLOCK')+'</button></div>'}).join('')+'</div>';
 }else if(tab==='shop'){
  const products=[
   ...themes.filter(t=>t.price>0).map(t=>({id:'theme:'+t.id,icon:'🎨',name:t.name+' THEME',desc:t.desc,price:t.price,kind:'theme',ref:t.id})),
   {id:'pack:undo',icon:'↶',name:'UNDO ×3 PACK',desc:'৩টি চাল ফিরিয়ে নেওয়ার সুযোগ',price:80,kind:'pack',ref:'undo',qty:3},
   {id:'pack:shuffle',icon:'🔀',name:'SHUFFLE ×3 PACK',desc:'৩ বার নতুন ব্লক সেট',price:50,kind:'pack',ref:'shuffle',qty:3},
   {id:'pack:clear',icon:'🔨',name:'CLEAR LINE ×2 PACK',desc:'২ বার সবচেয়ে ভরা লাইন পরিষ্কার',price:100,kind:'pack',ref:'clear',qty:2},
   {id:'pack:mega',icon:'💎',name:'MEGA BOOSTER BUNDLE',desc:'২ Undo + ২ Shuffle + ১ Clear Line',price:140,kind:'bundle',ref:'mega'}
  ];
  el.innerHTML='<div class="feature-note" style="display:flex;justify-content:space-between;align-items:center"><b>🛒 COIN SHOP</b><strong>🪙 '+data.coins+' COINS</strong></div><div class="feature-grid" style="margin-top:10px">'+products.map(p=>{const owned=p.kind==='theme'?data.unlockedThemes.includes(p.ref):false;const active=p.kind==='theme'&&data.theme===p.ref;const count=p.kind==='pack'?(data.inventory[p.ref]||0):0;return '<div class="feature-tile"><div style="font-size:25px;margin-bottom:6px">'+p.icon+'</div><b>'+p.name+'</b><small>'+p.desc+'</small><p>🪙 '+p.price+' COINS</p><button class="feature-btn" data-buy-item="'+p.id+'" '+(owned||active?'disabled':'')+'>'+(active?'ACTIVE ✓':owned?'OWNED ✓':count?'IN BAG: '+count:'BUY NOW')+'</button></div>'}).join('')+'</div><div class="feature-tile" style="margin-top:10px"><b>🎒 YOUR INVENTORY</b><div class="feature-row"><span>↶ Undo</span><b>'+data.inventory.undo+'</b></div><div class="feature-row"><span>🔀 Shuffle</span><b>'+data.inventory.shuffle+'</b></div><div class="feature-row"><span>🔨 Clear Line</span><b>'+data.inventory.clear+'</b></div><small>কেনা Booster POWER-UPS ট্যাব থেকে ব্যবহার করুন। কেনা থিম THEMES ট্যাবেও পাওয়া যাবে।</small></div>';
 }else if(tab==='leaderboard'){
  el.innerHTML='<div class="feature-note">🌍 GLOBAL LEADERBOARD · Verified completed Multiplayer match scores only. Solo offline scores do not enter the global ranking.</div><div id="globalRanks" class="feature-tile" style="margin-top:10px">Loading global rankings…</div><button class="feature-btn" id="refreshRanks" style="margin-top:9px">REFRESH RANKING</button>';
  loadGlobal();
 }else if(tab==='tournament'){
  el.innerHTML='<div class="feature-note">🏁 WEEKLY MULTIPLAYER TOURNAMENT<br>Join an event, then play completed Multiplayer matches during its active dates. The tournament board adds those verified match scores.</div><div id="tournamentList" class="feature-tile" style="margin-top:10px">Loading tournaments…</div><div id="tournamentRanks" style="margin-top:10px"></div>';
  loadTournaments();
 }
}
function setTabButtons(tab){document.querySelectorAll('#featureTabs button').forEach(b=>b.classList.toggle('active',b.dataset.tab===tab))}
async function loadGlobal(){const box=$('globalRanks');if(!box)return;if(!window.ulpCloud){box.textContent='Cloud connection is starting…';setTimeout(()=>{if($('featureHub').classList.contains('show'))loadGlobal()},700);return}const res=await window.ulpCloud.globalLeaderboard();if(!box.isConnected)return;if(res.error){box.innerHTML='<span class="feature-muted">'+escape(res.error)+'</span>';return}const rows=Array.isArray(res.data)?res.data:[];box.innerHTML=rows.length?rows.map((p,i)=>'<div class="feature-rank"><strong>#'+(i+1)+'</strong><span>'+escape(p.avatar_emoji||'🧩')+' '+escape(p.display_name||'Player')+' <small class="feature-muted">· '+p.matches_played+' matches · '+p.wins+' wins</small></span><b>'+p.total_score+'</b></div>').join(''):'No completed multiplayer scores yet. Be the first to compete!';
}
async function loadTournaments(){const box=$('tournamentList');if(!box)return;if(!window.ulpCloud){box.textContent='Cloud connection is starting…';setTimeout(()=>{if($('featureHub').classList.contains('show'))loadTournaments()},700);return}const res=await window.ulpCloud.tournaments();if(!box.isConnected)return;if(res.error){box.innerHTML='<span class="feature-muted">'+escape(res.error)+'</span>';return}const list=res.data||[];box.innerHTML=list.length?list.map(t=>'<div class="feature-row"><div><b>'+escape(t.title)+'</b><small class="feature-muted" style="display:block">'+new Date(t.starts_at).toLocaleDateString()+' – '+new Date(t.ends_at).toLocaleDateString()+' · '+t.max_players+' player slots · weekly event</small></div><button class="feature-btn" '+(t.joined?'data-view-tournament="'+t.id+'"':'data-join-tournament="'+t.id+'"')+' '+(!t.joined&&(Date.now()<new Date(t.starts_at).getTime()||Date.now()>=new Date(t.ends_at).getTime()||t.status!=='open')?'disabled':'')+'>'+(t.joined?'VIEW RANKS':'JOIN')+'</button></div>').join(''):'No tournament schedule available.'}
async function refreshTournamentRank(id){const box=$('tournamentRanks');if(!box)return;box.innerHTML='Loading tournament scores…';const res=await window.ulpCloud.tournamentLeaderboard(id);if(res.error){box.textContent=res.error;return}const rows=res.data||[];box.innerHTML='<div class="feature-tile"><b>TOURNAMENT RANKING</b>'+(rows.length?rows.map((p,i)=>'<div class="feature-rank"><strong>#'+(i+1)+'</strong><span>'+escape(p.avatar_emoji||'🧩')+' '+escape(p.display_name||'Player')+'</span><b>'+p.total_score+'</b></div>').join(''):'No scores yet. Play a completed Multiplayer match.')+'</div>'}
const shopTab=$('featureTabs');if(shopTab&&!shopTab.querySelector('[data-tab="shop"]')){const b=document.createElement('button');b.dataset.tab='shop';b.textContent='🛒 COIN SHOP';shopTab.insertBefore(b,shopTab.querySelector('[data-tab="power"]'))}
$('featuresOpen')?.addEventListener('click',()=>open('profile'));
$('featureClose')?.addEventListener('click',close);
$('featureHub')?.addEventListener('click',e=>{if(e.target===$('featureHub'))close()});
$('featureTabs')?.addEventListener('click',e=>{const b=e.target.closest('button[data-tab]');if(b)setTab(b.dataset.tab)});
$('featureContent')?.addEventListener('click',async e=>{
 const b=e.target.closest('button');if(!b)return;
 if(b.dataset.avatarChoice){const avatar=b.dataset.avatarChoice;const input=$('profileAvatar');if(input)input.value=avatar;data.profile={...data.profile,avatar};save();document.querySelectorAll('[data-avatar-choice]').forEach(x=>{const selected=x.dataset.avatarChoice===avatar;x.classList.toggle('selected',selected);x.setAttribute('aria-pressed',String(selected))});const mark=document.querySelector('.profile-brand-icon');if(mark)mark.textContent=avatar;toast('Avatar applied to game corner ✓');return}
 if(b.id==='saveProfile'){const name=$('profileName').value.trim().slice(0,24)||'Player';data.profile={name,avatar:$('profileAvatar').value};save();if(window.ulpCloud){const res=await window.ulpCloud.saveProfile(name,data.profile.avatar);if(res.error)toast('Saved locally · Cloud: '+res.error);else toast('Profile saved ✓')}else toast('Profile saved on this device');render('profile')}
 if(b.id==='createAccount'){
  const email=$('accountEmail')?.value.trim(),password=$('accountPassword')?.value||'',confirm=$('accountPasswordConfirm')?.value||'',status=$('profileAccountStatus');
  if(!email||!/^\S+@\S+\.\S+$/.test(email)){if(status)status.textContent='একটি সঠিক Email Address লিখুন।';return}
  if(password.length<8){if(status)status.textContent='Password কমপক্ষে ৮ অক্ষরের হতে হবে।';return}
  if(password!==confirm){if(status)status.textContent='দুইটি Password মিলছে না।';return}
  if(!window.ulpCloud?.linkAccount){if(status)status.textContent='Account service unavailable. Online connection required.';return}
  b.disabled=true;b.textContent='CREATING ACCOUNT…';
  const linked=await window.ulpCloud.linkAccount(email,password);
  if(linked.error){if(status)status.textContent='Account তৈরি হয়নি: '+linked.error;b.disabled=false;b.textContent='CREATE ACCOUNT & SECURE PROGRESS';return}
  const name=$('profileName')?.value.trim().slice(0,24)||'Player',avatar=$('profileAvatar')?.value||'🧩';data.profile={name,avatar};save();
  const profileResult=await window.ulpCloud.saveProfile(name,avatar);
  const backup=await window.ulpCloud.saveCloudProgress(profileCloudPayload());
  if(status)status.textContent=backup.error?'Account linked; cloud backup failed: '+backup.error:(linked.data?.user?.email_confirmed_at?'Account created and verified ✓':'Account linked ✓ Please check your email if verification is required.');
  if(profileResult.error)toast('Account linked; profile sync pending');else toast('ULM account secured ✓');
  $('accountPassword').value='';$('accountPasswordConfirm').value='';b.disabled=false;b.textContent='ACCOUNT SECURED ✓';refreshProfileAccount();return;
 }
 if(b.id==='refreshPlayerTag'){b.disabled=true;await refreshProfileAccount();b.disabled=false;return}
 if(b.id==='copyPlayerTag'){const tag=$('profilePlayerTag')?.textContent||'';if(!tag||tag==='Loading…'||tag==='Offline'||tag==='Not available'){toast('Player Tag not ready');return}try{await navigator.clipboard.writeText(tag);toast('Player Tag copied ✓')}catch{toast('Copy not available on this browser')}return}
 if(b.id==='profileCloudBackup'){const status=$('profileCloudStatus');if(!window.ulpCloud?.saveCloudProgress){if(status)status.textContent='Cloud service unavailable';return}b.disabled=true;b.textContent='SAVING…';const backup=await window.ulpCloud.saveCloudProgress(profileCloudPayload());if(status)status.textContent=backup.error||'Cloud backup saved ✓';toast(backup.error?'Cloud backup failed':'Progress backed up ✓');b.disabled=false;b.textContent='BACK UP MY PROGRESS';return}
 if(b.id==='claimDaily'){const d=daily(),c=challenge();if(d.progress>=c.target&&!d.claimed){d.claimed=true;data.coins+=50;data.stats.dailyClaims++;save();checkBadges();toast('DAILY REWARD · +50 COINS');render('daily')}}
 if(b.dataset.power){const cost={undo:35,shuffle:20,clear:60}[b.dataset.power],hasItem=(data.inventory[b.dataset.power]||0)>0;if(!hasItem&&data.coins<cost){toast('Not enough coins');return}if(!window.ulpGame){toast('Game is not ready');return}let ok=true;if(b.dataset.power==='undo'){const snap=window.ulpGame.getUndoSnapshot();ok=!!snap&&window.ulpGame.restoreSnapshot(snap)}if(b.dataset.power==='shuffle')window.ulpGame.shufflePieces();if(b.dataset.power==='clear')ok=window.ulpGame.clearBestLine();if(!ok){toast('Power-Up is not available now');return}if(hasItem)data.inventory[b.dataset.power]--;else data.coins-=cost;save();toast(hasItem?'Booster used · '+data.inventory[b.dataset.power]+' left':'Power-Up used · -'+cost+' coins');render('power')}
 if(b.dataset.theme){const t=themes.find(x=>x.id===b.dataset.theme);if(!t)return;if(!data.unlockedThemes.includes(t.id)){if(data.coins<t.price){toast('Not enough coins');return}data.coins-=t.price;data.unlockedThemes.push(t.id)}data.theme=t.id;window.ulpThemeHue=t.hue;window.ulpGame?.setTheme(t.hue);save();toast(t.name+' theme activated');render('themes')}
 if(b.dataset.buyItem){const [kind,ref]=b.dataset.buyItem.split(':');const items={undo:{price:80,qty:3},shuffle:{price:50,qty:3},clear:{price:100,qty:2}};let price=0;if(kind==='theme'){const t=themes.find(x=>x.id===ref);if(!t||data.unlockedThemes.includes(ref)){toast('Already owned');return}price=t.price;if(data.coins<price){toast('Not enough coins');return}data.coins-=price;data.unlockedThemes.push(ref);toast(t.name+' unlocked ✓')}else if(ref==='mega'){price=140;if(data.coins<price){toast('Not enough coins');return}data.coins-=price;data.inventory.undo+=2;data.inventory.shuffle+=2;data.inventory.clear+=1;toast('MEGA BOOSTER added to inventory ✓')}else{const item=items[ref];if(!item)return;price=item.price;if(data.coins<price){toast('Not enough coins');return}data.coins-=price;data.inventory[ref]=(data.inventory[ref]||0)+item.qty;toast('Purchased · +'+item.qty+' '+ref+' ✓')}save();render('shop')}
 if(b.id==='refreshRanks')loadGlobal();
 if(b.dataset.viewTournament){refreshTournamentRank(b.dataset.viewTournament)}
 if(b.dataset.joinTournament){const res=await window.ulpCloud.joinTournament(b.dataset.joinTournament);if(res.error){toast(res.error);return}toast('Tournament joined ✓');loadTournaments();refreshTournamentRank(b.dataset.joinTournament)}
});
window.addEventListener('ulp:move',e=>{const d=e.detail||{};lastMoveFeatureSnapshot=JSON.parse(JSON.stringify(data));data.stats.totalMoves++;data.stats.totalLines+=d.lines||0;data.stats.bestScore=Math.max(data.stats.bestScore,d.score||0);data.stats.highestLevel=Math.max(data.stats.highestLevel,d.level||1);data.stats.maxCombo=Math.max(data.stats.maxCombo,d.combo||0);progressDaily(d);if(d.lines)rewardCoins((d.lines*2)+(d.combo>1?5:0),d.combo>1?'COMBO BONUS':'LINE BONUS');checkBadges();save();if($('featureHub')?.classList.contains('show')){const tab=document.querySelector('#featureTabs button.active')?.dataset.tab;if(tab==='profile'||tab==='daily'||tab==='trophies'||tab==='shop')render(tab)}});
window.addEventListener('ulp:undo',()=>{if(!lastMoveFeatureSnapshot)return;data=lastMoveFeatureSnapshot;lastMoveFeatureSnapshot=null;save();window.ulpFeatureData=data;if($('featureHub')?.classList.contains('show')){const tab=document.querySelector('#featureTabs button.active')?.dataset.tab;if(tab)render(tab)}});
window.addEventListener('ulp:win',e=>{const d=e.detail||{};data.stats.wins++;data.stats.highestLevel=Math.max(data.stats.highestLevel,d.level||1);data.stats.bestScore=Math.max(data.stats.bestScore,d.score||0);rewardCoins(d.boss?70:20,d.boss?'BOSS CLEAR REWARD':'LEVEL CLEAR REWARD');if(d.boss)unlock('boss_win');if(d.level>=10)unlock('level_10');if(d.level>=50)unlock('level_50');checkBadges();save()});
window.ulpThemeHue=themes.find(t=>t.id===data.theme)?.hue??190;window.ulpGame?.setTheme(window.ulpThemeHue);
window.ulpFeatureData=data;
window.ulpFeatureProfile=()=>({...data.profile});
syncCornerProfile();
save();
})();
(()=>{'use strict';
const KEY='ulpNewModesV1', $=id=>document.getElementById(id);
const read=()=>{try{return JSON.parse(localStorage.getItem(KEY)||'{}')}catch{return {}}};
let data=read(),lastMoveModesSnapshot=null;data.history=Array.isArray(data.history)?data.history:[];data.missions=data.missions||{};
const save=()=>localStorage.setItem(KEY,JSON.stringify(data));
const today=()=>{const d=new Date();return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')};
const escape=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const missions=[
 {id:'moves',title:'BLOCK BUILDER',desc:'Place 10 blocks today',goal:10},
 {id:'lines',title:'LINE BREAKER',desc:'Clear 4 lines today',goal:4},
 {id:'score',title:'SCORE HUNTER',desc:'Score 150 points in one round',goal:150}
];
function mission(){if(data.missionDay!==today()){data.missionDay=today();data.missionIndex=Math.floor(Date.parse(today()+'T00:00:00Z')/86400000)%missions.length;data.missionProgress=0;data.missionClaimed=false;save()}return missions[data.missionIndex||0]}
function panel(){return $('featureContent')}
function coinBalance(){try{const n=Number(window.ulpFeatureData?.coins);if(Number.isFinite(n))return n;const p=JSON.parse(localStorage.getItem('ulpFeaturePackV1')||'{}');return Number.isFinite(Number(p.coins))?Number(p.coins):100}catch{return 100}}
function note(t){const el=$('toast');if(el){el.textContent=t;el.classList.add('show');setTimeout(()=>el.classList.remove('show'),1900)}}
function button(id,label,extra=''){return '<button class="feature-btn" id="'+id+'" '+extra+'>'+label+'</button>'}
function render(){
 const m=mission(),p=data.missionProgress||0,claimed=!!data.missionClaimed;
 const mode=localStorage.ulpGameMode||'classic';
 const best=+(localStorage.ulpBest||0),league=best>=450?'DIAMOND':best>=350?'PLATINUM':best>=250?'GOLD':best>=150?'SILVER':'BRONZE';
 const events=[{name:'NEW YEAR BLOCK FEST',desc:'Daily score and line-clear bonus event',icon:'🎆'}];
 const hist=data.history.slice(0,8);
 panel().innerHTML=
 '<div class="feature-note" style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap"><span>🎯 TEN NEW FEATURES · Local solo records stay on this device.</span><b id="modeCoinBalance">🪙 '+coinBalance()+' COINS</b></div>'+
 '<div class="feature-note" style="margin-top:7px">Friend challenges use a shareable score link.</div>'+
 '<div class="feature-tile" style="margin-top:10px"><b>01 · MISSION & TASK SYSTEM</b><p class="feature-muted">'+m.title+' — '+m.desc+'</p><div class="feature-row"><span>'+p+' / '+m.goal+'</span><b>'+Math.min(100,Math.round(p/m.goal*100))+'%</b></div><div class="feature-progress"><i style="width:'+Math.min(100,p/m.goal*100)+'%"></i></div>'+button('claimMission',claimed?'MISSION CLAIMED ✓':'CLAIM 30 COINS',claimed||p<m.goal?'disabled':'')+'</div>'+
 '<div class="feature-tile" style="margin-top:9px"><b>02 · COMBO ATTACK ANIMATION</b><p class="feature-muted">Clear multiple lines in a move to trigger a full-screen combo burst and bonus callout. Active automatically during play.</p><span class="feature-pill">AUTO ENABLED</span></div>'+
 '<div class="feature-grid" style="margin-top:9px">'+
 '<div class="feature-tile"><b>03 · SURVIVAL MODE</b><small>Unlimited time. Game ends when no legal move remains.</small>'+button('startSurvival','▶ PLAY SURVIVAL')+'</div>'+
 '<div class="feature-tile"><b>04 · TIME ATTACK</b><small>60 seconds. Reach the highest score before time runs out.</small>'+button('startTimeAttack','▶ PLAY 60 SEC')+'</div>'+
 '<div class="feature-tile"><b>05 · FRIEND CHALLENGE</b><small>Share your best score as a challenge link.</small>'+button('shareChallenge','SHARE CHALLENGE')+'</div>'+
 '<div class="feature-tile"><b>06 · REPLAY & GAME HISTORY</b><small>Review your recent completed rounds and replay a mode.</small><b style="margin-top:8px">'+hist.length+' SAVED ROUNDS</b>'+button('showHistory','VIEW HISTORY')+'</div>'+
 '<div class="feature-tile"><b>07 · CUSTOM BOARD CREATOR</b><small>Tap cells to design a playable 8×8 board. At least 30 cells must be open.</small>'+button('editBoard','CREATE BOARD')+'</div>'+
 '<div class="feature-tile"><b>08 · SEASONAL EVENTS</b><small>🎆 '+events[0].name+'<br>'+events[0].desc+'</small><span class="feature-pill">EVENT PREVIEW · CALENDAR NOT CONNECTED</span></div>'+
 '<div class="feature-tile"><b>09 · PLAYER RANKING & LEAGUE</b><small>Device-based league calculated from your best score.</small><b style="color:#ffe28a;font-size:17px;margin-top:8px">'+league+' LEAGUE</b><small>Best score: '+best+' / 500</small></div>'+
 '<div class="feature-tile"><b>10 · SMART TUTORIAL & TRAINING</b><small>Learn drag, legal placement, line clears and combo scoring.</small>'+button('openTutorial','START TRAINING')+'</div></div>'+
 '<div id="modeExtra" style="margin-top:10px"></div>';
}
function showHistory(){const el=$('modeExtra');el.innerHTML='<div class="feature-tile"><b>RECENT GAME HISTORY</b>'+(data.history.length?data.history.map((h,i)=>'<div class="feature-row"><span>'+(i+1)+'. '+escape(h.mode)+' · L'+h.level+' · '+h.date+'</span><span><b>'+h.score+' pts</b> <button class="feature-btn" data-replay-mode="'+escape(h.modeKey||'classic')+'">REPLAY</button></span></div>').join(''):'<p class="feature-muted">No completed rounds yet. Finish a round to create history.</p>')+'</div>'}
function editBoard(){const saved=JSON.parse(localStorage.getItem('ulpCustomBoardV1')||'null')||Array(64).fill(true);const el=$('modeExtra');el.innerHTML='<div class="feature-tile"><b>CUSTOM 8×8 BOARD</b><p class="feature-muted">Tap a square to block or open it. Keep at least 30 open cells.</p><div id="customGrid" style="display:grid;grid-template-columns:repeat(8,1fr);gap:4px;max-width:340px;margin:10px auto"></div><div class="feature-row"><span id="openCount">64 open cells</span>'+button('saveBoard','SAVE & PLAY')+'</div></div>';const g=$('customGrid');saved.forEach((v,i)=>{const b=document.createElement('button');b.type='button';b.dataset.i=i;b.style.cssText='aspect-ratio:1;border-radius:5px;border:1px solid #54708d;background:'+(v?'linear-gradient(145deg,#5de8f2,#315bd3)':'#101827');b.title='Cell '+(i+1);b.onclick=()=>{saved[i]=!saved[i];b.style.background=saved[i]?'linear-gradient(145deg,#5de8f2,#315bd3)':'#101827';count()};g.append(b)});function count(){$('openCount').textContent=saved.filter(Boolean).length+' open cells'}count();$('saveBoard').onclick=()=>{if(saved.filter(Boolean).length<30){note('Keep at least 30 open cells');return}localStorage.setItem('ulpCustomBoardV1',JSON.stringify(saved));window.ulpGame.startMode('custom');$('featureHub').classList.remove('show');$('cover').style.display='none';note('Custom board started')}}
function tutorial(){const el=$('modeExtra');el.innerHTML='<div class="feature-tile"><b>SMART TRAINING · 4 STEPS</b><ol class="feature-muted" style="line-height:2;padding-left:20px"><li>Drag a block from YOUR BLOCKS tray.</li><li>Drop it on a blue legal preview inside the board.</li><li>Fill a complete active row or column to clear it.</li><li>Clear multiple lines in one move for combo bonus points.</li></ol><p class="feature-note">Tip: place large blocks near the edges and keep the center open for difficult shapes.</p>'+button('beginTraining','PRACTICE NOW')+'</div>'}
function share(){const score=+(localStorage.ulpBest||0),url=new URL(location.href);url.searchParams.set('challenge',String(score));const msg='Can you beat my ULM PUZZLE score of '+score+'? '+url.toString();if(navigator.share)navigator.share({title:'ULM PUZZLE Friend Challenge',text:msg,url:url.toString()}).catch(()=>{});else if(navigator.clipboard?.writeText)navigator.clipboard.writeText(msg).then(()=>note('Challenge link copied')).catch(()=>note(msg));else note(msg)}
function handleClick(e){const b=e.target.closest('button');if(!b)return;
 if(b.id==='claimMission'){if((data.missionProgress||0)>=mission().goal&&!data.missionClaimed){data.missionClaimed=true;data.missionCoins=(data.missionCoins||0)+30;try{const k='ulpFeaturePackV1',v=JSON.parse(localStorage.getItem(k)||'{}');v.coins=(Number.isFinite(Number(v.coins))?Math.max(0,Number(v.coins)):100)+30;localStorage.setItem(k,JSON.stringify(v));if(window.ulpFeatureData)window.ulpFeatureData.coins=v.coins}catch{}save();note('Mission reward +30 coins');render()}}
 if(b.id==='startSurvival'||b.id==='startTimeAttack'){window.ulpGame.startMode(b.id==='startSurvival'?'survival':'timeAttack');$('featureHub').classList.remove('show');$('cover').style.display='none'}
 if(b.id==='shareChallenge')share();
 if(b.id==='showHistory')showHistory();
 if(b.dataset.replayMode){window.ulpGame.startMode(b.dataset.replayMode);$('featureHub').classList.remove('show');$('cover').style.display='none'}
 if(b.id==='editBoard')editBoard();
 if(b.id==='openTutorial')tutorial();
 if(b.id==='beginTraining'){window.ulpGame.startMode('classic');$('featureHub').classList.remove('show');$('cover').style.display='none'}
}
document.addEventListener('click',handleClick);
const tabs=$('featureTabs');if(tabs&&!tabs.querySelector('[data-tab="newmodes"]')){const b=document.createElement('button');b.dataset.tab='newmodes';b.textContent='NEW MODES';tabs.append(b)}
tabs?.addEventListener('click',e=>{if(e.target.closest('[data-tab="newmodes"]')){e.stopImmediatePropagation();tabs.querySelectorAll('button').forEach(x=>x.classList.toggle('active',x===e.target));render()}},true);
window.addEventListener('ulp:move',e=>{const d=e.detail||{};lastMoveModesSnapshot=JSON.parse(JSON.stringify(data));if(data.missionDay!==today()){data.missionDay=today();data.missionIndex=Math.floor(Date.now()/86400000)%missions.length;data.missionProgress=0;data.missionClaimed=false}const m=mission();if(m.id==='moves')data.missionProgress=Math.min(m.goal,(data.missionProgress||0)+1);if(m.id==='lines')data.missionProgress=Math.min(m.goal,(data.missionProgress||0)+(d.lines||0));if(m.id==='score')data.missionProgress=Math.max(data.missionProgress||0,d.score||0);save();const wallet=$('modeCoinBalance');if(wallet)wallet.textContent='🪙 '+coinBalance()+' COINS';if((d.lines||0)>=2){const el=document.createElement('div');el.textContent='🔥 '+(d.lines||0)+' LINE COMBO!';el.style.cssText='position:fixed;inset:0;z-index:100;display:grid;place-items:center;width:100vw;height:100dvh;padding:24px;box-sizing:border-box;border:0;border-radius:0;background:radial-gradient(ellipse at center,rgba(124,45,18,.82),rgba(30,10,50,.72) 55%,rgba(0,0,0,.18));color:#fff;font-weight:1000;font-size:clamp(28px,8vw,56px);text-align:center;text-shadow:0 4px 20px #ff9f45;pointer-events:none;animation:ulpCombo .9s ease both';document.body.append(el);setTimeout(()=>el.remove(),950)}});
window.addEventListener('ulp:undo',()=>{if(!lastMoveModesSnapshot)return;data=lastMoveModesSnapshot;lastMoveModesSnapshot=null;save();const wallet=$('modeCoinBalance');if(wallet)wallet.textContent='🪙 '+coinBalance()+' COINS';if($('modeExtra'))render()});
window.addEventListener('ulp:round-end',e=>{const d=e.detail||{};if(window.ulpChallengeTarget){note((d.score||0)>window.ulpChallengeTarget?'🏆 CHALLENGE WON! You beat '+window.ulpChallengeTarget+' points.':'Challenge target: '+window.ulpChallengeTarget+' points. Try again!')}data.history.unshift({mode:d.mode||'Classic',modeKey:d.mode==='timeAttack'?'timeAttack':d.mode==='survival'?'survival':d.mode==='custom'?'custom':'classic',level:d.level||1,score:d.score||0,moves:d.moves||0,lines:d.lines||0,date:new Date().toLocaleDateString()});data.history=data.history.slice(0,20);save();if($('featureHub')?.classList.contains('show')&&document.querySelector('#featureTabs button.active')?.dataset.tab==='newmodes')render()});
const q=new URLSearchParams(location.search).get('challenge');if(q&&/^\d+$/.test(q)){const n=Math.min(500,+q);setTimeout(()=>note('FRIEND CHALLENGE: beat '+n+' points!'),1200);window.ulpChallengeTarget=n}
const style=document.createElement('style');style.textContent='@keyframes ulpCombo{0%{opacity:0;transform:scale(.88)}25%{opacity:1;transform:scale(1.05)}80%{opacity:1}100%{opacity:0;transform:scale(1.02)}}';document.head.append(style);
})();

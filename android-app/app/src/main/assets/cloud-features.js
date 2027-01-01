import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
const SUPABASE_URL='https://nhyagpduwujohhizvczf.supabase.co';
const SUPABASE_KEY='sb_publishable_i3s--GDKPkMJaR6OgYwbtA_CeKF94Su';
const sb=createClient(SUPABASE_URL,SUPABASE_KEY);
let authError=null;
async function ensureAuth(){
 const {data:{session},error}=await sb.auth.getSession();
 if(error){authError=error.message;return null}
 if(session)return session.user;
 const {data,error:signError}=await sb.auth.signInAnonymously();
 if(signError){authError=signError.message;return null}
 return data.user;
}
let activeUser=null;
const userPromise=ensureAuth();
userPromise.then(user=>{activeUser=user||null;window.ulpCloudUser=activeUser;});
async function currentUser(){const {data:{user},error}=await sb.auth.getUser();if(user){activeUser=user;window.ulpCloudUser=user;return user}if(activeUser)return activeUser;return await userPromise;}
function fail(error){return {data:null,error:error?.message||String(error||'Cloud service unavailable')}}
window.ulpCloud={
 async ready(){const user=await currentUser();return user?{user}:{error:authError||'Guest sign-in is unavailable. Enable Anonymous Sign-ins in Supabase Auth.'}},
 async linkAccount(email,password){const user=await currentUser();if(!user)return fail(authError||"Guest sign-in is disabled");const {data,error}=await sb.auth.updateUser({email,password});if(!error){activeUser=data.user;window.ulpCloudUser=data.user}return error?fail(error):{data,error:null}},
 async signInAccount(email,password){await userPromise;const {data,error}=await sb.auth.signInWithPassword({email,password});if(error)return fail(error);activeUser=data.user;window.ulpCloudUser=data.user;return {data,error:null}},
 async signOutAccount(){const {error}=await sb.auth.signOut();if(error)return fail(error);activeUser=null;window.ulpCloudUser=null;const {data,error:guestError}=await sb.auth.signInAnonymously();if(guestError){authError=guestError.message;return fail(guestError)}activeUser=data.user;window.ulpCloudUser=data.user;return {data,error:null}},
 async saveCloudProgress(payload){const user=await currentUser();if(!user)return fail(authError||"Guest sign-in is disabled");const {data,error}=await sb.from("player_cloud_saves").upsert({user_id:user.id,payload,save_version:1,updated_at:new Date().toISOString()},{onConflict:"user_id"}).select().single();return error?fail(error):{data,error:null}},
 async loadCloudProgress(){const user=await currentUser();if(!user)return fail(authError||"Guest sign-in is disabled");const {data,error}=await sb.from("player_cloud_saves").select("payload,updated_at,save_version").eq("user_id",user.id).maybeSingle();return error?fail(error):{data,error:null}},
 async saveProfile(name,avatar){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('save_player_profile',{p_display_name:name,p_avatar_emoji:avatar});return error?fail(error):{data,error:null}},
 async globalLeaderboard(){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('get_global_leaderboard',{p_limit:25});return error?fail(error):{data:data||[],error:null}},
 async tournaments(){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const seeded=await sb.rpc('ensure_weekly_tournaments');if(seeded.error)return fail(seeded.error);const [events,joined]=await Promise.all([sb.from('tournaments').select('id,title,starts_at,ends_at,status,reward_coins,max_players').gte('ends_at',new Date().toISOString()).order('starts_at',{ascending:true}).limit(8),sb.from('tournament_entries').select('tournament_id').eq('user_id',user.id)]);if(events.error)return fail(events.error);if(joined.error)return fail(joined.error);const ids=new Set((joined.data||[]).map(x=>x.tournament_id));return {data:(events.data||[]).map(x=>({...x,joined:ids.has(x.id)})),error:null}},
 async joinTournament(id){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('join_tournament',{p_tournament_id:id});return error?fail(error):{data,error:null}},
 async tournamentLeaderboard(id){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('get_tournament_leaderboard',{p_tournament_id:id,p_limit:25});return error?fail(error):{data:data||[],error:null}}
 ,async playerTag(){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('get_my_player_tag');return error?fail(error):{data:data||{},error:null}},
 async searchPlayers(query){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('search_players',{p_query:query});return error?fail(error):{data:data||[],error:null}},
 async sendFriendRequest(tag){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('send_friend_request',{p_player_tag:tag});return error?fail(error):{data,error:null}},
 async respondFriendRequest(id,action){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('respond_friend_request',{p_friendship_id:id,p_action:action});return error?fail(error):{data,error:null}},
 async listMyFriends(){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.rpc('list_my_friends');return error?fail(error):{data:data||[],error:null}}
};

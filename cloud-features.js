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
 ,async rpc(name,args={}){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const allowed=new Set(['create_ranked_match','record_ranked_result','get_ranked_leaderboard','get_ranked_profile','save_player_cosmetics','save_game_settings','claim_daily_login','get_daily_puzzle','create_daily_match','claim_daily_puzzle','create_clan','invite_clan_member','respond_clan_invite','leave_clan','create_guild_mission','claim_guild_mission_reward','get_my_clan','get_my_notifications','get_my_game_settings','get_my_cosmetics','get_private_tournament_leaderboard','get_match_replay','create_custom_room','join_custom_room','create_private_tournament','join_private_tournament','create_private_tournament_match','join_match_spectator','leave_match_spectator','send_match_chat','mark_notifications_read','get_my_feature_wallet','get_match_chat']);if(!allowed.has(name))return fail('RPC not allowed');const {data,error}=await sb.rpc(name,args);return error?fail(error):{data,error:null}},
 async getClanDirectory(limit=30){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.from('clans').select('id,clan_tag,name,description,created_at').order('created_at',{ascending:false}).limit(Math.min(50,Math.max(1,limit)));return error?fail(error):{data:data||[],error:null}},
 async getClanInvites(){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.from('clan_invites').select('id,clan_id,inviter_id,status,created_at,clans(name,clan_tag)').eq('invitee_id',user.id).eq('status','pending').order('created_at',{ascending:false});return error?fail(error):{data:data||[],error:null}},
 async getGuildMissions(clanId){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.from('guild_missions').select('*').eq('clan_id',clanId).order('created_at',{ascending:false});return error?fail(error):{data:data||[],error:null}},
 async getRoom(roomCode){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.from('custom_game_rooms').select('id,room_code,title,host_id,max_players,status,match_id,expires_at').eq('room_code',roomCode.toUpperCase()).maybeSingle();return error?fail(error):{data,error:null}},
 async getPrivateTournament(tournamentId){const user=await currentUser();if(!user)return fail(authError||'Guest sign-in is disabled');const {data,error}=await sb.from('private_tournaments').select('*').eq('id',tournamentId).maybeSingle();return error?fail(error):{data,error:null}},
 async subscribeMatchChat(matchId,callback){const user=await currentUser();if(!user)return null;const channel=sb.channel('ulp-chat-'+matchId).on('postgres_changes',{event:'INSERT',schema:'public',table:'match_chat_messages',filter:'match_id=eq.'+matchId},payload=>callback?.(payload.new)).subscribe();return channel},
 async subscribeNotifications(callback){const user=await currentUser();if(!user)return null;const channel=sb.channel('ulp-notifications-'+user.id).on('postgres_changes',{event:'INSERT',schema:'public',table:'player_notifications',filter:'user_id=eq.'+user.id},payload=>callback?.(payload.new)).subscribe();return channel},
 async subscribeMatchBoards(matchId,callback){const user=await currentUser();if(!user)return null;const channel=sb.channel('ulp-spectate-'+matchId).on('postgres_changes',{event:'UPDATE',schema:'public',table:'player_boards',filter:'match_id=eq.'+matchId},payload=>callback?.(payload.new)).subscribe();return channel},
 async leaveChannel(channel){if(channel)await sb.removeChannel(channel);return {data:true,error:null}}

};

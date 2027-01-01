-- ULM Puzzle Next Gen backend RPCs v2. Additive only; no existing player save or cover data is modified.
alter table public.matches
  add column if not exists match_type text not null default 'standard'
    check (match_type in ('standard','ranked','daily','custom','tournament')),
  add column if not exists daily_puzzle_date date,
  add column if not exists private_tournament_id uuid references public.private_tournaments(id) on delete set null,
  add column if not exists allow_spectators boolean not null default true;

create table if not exists public.player_feature_wallet (
 user_id uuid primary key references auth.users(id) on delete cascade,
 coins bigint not null default 0 check(coins>=0),
 login_streak integer not null default 0 check(login_streak>=0),
 last_login_date date,
 updated_at timestamptz not null default now()
);
create table if not exists public.player_daily_login_claims (
 user_id uuid not null references auth.users(id) on delete cascade,
 claim_date date not null,
 streak_day integer not null check(streak_day between 1 and 30),
 coins integer not null check(coins>=0),
 created_at timestamptz not null default now(),
 primary key(user_id,claim_date)
);
create table if not exists public.player_game_settings (
 user_id uuid primary key references auth.users(id) on delete cascade,
 settings jsonb not null default '{}'::jsonb,
 updated_at timestamptz not null default now()
);
create table if not exists public.ranked_match_results (
 match_id uuid primary key references public.matches(id) on delete cascade,
 season_id uuid not null references public.ranked_seasons(id),
 winner_user_id uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
create table if not exists public.private_tournament_matches (
 tournament_id uuid not null references public.private_tournaments(id) on delete cascade,
 match_id uuid not null unique references public.matches(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(tournament_id,match_id)
);
create table if not exists public.guild_mission_contributions (
 mission_id uuid not null references public.guild_missions(id) on delete cascade,
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 contribution integer not null check(contribution>0),
 created_at timestamptz not null default now(),
 primary key(mission_id,match_id,user_id)
);
create index if not exists matches_type_status_idx on public.matches(match_type,status,completed_at desc);
create index if not exists private_tournament_entries_user_idx on public.private_tournament_entries(user_id,tournament_id);
create index if not exists chat_match_created_idx on public.match_chat_messages(match_id,created_at desc);

alter table public.player_feature_wallet enable row level security;
alter table public.player_daily_login_claims enable row level security;
alter table public.player_game_settings enable row level security;
alter table public.ranked_match_results enable row level security;
alter table public.private_tournament_matches enable row level security;
alter table public.guild_mission_contributions enable row level security;

drop policy if exists feature_wallet_self_read on public.player_feature_wallet;
create policy feature_wallet_self_read on public.player_feature_wallet for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists daily_login_self_read on public.player_daily_login_claims;
create policy daily_login_self_read on public.player_daily_login_claims for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists game_settings_self on public.player_game_settings;
create policy game_settings_self on public.player_game_settings for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists ranked_results_read on public.ranked_match_results;
create policy ranked_results_read on public.ranked_match_results for select to authenticated using(exists(select 1 from public.match_players p where p.match_id=ranked_match_results.match_id and p.user_id=(select auth.uid())));
drop policy if exists private_tournament_matches_read on public.private_tournament_matches;
create policy private_tournament_matches_read on public.private_tournament_matches for select to authenticated using(public.ulp_is_private_tournament_member(tournament_id));
drop policy if exists guild_contributions_read on public.guild_mission_contributions;
create policy guild_contributions_read on public.guild_mission_contributions for select to authenticated using(exists(select 1 from public.clan_members cm join public.guild_missions gm on gm.clan_id=cm.clan_id where gm.id=guild_mission_contributions.mission_id and cm.user_id=(select auth.uid())));

revoke insert,update,delete on public.player_feature_wallet,public.player_daily_login_claims,public.player_game_settings,public.ranked_match_results,public.private_tournament_matches,public.guild_mission_contributions from anon,authenticated;

create or replace function public.ulp_current_ranked_season()
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_start timestamptz; v_end timestamptz; v_id uuid; v_key text;
begin
 v_start:=date_trunc('month',clock_timestamp() at time zone 'UTC') at time zone 'UTC';
 v_end:=v_start+interval '1 month'; v_key:=to_char(v_start at time zone 'UTC','YYYY-MM');
 update public.ranked_seasons set status='finished' where status='active' and ends_at<=clock_timestamp();
 insert into public.ranked_seasons(season_key,title,starts_at,ends_at,status)
 values(v_key,'Ranked Season '||v_key,v_start,v_end,'active')
 on conflict(season_key) do update set status=case when ranked_seasons.ends_at>clock_timestamp() then 'active' else 'finished' end
 returning id into v_id;
 return v_id;
end $$;

create or replace function public.create_ranked_match(p_display_name text default 'Player')
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v jsonb; v_id uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 perform public.ulp_current_ranked_season();
 v:=public.create_match(p_display_name,2); v_id:=(v->>'match_id')::uuid;
 update public.matches set match_type='ranked',allow_spectators=true where id=v_id;
 return v||jsonb_build_object('match_type','ranked');
end $$;

create or replace function public.record_ranked_result(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_match public.matches%rowtype; v_season uuid; v_winner uuid; v_count integer; v_user uuid:=auth.uid();
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select * into v_match from public.matches where id=p_match_id for update;
 if not found or v_match.match_type<>'ranked' then raise exception 'Ranked match not found'; end if;
 if v_match.status<>'completed' then raise exception 'Match is not completed'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_user) then raise exception 'Not a participant'; end if;
 if exists(select 1 from public.ranked_match_results where match_id=p_match_id) then
   return jsonb_build_object('status','already_recorded');
 end if;
 select count(*) into v_count from public.match_players where match_id=p_match_id;
 if v_count<>2 then raise exception 'Ranked matches require exactly two players'; end if;
 select user_id into v_winner from public.match_players where id=v_match.winner_player_id;
 if v_winner is null then raise exception 'Winner could not be verified'; end if;
 v_season:=public.ulp_current_ranked_season();
 insert into public.ranked_match_results(match_id,season_id,winner_user_id) values(p_match_id,v_season,v_winner);
 insert into public.player_ranked_stats(season_id,user_id,rating,tier,matches_played,wins)
 select v_season,p.user_id,case when p.user_id=v_winner then 25 else 0 end,
   case when p.user_id=v_winner then 'Bronze' else 'Bronze' end,1,case when p.user_id=v_winner then 1 else 0 end
 from public.match_players p where p.match_id=p_match_id
 on conflict(season_id,user_id) do update set
 rating=greatest(0,player_ranked_stats.rating+case when excluded.wins=1 then 25 else -15 end),
 matches_played=player_ranked_stats.matches_played+1,
 wins=player_ranked_stats.wins+excluded.wins,
 tier=case
  when greatest(0,player_ranked_stats.rating+case when excluded.wins=1 then 25 else -15 end)>=1800 then 'Champion'
  when greatest(0,player_ranked_stats.rating+case when excluded.wins=1 then 25 else -15 end)>=1400 then 'Diamond'
  when greatest(0,player_ranked_stats.rating+case when excluded.wins=1 then 25 else -15 end)>=1050 then 'Platinum'
  when greatest(0,player_ranked_stats.rating+case when excluded.wins=1 then 25 else -15 end)>=700 then 'Gold'
  when greatest(0,player_ranked_stats.rating+case when excluded.wins=1 then 25 else -15 end)>=350 then 'Silver'
  else 'Bronze' end,
 updated_at=clock_timestamp();
 return jsonb_build_object('status','recorded','season_id',v_season,'winner_user_id',v_winner);
end $$;

create or replace function public.get_ranked_leaderboard(p_limit integer default 50)
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (
  select s.user_id,coalesce(p.display_name,'Player') display_name,coalesce(p.avatar_emoji,'🧩') avatar_emoji,
         s.rating,s.tier,s.matches_played,s.wins
  from public.player_ranked_stats s left join public.player_profiles p on p.user_id=s.user_id
  where s.season_id=public.ulp_current_ranked_season()
  order by s.rating desc,s.wins desc,s.updated_at asc limit greatest(1,least(p_limit,100))
 ) x
$$;

create or replace function public.save_player_cosmetics(p_frame text,p_banner text,p_name_color text,p_title text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_frame text:=coalesce(p_frame,'default'); v_banner text:=coalesce(p_banner,'nebula'); v_color text:=coalesce(p_name_color,'#ffffff'); v_title text:=left(coalesce(p_title,'Rookie'),24);
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if v_frame not in ('default','gold','neon','diamond') or v_banner not in ('nebula','ember','ocean') or v_color !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'Invalid cosmetic selection'; end if;
 insert into public.player_cosmetics(user_id,avatar_frame,profile_banner,name_color,player_title)
 values(v_user,v_frame,v_banner,v_color,v_title)
 on conflict(user_id) do update set avatar_frame=excluded.avatar_frame,profile_banner=excluded.profile_banner,name_color=excluded.name_color,player_title=excluded.player_title,updated_at=clock_timestamp();
 return jsonb_build_object('saved',true);
end $$;

create or replace function public.save_game_settings(p_settings jsonb)
returns jsonb language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_settings is null or jsonb_typeof(p_settings)<>'object' or pg_column_size(p_settings)>4096 then raise exception 'Invalid settings'; end if;
 insert into public.player_game_settings(user_id,settings) values(auth.uid(),p_settings)
 on conflict(user_id) do update set settings=excluded.settings,updated_at=clock_timestamp();
 return jsonb_build_object('saved',true);
end $$;

create or replace function public.claim_daily_login()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_day date:=(clock_timestamp() at time zone 'Asia/Dhaka')::date; v_prev date; v_streak integer; v_reward integer;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 insert into public.player_feature_wallet(user_id) values(v_user) on conflict do nothing;
 select last_login_date,login_streak into v_prev,v_streak from public.player_feature_wallet where user_id=v_user for update;
 if v_prev=v_day then return jsonb_build_object('claimed',false,'already_claimed',true,'streak',v_streak); end if;
 v_streak:=case when v_prev=v_day-1 then least(30,v_streak+1) else 1 end;
 v_reward:=case when v_streak=30 then 500 when v_streak=14 then 200 when v_streak=7 then 100 when v_streak%7=0 then 150 else 10+least(v_streak,30)*2 end;
 insert into public.player_daily_login_claims(user_id,claim_date,streak_day,coins) values(v_user,v_day,v_streak,v_reward);
 update public.player_feature_wallet set coins=coins+v_reward,login_streak=v_streak,last_login_date=v_day,updated_at=clock_timestamp() where user_id=v_user;
 return jsonb_build_object('claimed',true,'streak',v_streak,'coins',v_reward,'total_coins',(select coins from public.player_feature_wallet where user_id=v_user));
end $$;

create or replace function public.get_daily_puzzle()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_day date:=(clock_timestamp() at time zone 'Asia/Dhaka')::date; v_seed bigint;
begin
 insert into public.daily_puzzles(puzzle_date,puzzle_seed,difficulty,reward_coins)
 values(v_day,(hashtextextended(v_day::text||'ULM-PUZZLE-DAILY',0) & 9223372036854775807),
   case when extract(day from v_day)::integer%3=0 then 'hard' when extract(day from v_day)::integer%3=1 then 'easy' else 'normal' end,25)
 on conflict(puzzle_date) do nothing;
 select puzzle_seed into v_seed from public.daily_puzzles where puzzle_date=v_day;
 return jsonb_build_object('date',v_day,'seed',v_seed,'reward_coins',25);
end $$;

create or replace function public.create_daily_match(p_display_name text default 'Player')
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v jsonb; v_match uuid; v_day date:=(clock_timestamp() at time zone 'Asia/Dhaka')::date;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 perform public.get_daily_puzzle();
 v:=public.create_match(p_display_name,2);v_match:=(v->>'match_id')::uuid;
 update public.matches set match_type='daily',daily_puzzle_date=v_day where id=v_match;
 return v||jsonb_build_object('match_type','daily','puzzle_date',v_day);
end $$;

create or replace function public.claim_daily_puzzle(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_day date:=(clock_timestamp() at time zone 'Asia/Dhaka')::date; v_score integer; v_reward integer:=25;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if not exists(select 1 from public.matches m join public.match_players p on p.match_id=m.id
   where m.id=p_match_id and m.match_type='daily' and m.status='completed'
   and m.daily_puzzle_date=v_day and p.user_id=v_user) then
   raise exception 'A completed server-verified daily match is required';
 end if;
 select score into v_score from public.match_players where match_id=p_match_id and user_id=v_user;
 insert into public.daily_puzzle_completions(puzzle_date,user_id,score,reward_claimed)
 values(v_day,v_user,least(500,greatest(0,v_score)),true) on conflict(puzzle_date,user_id) do nothing;
 if not found then return jsonb_build_object('claimed',false,'already_completed',true); end if;
 insert into public.player_feature_wallet(user_id,coins) values(v_user,v_reward)
 on conflict(user_id) do update set coins=player_feature_wallet.coins+v_reward,updated_at=clock_timestamp();
 return jsonb_build_object('claimed',true,'coins',v_reward,'score',v_score);
end $$;

create or replace function public.create_clan(p_tag text,p_name text,p_description text default '')
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_id uuid; v_tag text:=upper(regexp_replace(coalesce(p_tag,''),'[^A-Za-z0-9]','','g'));
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if char_length(v_tag) not between 3 and 6 or char_length(btrim(p_name)) not between 3 and 24 then raise exception 'Clan tag must be 3-6 chars and name 3-24 chars'; end if;
 if exists(select 1 from public.clan_members where user_id=v_user) then raise exception 'Leave your current clan first'; end if;
 insert into public.clans(clan_tag,name,description,owner_id) values(v_tag,left(btrim(p_name),24),left(coalesce(p_description,''),180),v_user) returning id into v_id;
 return jsonb_build_object('clan_id',v_id,'clan_tag',v_tag);
end $$;

create or replace function public.invite_clan_member(p_clan_id uuid,p_invitee uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_id uuid;
begin
 if v_user is null or p_invitee=v_user then raise exception 'Invalid invite'; end if;
 if not exists(select 1 from public.clan_members where clan_id=p_clan_id and user_id=v_user and role in ('owner','officer')) then raise exception 'Only clan officers can invite'; end if;
 if exists(select 1 from public.clan_members where user_id=p_invitee) then raise exception 'Player already belongs to a clan'; end if;
 insert into public.clan_invites(clan_id,inviter_id,invitee_id) values(p_clan_id,v_user,p_invitee)
 on conflict(clan_id,invitee_id) do update set inviter_id=excluded.inviter_id,status='pending',created_at=clock_timestamp()
 returning id into v_id;
 insert into public.player_notifications(user_id,kind,title,body,payload)
 values(p_invitee,'match_invite','Clan invitation','You have a new clan invitation',jsonb_build_object('clan_id',p_clan_id,'invite_id',v_id));
 return jsonb_build_object('invite_id',v_id);
end $$;

create or replace function public.respond_clan_invite(p_invite_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_inv public.clan_invites%rowtype;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select * into v_inv from public.clan_invites where id=p_invite_id and invitee_id=auth.uid() for update;
 if not found or v_inv.status<>'pending' then raise exception 'Invite not found or expired'; end if;
 if p_accept and exists(select 1 from public.clan_members where user_id=auth.uid()) then raise exception 'Leave your current clan first'; end if;
 update public.clan_invites set status=case when p_accept then 'accepted' else 'rejected' end where id=p_invite_id;
 if p_accept then insert into public.clan_members(clan_id,user_id,role) values(v_inv.clan_id,auth.uid(),'member'); end if;
 return jsonb_build_object('accepted',p_accept,'clan_id',v_inv.clan_id);
end $$;

create or replace function public.leave_clan(p_clan_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_role text; v_successor uuid;
begin
 select role into v_role from public.clan_members where clan_id=p_clan_id and user_id=v_user for update;
 if not found then raise exception 'You are not in this clan'; end if;
 if v_role='owner' then
   select user_id into v_successor from public.clan_members where clan_id=p_clan_id and user_id<>v_user order by joined_at limit 1;
   if v_successor is null then delete from public.clans where id=p_clan_id; return jsonb_build_object('deleted',true); end if;
   update public.clan_members set role='owner' where clan_id=p_clan_id and user_id=v_successor;
   update public.clans set owner_id=v_successor where id=p_clan_id;
 end if;
 delete from public.clan_members where clan_id=p_clan_id and user_id=v_user;
 return jsonb_build_object('left',true);
end $$;

create or replace function public.create_guild_mission(p_clan_id uuid,p_title text,p_goal integer,p_reward integer,p_ends_at timestamptz)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_id uuid;
begin
 if not exists(select 1 from public.clan_members where clan_id=p_clan_id and user_id=auth.uid() and role in ('owner','officer')) then raise exception 'Officer access required'; end if;
 if p_goal not between 1 and 100000 or p_reward not between 0 and 5000 or p_ends_at<=clock_timestamp() or p_ends_at>clock_timestamp()+interval '30 days' then raise exception 'Invalid mission parameters'; end if;
 insert into public.guild_missions(clan_id,title,goal,reward_coins,ends_at,created_by)
 values(p_clan_id,left(btrim(p_title),60),p_goal,p_reward,p_ends_at,auth.uid()) returning id into v_id;
 return jsonb_build_object('mission_id',v_id);
end $$;

create or replace function public.create_custom_room(p_display_name text,p_title text,p_password text,p_max_players integer default 2)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_match jsonb; v_match_id uuid; v_room uuid; v_code text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_max_players not between 2 and 8 or char_length(coalesce(p_password,'')) not between 0 and 32 then raise exception 'Invalid room settings'; end if;
 v_match:=public.create_match(p_display_name,p_max_players); v_match_id:=(v_match->>'match_id')::uuid;
 update public.matches set match_type='custom' where id=v_match_id;
 v_code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 insert into public.custom_game_rooms(room_code,host_id,title,password_hash,max_players,match_id)
 values(v_code,auth.uid(),left(coalesce(p_title,'Private Room'),32),case when coalesce(p_password,'')='' then null else extensions.crypt(p_password,extensions.gen_salt('bf')) end,p_max_players,v_match_id)
 returning id into v_room;
 insert into public.custom_room_members(room_id,user_id) values(v_room,auth.uid());
 return jsonb_build_object('room_id',v_room,'room_code',v_code,'match_id',v_match_id,'player_id',v_match->>'player_id');
end $$;

create or replace function public.join_custom_room(p_room_code text,p_password text,p_display_name text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_room public.custom_game_rooms%rowtype; v_count integer; v_join jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select * into v_room from public.custom_game_rooms where room_code=upper(btrim(p_room_code)) for update;
 if not found or v_room.status<>'open' or v_room.expires_at<=clock_timestamp() then raise exception 'Room is closed or expired'; end if;
 if v_room.password_hash is not null and extensions.crypt(coalesce(p_password,''),v_room.password_hash)<>v_room.password_hash then raise exception 'Incorrect room password'; end if;
 select count(*) into v_count from public.custom_room_members where room_id=v_room.id;
 if v_count>=v_room.max_players then raise exception 'Room is full'; end if;
 v_join:=public.join_match(v_room.match_id,p_display_name);
 insert into public.custom_room_members(room_id,user_id) values(v_room.id,auth.uid()) on conflict do nothing;
 return v_join||jsonb_build_object('room_id',v_room.id,'room_code',v_room.room_code);
end $$;

create or replace function public.create_private_tournament(p_title text,p_max_players integer,p_starts_at timestamptz,p_ends_at timestamptz,p_clan_id uuid default null)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_id uuid; v_code text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_max_players not between 2 and 64 or p_starts_at<clock_timestamp() or p_ends_at<=p_starts_at then raise exception 'Invalid tournament schedule'; end if;
 if p_clan_id is not null and not exists(select 1 from public.clan_members where clan_id=p_clan_id and user_id=auth.uid()) then raise exception 'Clan membership required'; end if;
 v_code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
 insert into public.private_tournaments(owner_id,clan_id,title,invite_code,max_players,starts_at,ends_at,status)
 values(auth.uid(),p_clan_id,left(btrim(p_title),48),v_code,p_max_players,p_starts_at,p_ends_at,'open') returning id into v_id;
 insert into public.private_tournament_entries(tournament_id,user_id) values(v_id,auth.uid());
 return jsonb_build_object('tournament_id',v_id,'invite_code',v_code);
end $$;

create or replace function public.join_private_tournament(p_invite_code text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_t public.private_tournaments%rowtype; v_count integer;
begin
 select * into v_t from public.private_tournaments where invite_code=upper(btrim(p_invite_code)) for update;
 if not found or v_t.status not in ('open','scheduled') or v_t.ends_at<=clock_timestamp() then raise exception 'Tournament not open'; end if;
 if v_t.clan_id is not null and not exists(select 1 from public.clan_members where clan_id=v_t.clan_id and user_id=auth.uid()) then raise exception 'This tournament is for clan members'; end if;
 select count(*) into v_count from public.private_tournament_entries where tournament_id=v_t.id;
 if v_count>=v_t.max_players then raise exception 'Tournament is full'; end if;
 insert into public.private_tournament_entries(tournament_id,user_id) values(v_t.id,auth.uid()) on conflict do nothing;
 return jsonb_build_object('tournament_id',v_t.id,'joined',true);
end $$;

create or replace function public.create_private_tournament_match(p_tournament_id uuid,p_display_name text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_t public.private_tournaments%rowtype; v_match jsonb; v_mid uuid;
begin
 select * into v_t from public.private_tournaments where id=p_tournament_id for update;
 if not found or v_t.owner_id<>auth.uid() then raise exception 'Tournament owner access required'; end if;
 if clock_timestamp()<v_t.starts_at or clock_timestamp()>=v_t.ends_at then raise exception 'Tournament is outside its scheduled window'; end if;
 if v_t.status not in ('open','running') then raise exception 'Tournament is closed'; end if;
 v_match:=public.create_match(p_display_name,least(8,v_t.max_players));v_mid:=(v_match->>'match_id')::uuid;
 update public.matches set match_type='tournament',private_tournament_id=p_tournament_id where id=v_mid;
 insert into public.private_tournament_matches(tournament_id,match_id) values(p_tournament_id,v_mid);
 update public.private_tournaments set status='running' where id=p_tournament_id;
 return v_match||jsonb_build_object('tournament_id',p_tournament_id);
end $$;

create or replace function public.join_match_spectator(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if exists(select 1 from public.match_players where match_id=p_match_id and user_id=auth.uid()) then raise exception 'Players cannot spectate their own match'; end if;
 if not exists(select 1 from public.matches where id=p_match_id and status='running' and allow_spectators) then raise exception 'Match is not open to spectators'; end if;
 insert into public.match_spectators(match_id,user_id) values(p_match_id,auth.uid()) on conflict do nothing;
 return jsonb_build_object('joined',true,'match_id',p_match_id);
end $$;

create or replace function public.leave_match_spectator(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$ begin delete from public.match_spectators where match_id=p_match_id and user_id=auth.uid(); return jsonb_build_object('left',true); end $$;

create or replace function public.send_match_chat(p_match_id uuid,p_kind text,p_message text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_message text:=btrim(coalesce(p_message,'')); v_id bigint;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_kind not in ('quick','emoji') then raise exception 'Invalid chat type'; end if;
 if char_length(v_message) not between 1 and 48 then raise exception 'Message must be 1-48 characters'; end if;
 if p_kind='quick' and v_message not in ('Good game!','Nice move!','Well played!','Good luck!','Thanks!','তুমি ভালো খেলেছ!','শুভকামনা!','ধন্যবাদ!') then raise exception 'Quick chat phrase is not allowed'; end if;
 if p_kind='emoji' and v_message not in ('👍','👏','🔥','😂','😮','❤️','😎','🎉') then raise exception 'Emoji is not allowed'; end if;
 if not exists(select 1 from public.matches where id=p_match_id and status='running') then raise exception 'Chat is available only during a live match'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=auth.uid()) and not exists(select 1 from public.match_spectators where match_id=p_match_id and user_id=auth.uid()) then raise exception 'Not a match participant'; end if;
 if exists(select 1 from public.match_chat_messages where match_id=p_match_id and user_id=auth.uid() and created_at>clock_timestamp()-interval '1500 milliseconds') then raise exception 'Please slow down'; end if;
 insert into public.match_chat_messages(match_id,user_id,message_kind,message) values(p_match_id,auth.uid(),p_kind,v_message) returning id into v_id;
 return jsonb_build_object('message_id',v_id);
end $$;

create or replace function public.mark_notifications_read(p_notification_id uuid default null)
returns integer language plpgsql security definer set search_path=''
as $$
declare v_count integer;
begin
 update public.player_notifications set is_read=true where user_id=auth.uid() and (p_notification_id is null or id=p_notification_id);
 get diagnostics v_count=row_count; return v_count;
end $$;

create or replace function public.get_my_feature_wallet()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v jsonb;
begin
 insert into public.player_feature_wallet(user_id) values(auth.uid()) on conflict do nothing;
 select to_jsonb(w) into v from public.player_feature_wallet w where user_id=auth.uid();
 return v;
end $$;

-- Record verified guild progress from completed matches, never from a client-supplied score.
create or replace function public.ulp_apply_guild_mission_progress()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v record; v_lines integer;
begin
 if new.status<>'completed' or old.status='completed' then return new; end if;
 for v in
  select distinct cm.clan_id,cm.user_id,gm.id mission_id,gm.goal,gm.progress
  from public.match_players mp
  join public.clan_members cm on cm.user_id=mp.user_id
  join public.guild_missions gm on gm.clan_id=cm.clan_id and gm.status='active' and gm.ends_at>clock_timestamp()
  where mp.match_id=new.id
 loop
  select coalesce(sum(mm.lines_cleared),0)::integer into v_lines from public.match_moves mm
   join public.match_players mp on mp.id=mm.match_player_id
   where mm.match_id=new.id and mp.user_id=v.user_id;
  if v_lines>0 then
   insert into public.guild_mission_contributions(mission_id,match_id,user_id,contribution)
   values(v.mission_id,new.id,v.user_id,v_lines) on conflict do nothing;
   if found then
    update public.guild_missions set progress=least(goal,progress+v_lines),
      status=case when least(goal,progress+v_lines)>=goal then 'completed' else status end
    where id=v.mission_id and status='active';
   end if;
  end if;
 end loop;
 return new;
end $$;
drop trigger if exists ulp_guild_mission_match_complete on public.matches;
create trigger ulp_guild_mission_match_complete after update of status on public.matches
for each row execute function public.ulp_apply_guild_mission_progress();

-- Auto-capture the authoritative move log for real server matches.
create or replace function public.ulp_capture_match_replay()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_replay jsonb; v_count integer;
begin
 if new.status<>'completed' or old.status='completed' then return new; end if;
 select count(*) into v_count from public.match_moves where match_id=new.id;
 select coalesce(jsonb_agg(jsonb_build_object('player_id',match_player_id,'shape',shape,'row',row_index,'col',col_index,'score_delta',score_delta,'lines',lines_cleared,'revision',board_revision,'at',created_at) order by created_at,id),'[]'::jsonb)
 into v_replay from public.match_moves where match_id=new.id;
 insert into public.match_replays(match_id,replay,move_count) values(new.id,v_replay,v_count)
 on conflict(match_id) do update set replay=excluded.replay,move_count=excluded.move_count,created_at=clock_timestamp();
 return new;
end $$;
drop trigger if exists ulp_capture_replay_after_match on public.matches;
create trigger ulp_capture_replay_after_match after update of status on public.matches
for each row execute function public.ulp_capture_match_replay();

-- Restrict direct table writes; all mutations go through the checked RPCs above.
revoke all on function public.create_ranked_match(text),public.record_ranked_result(uuid),public.get_ranked_leaderboard(integer),
 public.save_player_cosmetics(text,text,text,text),public.save_game_settings(jsonb),public.claim_daily_login(),
 public.get_daily_puzzle(),public.create_daily_match(text),public.claim_daily_puzzle(uuid),public.create_clan(text,text,text),
 public.invite_clan_member(uuid,uuid),public.respond_clan_invite(uuid,boolean),public.leave_clan(uuid),
 public.create_guild_mission(uuid,text,integer,integer,timestamptz),public.create_custom_room(text,text,text,integer),
 public.join_custom_room(text,text,text),public.create_private_tournament(text,integer,timestamptz,timestamptz,uuid),
 public.join_private_tournament(text),public.create_private_tournament_match(uuid,text),
 public.join_match_spectator(uuid),public.leave_match_spectator(uuid),public.send_match_chat(uuid,text,text),
 public.mark_notifications_read(uuid),public.get_my_feature_wallet()
 from public,anon;
grant execute on function public.create_ranked_match(text),public.record_ranked_result(uuid),public.get_ranked_leaderboard(integer),
 public.save_player_cosmetics(text,text,text,text),public.save_game_settings(jsonb),public.claim_daily_login(),
 public.get_daily_puzzle(),public.create_daily_match(text),public.claim_daily_puzzle(uuid),public.create_clan(text,text,text),
 public.invite_clan_member(uuid,uuid),public.respond_clan_invite(uuid,boolean),public.leave_clan(uuid),
 public.create_guild_mission(uuid,text,integer,integer,timestamptz),public.create_custom_room(text,text,text,integer),
 public.join_custom_room(text,text,text),public.create_private_tournament(text,integer,timestamptz,timestamptz,uuid),
 public.join_private_tournament(text),public.create_private_tournament_match(uuid,text),
 public.join_match_spectator(uuid),public.leave_match_spectator(uuid),public.send_match_chat(uuid,text,text),
 public.mark_notifications_read(uuid),public.get_my_feature_wallet()
 to authenticated;

-- Deterministic daily trays are derived from the server-issued seed, not client input.
create or replace function private.start_match(p_match_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user_id uuid:=auth.uid(); v_match public.matches%rowtype; v_count integer; v_started timestamptz;
 v_seed bigint; v_board record;
begin
 if v_user_id is null then raise exception 'Authentication required'; end if;
 select * into v_match from public.matches where id=p_match_id for update;
 if not found then raise exception 'Match not found'; end if;
 if v_match.created_by<>v_user_id then raise exception 'Only the match host can start it'; end if;
 if v_match.status<>'waiting' then raise exception 'Match is not waiting'; end if;
 select count(*) into v_count from public.match_players where match_id=p_match_id;
 if v_count<2 then raise exception 'At least two players are required'; end if;
 if v_match.match_type='daily' then
   select puzzle_seed into v_seed from public.daily_puzzles where puzzle_date=v_match.daily_puzzle_date;
   if v_seed is null then raise exception 'Daily puzzle seed is missing'; end if;
 end if;
 v_started:=clock_timestamp();
 update public.matches set status='running',started_at=v_started,ends_at=v_started+make_interval(secs=>duration_seconds) where id=p_match_id;
 update public.match_players set player_status='playing' where match_id=p_match_id;
 for v_board in select pb.id,pb.match_player_id from public.player_boards pb join public.match_players mp on mp.id=pb.match_player_id where mp.match_id=p_match_id loop
  if v_match.match_type='daily' then
   update public.player_boards set tray_state=(select jsonb_agg(s.shape) from (select shape from private.puzzle_shapes order by md5(shape::text||v_seed::text) limit 3) s),turn_index=0,updated_at=v_started where id=v_board.id;
  else
   update public.player_boards set tray_state=(select jsonb_agg(s.shape) from (select shape from private.puzzle_shapes order by random() limit 3) s),turn_index=0,updated_at=v_started where id=v_board.id;
  end if;
 end loop;
 return jsonb_build_object('match_id',p_match_id,'status','running','started_at',v_started,'ends_at',v_started+make_interval(secs=>v_match.duration_seconds),'match_type',v_match.match_type);
end $$;
create or replace function public.join_match(p_match_id uuid,p_display_name text default 'Player')
returns jsonb language plpgsql security definer set search_path=''
as $$
begin
 if exists(select 1 from public.matches where id=p_match_id and private_tournament_id is not null)
   and not exists(select 1 from public.private_tournament_entries where tournament_id=(select private_tournament_id from public.matches where id=p_match_id) and user_id=auth.uid()) then
   raise exception 'Tournament entry required to join this match';
 end if;
 return private.join_match(p_match_id,p_display_name);
end $$;

-- Ranked results are applied once when a verified ranked match is completed.
create or replace function public.ulp_apply_ranked_result()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if new.status='completed' and old.status<>'completed' and new.match_type='ranked' then
   perform public.record_ranked_result(new.id);
 end if;
 return new;
end $$;
drop trigger if exists ulp_ranked_result_after_match on public.matches;
create trigger ulp_ranked_result_after_match after update of status on public.matches for each row execute function public.ulp_apply_ranked_result();

-- Private tournament match results come only from the verified match_players scores.
create or replace function public.ulp_apply_private_tournament_result()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v record;
begin
 if new.status<>'completed' or old.status='completed' or new.private_tournament_id is null then return new; end if;
 for v in select mp.user_id,mp.score from public.match_players mp
   join public.private_tournament_entries e on e.tournament_id=new.private_tournament_id and e.user_id=mp.user_id
   where mp.match_id=new.id
 loop
   update public.private_tournament_entries set score=greatest(score,v.score)
    where tournament_id=new.private_tournament_id and user_id=v.user_id;
 end loop;
 return new;
end $$;
drop trigger if exists ulp_private_tournament_result_after_match on public.matches;
create trigger ulp_private_tournament_result_after_match after update of status on public.matches for each row execute function public.ulp_apply_private_tournament_result();

-- Keep room lifecycle synchronized with its linked match.
create or replace function public.ulp_sync_custom_room_status()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if new.status='running' then update public.custom_game_rooms set status='running' where match_id=new.id and status='open'; end if;
 if new.status='completed' then update public.custom_game_rooms set status='finished' where match_id=new.id; end if;
 return new;
end $$;
drop trigger if exists ulp_sync_custom_room_after_match on public.matches;
create trigger ulp_sync_custom_room_after_match after update of status on public.matches for each row execute function public.ulp_sync_custom_room_status();

-- Enable change streams for chat and notifications when the default publication is present.
do $$ begin
 alter publication supabase_realtime add table public.match_chat_messages;
exception when duplicate_object then null; when undefined_object then null; when insufficient_privilege then null; end $$;
do $$ begin
 alter publication supabase_realtime add table public.player_notifications;
exception when duplicate_object then null; when undefined_object then null; when insufficient_privilege then null; end $$;

revoke all on function public.ulp_current_ranked_season(),public.ulp_apply_ranked_result(),public.ulp_apply_private_tournament_result(),public.ulp_sync_custom_room_status(),public.ulp_apply_guild_mission_progress(),public.ulp_capture_match_replay() from public,anon,authenticated;
revoke all on function private.start_match(uuid) from public,anon,authenticated;
grant execute on function private.start_match(uuid) to authenticated;
grant execute on function public.create_daily_match(text),public.claim_daily_puzzle(uuid) to authenticated;

-- Close direct-write paths that would bypass RPC validation, throttling or reward checks.
drop policy if exists cosmetics_self on public.player_cosmetics;
create policy cosmetics_read_self on public.player_cosmetics for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists notifications_update_self on public.player_notifications;
drop policy if exists clan_invites_respond on public.clan_invites;
drop policy if exists guild_missions_create on public.guild_missions;
drop policy if exists rooms_create on public.custom_game_rooms;
drop policy if exists rooms_host_update on public.custom_game_rooms;
drop policy if exists room_members_join on public.custom_room_members;
drop policy if exists private_tournaments_create on public.private_tournaments;
drop policy if exists private_tournaments_update on public.private_tournaments;
drop policy if exists private_entries_join on public.private_tournament_entries;
drop policy if exists spectators_join on public.match_spectators;
drop policy if exists match_chat_insert on public.match_chat_messages;
revoke insert,update,delete on public.player_cosmetics,public.player_notifications,public.clan_invites,
 public.guild_missions,public.custom_game_rooms,public.custom_room_members,public.private_tournaments,
 public.private_tournament_entries,public.match_spectators,public.match_chat_messages from anon,authenticated;

create table if not exists public.guild_mission_reward_claims(
 mission_id uuid not null references public.guild_missions(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 claimed_at timestamptz not null default now(),
 primary key(mission_id,user_id)
);
alter table public.guild_mission_reward_claims enable row level security;
drop policy if exists guild_reward_claims_self_read on public.guild_mission_reward_claims;
create policy guild_reward_claims_self_read on public.guild_mission_reward_claims for select to authenticated using(user_id=(select auth.uid()));
revoke insert,update,delete on public.guild_mission_reward_claims from anon,authenticated;

create or replace function public.claim_guild_mission_reward(p_mission_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_mission public.guild_missions%rowtype; v_amount integer;
begin
 select * into v_mission from public.guild_missions where id=p_mission_id and status='completed' for update;
 if not found then raise exception 'Mission is not completed'; end if;
 if not exists(select 1 from public.guild_mission_contributions where mission_id=p_mission_id and user_id=auth.uid()) then raise exception 'No verified contribution found'; end if;
 insert into public.guild_mission_reward_claims(mission_id,user_id) values(p_mission_id,auth.uid()) on conflict do nothing;
 if not found then return jsonb_build_object('claimed',false,'already_claimed',true); end if;
 v_amount:=v_mission.reward_coins;
 insert into public.player_feature_wallet(user_id,coins) values(auth.uid(),v_amount)
 on conflict(user_id) do update set coins=player_feature_wallet.coins+v_amount,updated_at=clock_timestamp();
 return jsonb_build_object('claimed',true,'coins',v_amount);
end $$;

create or replace function public.get_my_clan()
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce((select jsonb_build_object('clan',to_jsonb(c),'role',m.role,
  'members',(select coalesce(jsonb_agg(jsonb_build_object('user_id',cm.user_id,'role',cm.role,'display_name',coalesce(pp.display_name,'Player'),'player_tag',pp.player_tag) order by cm.joined_at),'[]'::jsonb)
   from public.clan_members cm left join public.player_profiles pp on pp.user_id=cm.user_id where cm.clan_id=c.id),
  'missions',(select coalesce(jsonb_agg(to_jsonb(gm) order by gm.created_at desc),'[]'::jsonb) from public.guild_missions gm where gm.clan_id=c.id))
 from public.clan_members m join public.clans c on c.id=m.clan_id where m.user_id=auth.uid()),'{}'::jsonb)
$$;

create or replace function public.get_my_notifications(p_limit integer default 30)
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc),'[]'::jsonb)
 from (select * from public.player_notifications where user_id=auth.uid() order by created_at desc limit greatest(1,least(p_limit,100))) n
$$;

create or replace function public.get_my_game_settings()
returns jsonb language sql stable security definer set search_path=''
as $$ select coalesce((select settings from public.player_game_settings where user_id=auth.uid()),'{}'::jsonb) $$;

create or replace function public.get_my_cosmetics()
returns jsonb language sql stable security definer set search_path=''
as $$ select coalesce((select to_jsonb(c) from public.player_cosmetics c where user_id=auth.uid()),'{}'::jsonb) $$;

create or replace function public.get_private_tournament_leaderboard(p_tournament_id uuid)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.ulp_is_private_tournament_member(p_tournament_id) then raise exception 'Tournament membership required'; end if;
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (
  select e.user_id,coalesce(p.display_name,'Player') display_name,e.score,e.joined_at
  from public.private_tournament_entries e left join public.player_profiles p on p.user_id=e.user_id
  where e.tournament_id=p_tournament_id order by e.score desc,e.joined_at asc
 ) x);
end $$;

create or replace function public.get_match_replay(p_match_id uuid)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v jsonb;
begin
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=auth.uid())
 and not exists(select 1 from public.match_spectators where match_id=p_match_id and user_id=auth.uid()) then
  raise exception 'Match access required';
 end if;
 select jsonb_build_object('replay',r.replay,'move_count',r.move_count,'created_at',r.created_at) into v
 from public.match_replays r where r.match_id=p_match_id;
 return coalesce(v,'{}'::jsonb);
end $$;

create or replace function public.get_ranked_profile()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_season uuid; v jsonb;
begin
 v_season:=public.ulp_current_ranked_season();
 select to_jsonb(s) into v from public.player_ranked_stats s where s.season_id=v_season and s.user_id=auth.uid();
 return jsonb_build_object('season_id',v_season,'stats',coalesce(v,'{}'::jsonb));
end $$;

create or replace function public.get_match_chat(p_match_id uuid,p_after bigint default 0)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
begin
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=auth.uid())
 and not exists(select 1 from public.match_spectators where match_id=p_match_id and user_id=auth.uid()) then raise exception 'Match access required'; end if;
 return (select coalesce(jsonb_agg(to_jsonb(x) order by x.id),'[]'::jsonb) from (
  select m.id,m.user_id,coalesce(p.display_name,'Player') display_name,m.message_kind,m.message,m.created_at
  from public.match_chat_messages m left join public.player_profiles p on p.user_id=m.user_id
  where m.match_id=p_match_id and m.id>p_after order by m.id limit 50
 ) x);
end $$;

revoke all on function public.claim_guild_mission_reward(uuid),public.get_my_clan(),public.get_my_notifications(integer),
 public.get_my_game_settings(),public.get_my_cosmetics(),public.get_private_tournament_leaderboard(uuid),
 public.get_match_replay(uuid),public.get_ranked_profile(),public.get_match_chat(uuid,bigint) from public,anon;
grant execute on function public.claim_guild_mission_reward(uuid),public.get_my_clan(),public.get_my_notifications(integer),
 public.get_my_game_settings(),public.get_my_cosmetics(),public.get_private_tournament_leaderboard(uuid),
 public.get_match_replay(uuid),public.get_ranked_profile(),public.get_match_chat(uuid,bigint) to authenticated;

-- Spectators may read live match state, but still cannot submit moves or affect the game.
drop policy if exists spectator_read_matches on public.matches;
create policy spectator_read_matches on public.matches for select to authenticated using(
 private.is_match_participant(id) or exists(select 1 from public.match_spectators s where s.match_id=matches.id and s.user_id=(select auth.uid()))
);
drop policy if exists spectator_read_match_players on public.match_players;
create policy spectator_read_match_players on public.match_players for select to authenticated using(
 private.is_match_participant(match_id) or exists(select 1 from public.match_spectators s where s.match_id=match_players.match_id and s.user_id=(select auth.uid()))
);
drop policy if exists spectator_read_boards on public.player_boards;
create policy spectator_read_boards on public.player_boards for select to authenticated using(
 exists(select 1 from public.match_players p where p.id=player_boards.match_player_id and p.user_id=(select auth.uid()))
 or exists(select 1 from public.match_spectators s where s.match_id=player_boards.match_id and s.user_id=(select auth.uid()))
);
drop policy if exists spectator_read_moves on public.match_moves;
create policy spectator_read_moves on public.match_moves for select to authenticated using(
 exists(select 1 from public.match_players p where p.id=match_moves.match_player_id and p.user_id=(select auth.uid()))
 or exists(select 1 from public.match_spectators s where s.match_id=match_moves.match_id and s.user_id=(select auth.uid()))
);
-- The leaderboard/profile RPCs initialize the current season, so they are intentionally VOLATILE.
create or replace function public.get_ranked_leaderboard(p_limit integer default 50)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_season uuid;
begin
 v_season:=public.ulp_current_ranked_season();
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (
  select s.user_id,coalesce(p.display_name,'Player') display_name,coalesce(p.avatar_emoji,'🧩') avatar_emoji,
         s.rating,s.tier,s.matches_played,s.wins
  from public.player_ranked_stats s left join public.player_profiles p on p.user_id=s.user_id
  where s.season_id=v_season
  order by s.rating desc,s.wins desc,s.updated_at asc limit greatest(1,least(p_limit,100))
 ) x);
end $$;
create or replace function public.get_ranked_profile()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_season uuid; v jsonb;
begin
 v_season:=public.ulp_current_ranked_season();
 select to_jsonb(s) into v from public.player_ranked_stats s where s.season_id=v_season and s.user_id=auth.uid();
 return jsonb_build_object('season_id',v_season,'stats',coalesce(v,'{}'::jsonb));
end $$;

do $$ begin alter publication supabase_realtime add table public.player_boards;
exception when duplicate_object then null; when undefined_object then null; when insufficient_privilege then null; end $$;
do $$ begin alter publication supabase_realtime add table public.match_players;
exception when duplicate_object then null; when undefined_object then null; when insufficient_privilege then null; end $$;
do $$ begin alter publication supabase_realtime add table public.matches;
exception when duplicate_object then null; when undefined_object then null; when insufficient_privilege then null; end $$;

-- Aggregate only verified multiplayer outcomes and move records.
create or replace function public.ulp_update_verified_player_stats()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v record;
begin
 if new.status<>'completed' or old.status='completed' then return new; end if;
 for v in
  select mp.user_id,mp.id player_id,mp.score,mp.lines_cleared,
         case when mp.id=new.winner_player_id then 1 else 0 end won,
         coalesce((select max(mm.lines_cleared) from public.match_moves mm where mm.match_player_id=mp.id),0) best_move_lines
  from public.match_players mp where mp.match_id=new.id
 loop
  insert into public.player_statistics(user_id,verified_matches,verified_wins,total_lines,best_combo,best_verified_score)
  values(v.user_id,1,v.won,v.lines_cleared,0,v.score)
  on conflict(user_id) do update set
   verified_matches=player_statistics.verified_matches+1,
   verified_wins=player_statistics.verified_wins+excluded.verified_wins,
   total_lines=player_statistics.total_lines+excluded.total_lines,
   best_verified_score=greatest(player_statistics.best_verified_score,excluded.best_verified_score),
   updated_at=clock_timestamp();
 end loop;
 return new;
end $$;
drop trigger if exists ulp_update_verified_stats_after_match on public.matches;
create trigger ulp_update_verified_stats_after_match after update of status on public.matches
for each row execute function public.ulp_update_verified_player_stats();

create or replace function public.get_global_player_statistics(p_limit integer default 50)
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (
  select s.user_id,coalesce(p.display_name,'Player') display_name,coalesce(p.avatar_emoji,'🧩') avatar_emoji,
   s.verified_matches,s.verified_wins,s.total_lines,s.best_combo,s.best_verified_score,
   case when s.verified_matches>0 then round(s.verified_wins::numeric*100/s.verified_matches,1) else 0 end win_rate
  from public.player_statistics s left join public.player_profiles p on p.user_id=s.user_id
  order by s.verified_wins desc,s.total_lines desc,s.best_verified_score desc
  limit greatest(1,least(p_limit,100))
 ) x
$$;
revoke all on function public.ulp_update_verified_player_stats() from public,anon,authenticated;
revoke all on function public.get_global_player_statistics(integer) from public,anon;
grant execute on function public.get_global_player_statistics(integer) to authenticated;

-- Clan-vs-clan battles only count completed matches containing players from both clans.
create table if not exists public.clan_battles(
 id uuid primary key default gen_random_uuid(),
 challenger_clan_id uuid not null references public.clans(id) on delete cascade,
 opponent_clan_id uuid not null references public.clans(id) on delete cascade,
 created_by uuid not null references auth.users(id),
 status text not null default 'pending' check(status in ('pending','active','completed','rejected','cancelled')),
 challenger_score bigint not null default 0 check(challenger_score>=0),
 opponent_score bigint not null default 0 check(opponent_score>=0),
 starts_at timestamptz not null default now(),
 ends_at timestamptz not null,
 created_at timestamptz not null default now(),
 check(challenger_clan_id<>opponent_clan_id),
 check(ends_at>starts_at)
);
create table if not exists public.clan_battle_contributions(
 battle_id uuid not null references public.clan_battles(id) on delete cascade,
 match_id uuid not null references public.matches(id) on delete cascade,
 clan_id uuid not null references public.clans(id) on delete cascade,
 points integer not null check(points>0),
 created_at timestamptz not null default now(),
 primary key(battle_id,match_id,clan_id)
);
create table if not exists public.player_free_season_progress(
 season_id uuid not null references public.ranked_seasons(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 xp integer not null default 0 check(xp>=0),
 claimed_tiers integer[] not null default '{}',
 updated_at timestamptz not null default now(),
 primary key(season_id,user_id)
);
create table if not exists public.player_trophies(
 user_id uuid not null references auth.users(id) on delete cascade,
 trophy_key text not null,
 unlocked_at timestamptz not null default now(),
 primary key(user_id,trophy_key)
);
alter table public.clan_battles enable row level security;
alter table public.clan_battle_contributions enable row level security;
alter table public.player_free_season_progress enable row level security;
alter table public.player_trophies enable row level security;
drop policy if exists clan_battles_member_read on public.clan_battles;
create policy clan_battles_member_read on public.clan_battles for select to authenticated using(
 exists(select 1 from public.clan_members cm where cm.clan_id=challenger_clan_id and cm.user_id=(select auth.uid()))
 or exists(select 1 from public.clan_members cm where cm.clan_id=opponent_clan_id and cm.user_id=(select auth.uid()))
);
drop policy if exists clan_battle_contrib_member_read on public.clan_battle_contributions;
create policy clan_battle_contrib_member_read on public.clan_battle_contributions for select to authenticated using(
 exists(select 1 from public.clan_members cm where cm.clan_id=clan_battle_contributions.clan_id and cm.user_id=(select auth.uid()))
);
drop policy if exists free_pass_self_read on public.player_free_season_progress;
create policy free_pass_self_read on public.player_free_season_progress for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists trophies_self_read on public.player_trophies;
create policy trophies_self_read on public.player_trophies for select to authenticated using(user_id=(select auth.uid()));
revoke insert,update,delete on public.clan_battles,public.clan_battle_contributions,public.player_free_season_progress,public.player_trophies from anon,authenticated;

create or replace function public.create_clan_battle(p_challenger uuid,p_opponent uuid,p_ends_at timestamptz)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_id uuid;
begin
 if p_challenger=p_opponent or p_ends_at<=clock_timestamp() or p_ends_at>clock_timestamp()+interval '14 days' then raise exception 'Invalid clan battle'; end if;
 if not exists(select 1 from public.clan_members where clan_id=p_challenger and user_id=auth.uid() and role in ('owner','officer')) then raise exception 'Challenger officer access required'; end if;
 if not exists(select 1 from public.clans where id=p_opponent) then raise exception 'Opponent clan not found'; end if;
 insert into public.clan_battles(challenger_clan_id,opponent_clan_id,created_by,ends_at)
 values(p_challenger,p_opponent,auth.uid(),p_ends_at) returning id into v_id;
 insert into public.player_notifications(user_id,kind,title,body,payload)
 select cm.user_id,'tournament','Clan battle challenge','Your clan has a new battle challenge',jsonb_build_object('battle_id',v_id)
 from public.clan_members cm where cm.clan_id=p_opponent and cm.role in ('owner','officer');
 return jsonb_build_object('battle_id',v_id,'status','pending');
end $$;

create or replace function public.respond_clan_battle(p_battle_id uuid,p_accept boolean)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v public.clan_battles%rowtype;
begin
 select * into v from public.clan_battles where id=p_battle_id for update;
 if not found or v.status<>'pending' then raise exception 'Battle challenge not found'; end if;
 if not exists(select 1 from public.clan_members where clan_id=v.opponent_clan_id and user_id=auth.uid() and role in ('owner','officer')) then raise exception 'Opponent clan officer access required'; end if;
 update public.clan_battles set status=case when p_accept then 'active' else 'rejected' end,starts_at=clock_timestamp() where id=p_battle_id;
 return jsonb_build_object('status',case when p_accept then 'active' else 'rejected' end);
end $$;

create or replace function public.get_my_clan_battles()
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) from (
  select b.*,a.name challenger_name,o.name opponent_name
  from public.clan_battles b
  join public.clan_members cm on cm.clan_id in (b.challenger_clan_id,b.opponent_clan_id) and cm.user_id=auth.uid()
  join public.clans a on a.id=b.challenger_clan_id join public.clans o on o.id=b.opponent_clan_id
  group by b.id,a.name,o.name
 ) x
$$;

create or replace function public.ulp_apply_clan_battle_progress()
returns trigger language plpgsql security definer set search_path=''
as $$
declare b record; c record; v_points integer;
begin
 if new.status<>'completed' or old.status='completed' then return new; end if;
 for b in select * from public.clan_battles where status='active' and ends_at>clock_timestamp() loop
  select cm.clan_id,coalesce(sum(mp.score),0)::integer points into c
   from public.match_players mp join public.clan_members cm on cm.user_id=mp.user_id
   where mp.match_id=new.id and cm.clan_id in (b.challenger_clan_id,b.opponent_clan_id)
   group by cm.clan_id;
  if found then
   -- Each side is recorded independently, and only if both clans played in this verified match.
   if exists(select 1 from public.match_players mp join public.clan_members cm on cm.user_id=mp.user_id where mp.match_id=new.id and cm.clan_id=b.challenger_clan_id)
   and exists(select 1 from public.match_players mp join public.clan_members cm on cm.user_id=mp.user_id where mp.match_id=new.id and cm.clan_id=b.opponent_clan_id) then
    for c in select cm.clan_id,coalesce(sum(mp.score),0)::integer points
      from public.match_players mp join public.clan_members cm on cm.user_id=mp.user_id
      where mp.match_id=new.id and cm.clan_id in (b.challenger_clan_id,b.opponent_clan_id)
      group by cm.clan_id loop
      if c.points>0 then
       insert into public.clan_battle_contributions(battle_id,match_id,clan_id,points) values(b.id,new.id,c.clan_id,c.points) on conflict do nothing;
       if found then
        if c.clan_id=b.challenger_clan_id then update public.clan_battles set challenger_score=challenger_score+c.points where id=b.id;
        else update public.clan_battles set opponent_score=opponent_score+c.points where id=b.id; end if;
       end if;
      end if;
    end loop;
   end if;
  end if;
 end loop;
 update public.clan_battles set status='completed' where status='active' and ends_at<=clock_timestamp();
 return new;
end $$;
drop trigger if exists ulp_clan_battle_progress_after_match on public.matches;
create trigger ulp_clan_battle_progress_after_match after update of status on public.matches for each row execute function public.ulp_apply_clan_battle_progress();

create or replace function public.ulp_update_free_season_progress()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_season uuid; v record; v_xp integer;
begin
 if new.status<>'completed' or old.status='completed' then return new; end if;
 v_season:=public.ulp_current_ranked_season();
 for v in select user_id,score,lines_cleared from public.match_players where match_id=new.id loop
  v_xp:=greatest(10,least(1000,v.score+v.lines_cleared*5));
  insert into public.player_free_season_progress(season_id,user_id,xp)
  values(v_season,v.user_id,v_xp)
  on conflict(season_id,user_id) do update set xp=player_free_season_progress.xp+excluded.xp,updated_at=clock_timestamp();
 end loop;
 return new;
end $$;
drop trigger if exists ulp_free_pass_progress_after_match on public.matches;
create trigger ulp_free_pass_progress_after_match after update of status on public.matches for each row execute function public.ulp_update_free_season_progress();

create or replace function public.get_free_season_progress()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_season uuid; v jsonb;
begin
 v_season:=public.ulp_current_ranked_season();
 select to_jsonb(p) into v from public.player_free_season_progress p where p.season_id=v_season and p.user_id=auth.uid();
 return jsonb_build_object('season_id',v_season,'progress',coalesce(v,'{}'::jsonb));
end $$;

create or replace function public.claim_free_season_reward(p_tier integer)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_season uuid; v_xp integer; v_claimed integer[]; v_reward integer;
begin
 if p_tier not between 1 and 10 then raise exception 'Invalid free season tier'; end if;
 v_season:=public.ulp_current_ranked_season();
 select xp,claimed_tiers into v_xp,v_claimed from public.player_free_season_progress where season_id=v_season and user_id=auth.uid() for update;
 if not found or v_xp<p_tier*100 then raise exception 'More verified XP is required'; end if;
 if p_tier=any(v_claimed) then return jsonb_build_object('claimed',false,'already_claimed',true); end if;
 update public.player_free_season_progress set claimed_tiers=array_append(claimed_tiers,p_tier),updated_at=clock_timestamp() where season_id=v_season and user_id=auth.uid();
 v_reward:=p_tier*25;
 insert into public.player_feature_wallet(user_id,coins) values(auth.uid(),v_reward)
 on conflict(user_id) do update set coins=player_feature_wallet.coins+v_reward,updated_at=clock_timestamp();
 return jsonb_build_object('claimed',true,'tier',p_tier,'coins',v_reward);
end $$;

create or replace function public.get_my_trophies()
returns jsonb language sql stable security definer set search_path=''
as $$
 select coalesce(jsonb_agg(to_jsonb(t) order by unlocked_at),'[]'::jsonb) from public.player_trophies t where user_id=auth.uid()
$$;
create or replace function public.ulp_award_verified_trophies()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if new.verified_matches>=1 then insert into public.player_trophies(user_id,trophy_key) values(new.user_id,'first_match') on conflict do nothing; end if;
 if new.verified_wins>=10 then insert into public.player_trophies(user_id,trophy_key) values(new.user_id,'ten_wins') on conflict do nothing; end if;
 if new.total_lines>=50 then insert into public.player_trophies(user_id,trophy_key) values(new.user_id,'fifty_lines') on conflict do nothing; end if;
 if new.best_verified_score>=400 then insert into public.player_trophies(user_id,trophy_key) values(new.user_id,'score_400') on conflict do nothing; end if;
 return new;
end $$;
drop trigger if exists ulp_award_trophies_after_stats on public.player_statistics;
create trigger ulp_award_trophies_after_stats after insert or update on public.player_statistics for each row execute function public.ulp_award_verified_trophies();

revoke all on function public.create_clan_battle(uuid,uuid,timestamptz),public.respond_clan_battle(uuid,boolean),
 public.get_my_clan_battles(),public.get_free_season_progress(),public.claim_free_season_reward(integer),public.get_my_trophies(),
 public.ulp_apply_clan_battle_progress(),public.ulp_update_free_season_progress(),public.ulp_award_verified_trophies()
 from public,anon;
grant execute on function public.create_clan_battle(uuid,uuid,timestamptz),public.respond_clan_battle(uuid,boolean),
 public.get_my_clan_battles(),public.get_free_season_progress(),public.claim_free_season_reward(integer),public.get_my_trophies()
 to authenticated;

-- Phase 3: secure matchmaking queue, public player tags, and friend-service RPCs.
-- Apply to the dedicated Preview database first; do not run against Production before approval.
alter table public.player_profiles
  add column if not exists player_tag text;
update public.player_profiles
set player_tag = upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))
where player_tag is null;
alter table public.player_profiles
  alter column player_tag set default upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
  alter column player_tag set not null;
create unique index if not exists player_profiles_player_tag_key on public.player_profiles(player_tag);

create table if not exists public.matchmaking_queue (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Player' check(char_length(display_name) between 1 and 24),
  status text not null default 'waiting' check(status in ('waiting','matched')),
  match_id uuid references public.matches(id) on delete set null,
  player_id uuid references public.match_players(id) on delete set null,
  queued_at timestamptz not null default clock_timestamp(),
  matched_at timestamptz
);
alter table public.matchmaking_queue enable row level security;
drop policy if exists "players read own matchmaking ticket" on public.matchmaking_queue;
create policy "players read own matchmaking ticket" on public.matchmaking_queue
 for select to authenticated using((select auth.uid())=user_id);
revoke all on public.matchmaking_queue from anon, authenticated;
grant select on public.matchmaking_queue to authenticated;
create index if not exists matchmaking_queue_waiting_idx
 on public.matchmaking_queue(status,queued_at) where status='waiting';

create or replace function private.join_matchmaking(p_display_name text default 'Player')
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid(); v_name text:=left(btrim(coalesce(p_display_name,'Player')),24);
 v_waiter public.matchmaking_queue%rowtype; v_match uuid; v_me uuid; v_other uuid;
 v_now timestamptz:=clock_timestamp();
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if v_name='' then v_name:='Player'; end if;
 perform pg_advisory_xact_lock(hashtext('ulm_matchmaking_queue'));
 delete from public.matchmaking_queue where status='waiting' and queued_at < v_now-interval '90 seconds';
 select * into v_waiter from public.matchmaking_queue where user_id=v_user for update;
 if found and v_waiter.status='matched' and v_waiter.match_id is not null then
   if exists(select 1 from public.matches where id=v_waiter.match_id and status in ('waiting','running')) then
     return jsonb_build_object('status','matched','match_id',v_waiter.match_id,'player_id',v_waiter.player_id,'host',exists(select 1 from public.matches where id=v_waiter.match_id and created_by=v_user));
   end if;
   delete from public.matchmaking_queue where user_id=v_user;
 end if;
 select * into v_waiter from public.matchmaking_queue
 where status='waiting' and user_id<>v_user and queued_at>=v_now-interval '90 seconds'
 order by queued_at limit 1 for update skip locked;
 if not found then
   insert into public.matchmaking_queue(user_id,display_name,status,match_id,player_id,queued_at,matched_at)
   values(v_user,v_name,'waiting',null,null,v_now,null)
   on conflict(user_id) do update set display_name=excluded.display_name,status='waiting',match_id=null,player_id=null,queued_at=v_now,matched_at=null;
   return jsonb_build_object('status','waiting','queued_at',v_now);
 end if;
 insert into public.matches(created_by,max_players,status,duration_seconds)
 values(v_user,2,'waiting',180) returning id into v_match;
 insert into public.match_players(match_id,user_id,display_name)
 values(v_match,v_waiter.user_id,v_waiter.display_name) returning id into v_other;
 insert into public.match_players(match_id,user_id,display_name)
 values(v_match,v_user,v_name) returning id into v_me;
 insert into public.player_boards(match_id,match_player_id) values(v_match,v_other),(v_match,v_me);
 update public.matchmaking_queue set status='matched',match_id=v_match,player_id=v_other,matched_at=v_now where user_id=v_waiter.user_id;
 insert into public.matchmaking_queue(user_id,display_name,status,match_id,player_id,queued_at,matched_at)
 values(v_user,v_name,'matched',v_match,v_me,v_now,v_now)
 on conflict(user_id) do update set display_name=excluded.display_name,status='matched',match_id=v_match,player_id=v_me,matched_at=v_now;
 update public.matches set status='running',started_at=v_now,ends_at=v_now+interval '180 seconds' where id=v_match;
 update public.match_players set player_status='playing' where match_id=v_match;
 update public.player_boards pb
 set tray_state=(select jsonb_agg(x.shape) from (select shape from private.puzzle_shapes order by random() limit 3) x),
     turn_index=0,updated_at=v_now
 from public.match_players mp where mp.id=pb.match_player_id and mp.match_id=v_match;
 return jsonb_build_object('status','matched','match_id',v_match,'player_id',v_me,'host',true);
end $$;

create or replace function private.leave_matchmaking()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid();
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 delete from public.matchmaking_queue where user_id=v_user and status='waiting';
 return jsonb_build_object('status','cancelled');
end $$;

create or replace function private.get_matchmaking_status()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_q public.matchmaking_queue%rowtype;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select * into v_q from public.matchmaking_queue where user_id=v_user;
 if not found then return jsonb_build_object('status','idle'); end if;
 return jsonb_build_object('status',v_q.status,'match_id',v_q.match_id,'player_id',v_q.player_id,
   'host',case when v_q.match_id is null then false else exists(select 1 from public.matches where id=v_q.match_id and created_by=v_user) end);
end $$;

create or replace function private.get_my_player_tag()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_tag text;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 insert into public.player_profiles(user_id,display_name,avatar_emoji)
 values(v_user,'Player','🧩') on conflict(user_id) do nothing;
 select player_tag into v_tag from public.player_profiles where user_id=v_user;
 return jsonb_build_object('player_tag',v_tag);
end $$;

create or replace function private.search_players(p_query text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_q text:=upper(left(btrim(coalesce(p_query,'')),32));
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if length(v_q)<3 then raise exception 'Enter at least 3 characters'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('player_tag',p.player_tag,'display_name',p.display_name,'avatar_emoji',p.avatar_emoji))
 from (select player_tag,display_name,avatar_emoji from public.player_profiles
       where user_id<>v_user and (player_tag=v_q or display_name ilike '%'||left(btrim(p_query),24)||'%')
       order by case when player_tag=v_q then 0 else 1 end,display_name limit 10) p),'[]'::jsonb);
end $$;

create or replace function private.send_friend_request(p_player_tag text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_target uuid; v_id uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select user_id into v_target from public.player_profiles where player_tag=upper(btrim(p_player_tag));
 if v_target is null then raise exception 'Player ID not found'; end if;
 if v_target=v_user then raise exception 'You cannot add yourself'; end if;
 if exists(select 1 from public.player_friendships where
   least(requester_id,addressee_id)=least(v_user,v_target) and greatest(requester_id,addressee_id)=greatest(v_user,v_target)
   and status='blocked') then raise exception 'Friend request unavailable'; end if;
 if exists(select 1 from public.player_friendships where
   least(requester_id,addressee_id)=least(v_user,v_target) and greatest(requester_id,addressee_id)=greatest(v_user,v_target)
   and status='accepted') then raise exception 'Already friends'; end if;
 if exists(select 1 from public.player_friendships where requester_id=v_target and addressee_id=v_user and status='pending') then
   update public.player_friendships set status='accepted',updated_at=clock_timestamp()
   where requester_id=v_target and addressee_id=v_user and status='pending' returning id into v_id;
   return jsonb_build_object('status','accepted','friendship_id',v_id);
 end if;
 insert into public.player_friendships(requester_id,addressee_id,status)
 values(v_user,v_target,'pending') returning id into v_id;
 return jsonb_build_object('status','pending','friendship_id',v_id);
end $$;

create or replace function private.respond_friend_request(p_friendship_id uuid,p_action text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_status text;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_action not in ('accept','reject','block','unblock','remove') then raise exception 'Invalid action'; end if;
 if p_action='unblock' then
   delete from public.player_friendships where id=p_friendship_id and status='blocked' and (requester_id=v_user or addressee_id=v_user);
   if not found then raise exception 'Blocked player not found'; end if;
   return jsonb_build_object('status','unblocked');
 end if;
 if p_action='reject' or p_action='remove' then
   delete from public.player_friendships where id=p_friendship_id
    and (requester_id=v_user or addressee_id=v_user);
   if not found then raise exception 'Friend request not found'; end if;
   return jsonb_build_object('status','removed');
 end if;
 update public.player_friendships set status=case when p_action='accept' then 'accepted' else 'blocked' end,
   updated_at=clock_timestamp()
 where id=p_friendship_id and
   ((p_action='accept' and addressee_id=v_user and status='pending') or
    (p_action='block' and (requester_id=v_user or addressee_id=v_user)) or
    (p_action='unblock' and (requester_id=v_user or addressee_id=v_user) and status='blocked'))
 returning status into v_status;
 if v_status is null then raise exception 'Friend request not found or action not allowed'; end if;
 return jsonb_build_object('status',v_status);
end $$;

create or replace function private.list_my_friends()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid();
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('friendship_id',f.id,'status',f.status,
   'direction',case when f.requester_id=v_user then 'outgoing' else 'incoming' end,
   'player_tag',p.player_tag,'display_name',p.display_name,'avatar_emoji',p.avatar_emoji) order by f.updated_at desc)
 from public.player_friendships f
 join public.player_profiles p on p.user_id=case when f.requester_id=v_user then f.addressee_id else f.requester_id end
 where v_user in(f.requester_id,f.addressee_id)),'[]'::jsonb);
end $$;

create or replace function public.join_matchmaking(p_display_name text default 'Player')
returns jsonb language sql security definer set search_path='' as $$ select private.join_matchmaking(p_display_name); $$;
create or replace function public.leave_matchmaking()
returns jsonb language sql security definer set search_path='' as $$ select private.leave_matchmaking(); $$;
create or replace function public.get_matchmaking_status()
returns jsonb language sql security definer set search_path='' as $$ select private.get_matchmaking_status(); $$;
create or replace function public.get_my_player_tag()
returns jsonb language sql security definer set search_path='' as $$ select private.get_my_player_tag(); $$;
create or replace function public.search_players(p_query text)
returns jsonb language sql security definer set search_path='' as $$ select private.search_players(p_query); $$;
create or replace function public.send_friend_request(p_player_tag text)
returns jsonb language sql security definer set search_path='' as $$ select private.send_friend_request(p_player_tag); $$;
create or replace function public.respond_friend_request(p_friendship_id uuid,p_action text)
returns jsonb language sql security definer set search_path='' as $$ select private.respond_friend_request(p_friendship_id,p_action); $$;
create or replace function public.list_my_friends()
returns jsonb language sql security definer set search_path='' as $$ select private.list_my_friends(); $$;

revoke all on function private.join_matchmaking(text),private.leave_matchmaking(),private.get_matchmaking_status(),
 private.get_my_player_tag(),private.search_players(text),private.send_friend_request(text),
 private.respond_friend_request(uuid,text),private.list_my_friends() from public,anon,authenticated;
revoke all on function public.join_matchmaking(text),public.leave_matchmaking(),public.get_matchmaking_status(),
 public.get_my_player_tag(),public.search_players(text),public.send_friend_request(text),
 public.respond_friend_request(uuid,text),public.list_my_friends() from public,anon;
grant execute on function public.join_matchmaking(text),public.leave_matchmaking(),public.get_matchmaking_status(),
 public.get_my_player_tag(),public.search_players(text),public.send_friend_request(text),
 public.respond_friend_request(uuid,text),public.list_my_friends() to authenticated;

-- Broadcast authoritative board and match state changes to all participants.
do $$ begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='player_boards') then
   alter publication supabase_realtime add table public.player_boards;
 end if;
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='matches') then
   alter publication supabase_realtime add table public.matches;
 end if;
end $$;

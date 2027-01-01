-- ULM Puzzle Next-Generation Features: secure data foundations.
-- This migration is additive. Existing player progress, wallets and approved cover are untouched.
create table if not exists public.ranked_seasons (
 id uuid primary key default gen_random_uuid(),
 season_key text not null unique,
 title text not null,
 starts_at timestamptz not null,
 ends_at timestamptz not null,
 status text not null default 'scheduled' check(status in ('scheduled','active','finished')),
 created_at timestamptz not null default now(),
 check(ends_at>starts_at)
);
create table if not exists public.player_ranked_stats (
 season_id uuid not null references public.ranked_seasons(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 rating integer not null default 0 check(rating>=0),
 tier text not null default 'Bronze' check(tier in ('Bronze','Silver','Gold','Platinum','Diamond','Champion')),
 matches_played integer not null default 0 check(matches_played>=0),
 wins integer not null default 0 check(wins>=0 and wins<=matches_played),
 updated_at timestamptz not null default now(),
 primary key(season_id,user_id)
);
create table if not exists public.player_cosmetics (
 user_id uuid primary key references auth.users(id) on delete cascade,
 avatar_frame text not null default 'default',
 profile_banner text not null default 'nebula',
 name_color text not null default '#ffffff',
 player_title text not null default 'Rookie',
 unlocked_items jsonb not null default '[]'::jsonb,
 updated_at timestamptz not null default now()
);
create table if not exists public.daily_puzzles (
 puzzle_date date primary key,
 puzzle_seed bigint not null,
 difficulty text not null default 'normal' check(difficulty in ('easy','normal','hard')),
 reward_coins integer not null default 25 check(reward_coins between 0 and 1000),
 created_at timestamptz not null default now()
);
create table if not exists public.daily_puzzle_completions (
 puzzle_date date not null references public.daily_puzzles(puzzle_date) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 score integer not null default 0 check(score>=0),
 completed_at timestamptz not null default now(),
 reward_claimed boolean not null default false,
 primary key(puzzle_date,user_id)
);
create table if not exists public.player_notifications (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 kind text not null check(kind in ('friend_request','match_invite','tournament','reward','system')),
 title text not null,
 body text not null default '',
 payload jsonb not null default '{}'::jsonb,
 is_read boolean not null default false,
 created_at timestamptz not null default now()
);
create index if not exists player_notifications_user_created_idx on public.player_notifications(user_id,created_at desc);
create table if not exists public.player_statistics (
 user_id uuid primary key references auth.users(id) on delete cascade,
 verified_matches integer not null default 0 check(verified_matches>=0),
 verified_wins integer not null default 0 check(verified_wins>=0 and verified_wins<=verified_matches),
 total_lines bigint not null default 0 check(total_lines>=0),
 best_combo integer not null default 0 check(best_combo>=0),
 best_verified_score integer not null default 0 check(best_verified_score>=0),
 updated_at timestamptz not null default now()
);
create table if not exists public.clans (
 id uuid primary key default gen_random_uuid(),
 clan_tag text not null unique,
 name text not null check(char_length(name) between 3 and 24),
 description text not null default '',
 owner_id uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now()
);
create table if not exists public.clan_members (
 clan_id uuid not null references public.clans(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 role text not null default 'member' check(role in ('owner','officer','member')),
 joined_at timestamptz not null default now(),
 primary key(clan_id,user_id)
);
create index if not exists clan_members_user_idx on public.clan_members(user_id);
create table if not exists public.clan_invites (
 id uuid primary key default gen_random_uuid(),
 clan_id uuid not null references public.clans(id) on delete cascade,
 inviter_id uuid not null references auth.users(id) on delete cascade,
 invitee_id uuid not null references auth.users(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted','rejected','cancelled')),
 created_at timestamptz not null default now(),
 unique(clan_id,invitee_id)
);
create table if not exists public.guild_missions (
 id uuid primary key default gen_random_uuid(),
 clan_id uuid not null references public.clans(id) on delete cascade,
 title text not null,
 goal integer not null check(goal>0),
 progress integer not null default 0 check(progress>=0 and progress<=goal),
 reward_coins integer not null default 0 check(reward_coins between 0 and 5000),
 starts_at timestamptz not null default now(),
 ends_at timestamptz not null,
 status text not null default 'active' check(status in ('active','completed','expired')),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 check(ends_at>starts_at)
);
create table if not exists public.custom_game_rooms (
 id uuid primary key default gen_random_uuid(),
 room_code text not null unique,
 host_id uuid not null references auth.users(id) on delete cascade,
 title text not null default 'Private Room',
 password_hash text,
 max_players integer not null default 2 check(max_players between 2 and 8),
 status text not null default 'open' check(status in ('open','running','finished','closed')),
 match_id uuid references public.matches(id) on delete set null,
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '2 hours'
);
create table if not exists public.custom_room_members (
 room_id uuid not null references public.custom_game_rooms(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 joined_at timestamptz not null default now(),
 primary key(room_id,user_id)
);
create table if not exists public.private_tournaments (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 clan_id uuid references public.clans(id) on delete set null,
 title text not null check(char_length(title) between 3 and 48),
 invite_code text not null unique,
 max_players integer not null default 8 check(max_players between 2 and 64),
 starts_at timestamptz not null,
 ends_at timestamptz not null,
 status text not null default 'scheduled' check(status in ('scheduled','open','running','finished','cancelled')),
 created_at timestamptz not null default now(),
 check(ends_at>starts_at)
);
create table if not exists public.private_tournament_entries (
 tournament_id uuid not null references public.private_tournaments(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 score integer not null default 0 check(score>=0),
 joined_at timestamptz not null default now(),
 primary key(tournament_id,user_id)
);
create table if not exists public.match_spectators (
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 joined_at timestamptz not null default now(),
 primary key(match_id,user_id)
);
create table if not exists public.match_chat_messages (
 id bigint generated always as identity primary key,
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 message_kind text not null default 'quick' check(message_kind in ('quick','emoji')),
 message text not null check(char_length(message) between 1 and 48),
 created_at timestamptz not null default now()
);
create index if not exists match_chat_messages_match_idx on public.match_chat_messages(match_id,created_at);
create table if not exists public.match_replays (
 match_id uuid primary key references public.matches(id) on delete cascade,
 replay jsonb not null,
 move_count integer not null default 0 check(move_count>=0),
 created_at timestamptz not null default now()
);

-- Enable RLS on every user-facing feature table.
do $$ declare t text; begin
 foreach t in array array['ranked_seasons','player_ranked_stats','player_cosmetics','daily_puzzles','daily_puzzle_completions','player_notifications','player_statistics','clans','clan_members','clan_invites','guild_missions','custom_game_rooms','custom_room_members','private_tournaments','private_tournament_entries','match_spectators','match_chat_messages','match_replays']
 loop execute format('alter table public.%I enable row level security',t); end loop;
end $$;

-- Public read-only season, puzzle calendar and clan directory.
drop policy if exists ranked_seasons_read on public.ranked_seasons;
create policy ranked_seasons_read on public.ranked_seasons for select to authenticated using(true);
drop policy if exists daily_puzzles_read on public.daily_puzzles;
create policy daily_puzzles_read on public.daily_puzzles for select to authenticated using(true);
drop policy if exists clans_directory_read on public.clans;
create policy clans_directory_read on public.clans for select to authenticated using(true);
drop policy if exists ranked_stats_read on public.player_ranked_stats;
create policy ranked_stats_read on public.player_ranked_stats for select to authenticated using(true);

drop policy if exists cosmetics_self on public.player_cosmetics;
create policy cosmetics_self on public.player_cosmetics for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists daily_completion_self on public.daily_puzzle_completions;
create policy daily_completion_self on public.daily_puzzle_completions for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists notifications_self on public.player_notifications;
create policy notifications_self on public.player_notifications for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists notifications_update_self on public.player_notifications;
create policy notifications_update_self on public.player_notifications for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists statistics_read on public.player_statistics;
create policy statistics_read on public.player_statistics for select to authenticated using(true);

drop policy if exists clan_members_read on public.clan_members;
create policy clan_members_read on public.clan_members for select to authenticated using(true);
drop policy if exists clan_owner_create on public.clans;
create policy clan_owner_create on public.clans for insert to authenticated with check(owner_id=(select auth.uid()));
drop policy if exists clan_owner_update on public.clans;
create policy clan_owner_update on public.clans for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
drop policy if exists clan_self_join on public.clan_members;
create policy clan_self_join on public.clan_members for insert to authenticated with check(user_id=(select auth.uid()) and role='member' and exists(select 1 from public.clan_invites i where i.clan_id=clan_members.clan_id and i.invitee_id=(select auth.uid()) and i.status='accepted'));
drop policy if exists clan_self_leave on public.clan_members;
create policy clan_self_leave on public.clan_members for delete to authenticated using(user_id=(select auth.uid()) and role<>'owner');
drop policy if exists clan_invites_read on public.clan_invites;
create policy clan_invites_read on public.clan_invites for select to authenticated using(inviter_id=(select auth.uid()) or invitee_id=(select auth.uid()));
drop policy if exists clan_invites_create on public.clan_invites;
create policy clan_invites_create on public.clan_invites for insert to authenticated with check(inviter_id=(select auth.uid()) and exists(select 1 from public.clan_members m where m.clan_id=clan_invites.clan_id and m.user_id=(select auth.uid()) and m.role in ('owner','officer')));
drop policy if exists clan_invites_respond on public.clan_invites;
create policy clan_invites_respond on public.clan_invites for update to authenticated using(invitee_id=(select auth.uid()) and status='pending') with check(invitee_id=(select auth.uid()) and status in ('accepted','rejected'));
drop policy if exists guild_missions_read on public.guild_missions;
create policy guild_missions_read on public.guild_missions for select to authenticated using(exists(select 1 from public.clan_members m where m.clan_id=guild_missions.clan_id and m.user_id=(select auth.uid())));
drop policy if exists guild_missions_create on public.guild_missions;
create policy guild_missions_create on public.guild_missions for insert to authenticated with check(created_by=(select auth.uid()) and exists(select 1 from public.clan_members m where m.clan_id=guild_missions.clan_id and m.user_id=(select auth.uid()) and m.role in ('owner','officer')));

drop policy if exists rooms_read on public.custom_game_rooms;
create policy rooms_read on public.custom_game_rooms for select to authenticated using(status='open' or host_id=(select auth.uid()));
drop policy if exists rooms_create on public.custom_game_rooms;
create policy rooms_create on public.custom_game_rooms for insert to authenticated with check(host_id=(select auth.uid()));
drop policy if exists rooms_host_update on public.custom_game_rooms;
create policy rooms_host_update on public.custom_game_rooms for update to authenticated using(host_id=(select auth.uid())) with check(host_id=(select auth.uid()));
drop policy if exists room_members_read on public.custom_room_members;
create policy room_members_read on public.custom_room_members for select to authenticated using(exists(select 1 from public.custom_game_rooms r where r.id=room_id and (r.status='open' or r.host_id=(select auth.uid()))) or user_id=(select auth.uid()));
drop policy if exists room_members_join on public.custom_room_members;
create policy room_members_join on public.custom_room_members for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.custom_game_rooms r where r.id=room_id and r.status='open' and r.expires_at>now()));
drop policy if exists room_members_leave on public.custom_room_members;
create policy room_members_leave on public.custom_room_members for delete to authenticated using(user_id=(select auth.uid()));

create or replace function public.ulp_is_private_tournament_member(p_tournament_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from public.private_tournament_entries e where e.tournament_id=p_tournament_id and e.user_id=auth.uid()) or exists(select 1 from public.private_tournaments t where t.id=p_tournament_id and t.owner_id=auth.uid()) $$;
create or replace function public.ulp_is_private_tournament_owner(p_tournament_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from public.private_tournaments t where t.id=p_tournament_id and t.owner_id=auth.uid()) $$;
drop policy if exists private_tournaments_read on public.private_tournaments;
create policy private_tournaments_read on public.private_tournaments for select to authenticated using(owner_id=(select auth.uid()) or public.ulp_is_private_tournament_member(id));
drop policy if exists private_tournaments_create on public.private_tournaments;
create policy private_tournaments_create on public.private_tournaments for insert to authenticated with check(owner_id=(select auth.uid()));
drop policy if exists private_tournaments_update on public.private_tournaments;
create policy private_tournaments_update on public.private_tournaments for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
drop policy if exists private_entries_read on public.private_tournament_entries;
create policy private_entries_read on public.private_tournament_entries for select to authenticated using(user_id=(select auth.uid()) or public.ulp_is_private_tournament_owner(tournament_id));
drop policy if exists private_entries_join on public.private_tournament_entries;
create policy private_entries_join on public.private_tournament_entries for insert to authenticated with check(user_id=(select auth.uid()));

drop policy if exists spectators_read on public.match_spectators;
create policy spectators_read on public.match_spectators for select to authenticated using(user_id=(select auth.uid()) or exists(select 1 from public.match_players p where p.match_id=match_spectators.match_id and p.user_id=(select auth.uid())));
drop policy if exists spectators_join on public.match_spectators;
create policy spectators_join on public.match_spectators for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.matches m where m.id=match_id and m.status='running'));
drop policy if exists spectators_leave on public.match_spectators;
create policy spectators_leave on public.match_spectators for delete to authenticated using(user_id=(select auth.uid()));
drop policy if exists match_chat_read on public.match_chat_messages;
create policy match_chat_read on public.match_chat_messages for select to authenticated using(exists(select 1 from public.match_players p where p.match_id=match_chat_messages.match_id and p.user_id=(select auth.uid())) or exists(select 1 from public.match_spectators s where s.match_id=match_chat_messages.match_id and s.user_id=(select auth.uid())));
drop policy if exists match_chat_insert on public.match_chat_messages;
create policy match_chat_insert on public.match_chat_messages for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.match_players p where p.match_id=match_chat_messages.match_id and p.user_id=(select auth.uid())));
drop policy if exists replay_participant_read on public.match_replays;
create policy replay_participant_read on public.match_replays for select to authenticated using(exists(select 1 from public.match_players p where p.match_id=match_replays.match_id and p.user_id=(select auth.uid())) or exists(select 1 from public.match_spectators s where s.match_id=match_replays.match_id and s.user_id=(select auth.uid())));

-- Ranked ratings, verified statistics, puzzle completion rewards, tournament scores and replay payloads are server-owned.
revoke insert,update,delete on public.player_ranked_stats,public.player_statistics,public.daily_puzzle_completions,public.private_tournament_entries from anon,authenticated;

-- Automatically add a clan creator as its owner; clients cannot assign owner membership.
create or replace function public.ulp_add_clan_owner()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 insert into public.clan_members(clan_id,user_id,role) values(new.id,new.owner_id,'owner')
 on conflict(clan_id,user_id) do nothing;
 return new;
end $$;
drop trigger if exists ulp_clan_owner_membership on public.clans;
create trigger ulp_clan_owner_membership after insert on public.clans
for each row execute function public.ulp_add_clan_owner();

-- No client may forge a replay, season definition, daily puzzle seed, or server-issued notification.
revoke insert,update,delete on public.ranked_seasons,public.daily_puzzles from anon,authenticated;
revoke insert,update,delete on public.match_replays from anon,authenticated;
revoke insert,update,delete on public.player_notifications from anon,authenticated;

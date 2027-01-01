create role anon nologin;
create role authenticated nologin;
create schema auth;
create schema private;
create schema extensions;
create extension if not exists pgcrypto with schema extensions;
create table auth.users(id uuid primary key default gen_random_uuid());
create or replace function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
create table public.matches(
 id uuid primary key default gen_random_uuid(),
 created_by uuid not null references auth.users(id),
 status text not null default 'waiting',
 duration_seconds integer not null default 180,
 max_players integer not null default 2,
 started_at timestamptz,ends_at timestamptz,completed_at timestamptz,
 winner_player_id uuid,created_at timestamptz not null default now()
);
create table public.match_players(
 id uuid primary key default gen_random_uuid(),
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 display_name text not null default 'Player',
 score integer not null default 0,
 lines_cleared integer not null default 0,
 moves_count integer not null default 0,
 player_status text not null default 'joined',
 joined_at timestamptz not null default now(),
 finished_at timestamptz
);
alter table public.matches add constraint matches_winner_player_fk foreign key(winner_player_id) references public.match_players(id);
create table public.player_boards(
 id uuid primary key default gen_random_uuid(),
 match_id uuid not null references public.matches(id) on delete cascade,
 match_player_id uuid not null references public.match_players(id) on delete cascade,
 board_state jsonb not null default '[]'::jsonb,
 tray_state jsonb not null default '[]'::jsonb,
 revision integer not null default 0,
 turn_index integer not null default 0,
 updated_at timestamptz not null default now()
);
create table public.match_moves(
 id uuid primary key default gen_random_uuid(),
 match_id uuid not null references public.matches(id) on delete cascade,
 match_player_id uuid not null references public.match_players(id) on delete cascade,
 client_move_id uuid not null,
 shape jsonb not null,
 row_index integer not null,
 col_index integer not null,
 score_delta integer not null default 0,
 lines_cleared integer not null default 0,
 board_revision integer not null default 0,
 created_at timestamptz not null default now()
);
create table public.player_profiles(
 user_id uuid primary key references auth.users(id),
 display_name text not null default 'Player',
 avatar_emoji text not null default '🧩',
 player_tag text not null default 'TEST0001'
);
create schema if not exists private;
create table private.puzzle_shapes(shape jsonb primary key);
insert into private.puzzle_shapes(shape) values ('[[0,0]]'),('[[0,0],[0,1]]'),('[[0,0],[1,0]]') on conflict do nothing;
create or replace function private.is_match_participant(p_match_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from public.match_players where match_id=p_match_id and user_id=auth.uid()) $$;
create or replace function private.create_match(p_display_name text default 'Player',p_max_players integer default 2)
returns jsonb language sql security definer set search_path=''
as $$ select jsonb_build_object('match_id',gen_random_uuid(),'player_id',gen_random_uuid(),'status','waiting') $$;
create or replace function public.create_match(p_display_name text default 'Player',p_max_players integer default 2)
returns jsonb language sql set search_path=''
as $$ select private.create_match(p_display_name,p_max_players) $$;
create or replace function private.join_match(p_match_id uuid,p_display_name text default 'Player')
returns jsonb language sql security definer set search_path=''
as $$ select jsonb_build_object('match_id',p_match_id,'status','joined') $$;
create or replace function public.join_match(p_match_id uuid,p_display_name text default 'Player')
returns jsonb language sql set search_path=''
as $$ select private.join_match(p_match_id,p_display_name) $$;
create or replace function private.start_match(p_match_id uuid)
returns jsonb language sql security definer set search_path=''
as $$ select jsonb_build_object('match_id',p_match_id,'status','running') $$;
create or replace function public.start_match(p_match_id uuid)
returns jsonb language sql set search_path=''
as $$ select private.start_match(p_match_id) $$;
create publication supabase_realtime;

-- ULM PUZZLE cloud save and social foundation.
-- Staged for Preview review only; not applied to the Production database.
create table if not exists public.player_cloud_saves (
 user_id uuid primary key references auth.users(id) on delete cascade,
 save_version integer not null default 1 check(save_version>0),
 payload jsonb not null default '{}'::jsonb check(jsonb_typeof(payload)='object'),
 updated_at timestamptz not null default now()
);
alter table public.player_cloud_saves enable row level security;
drop policy if exists "players read own cloud save" on public.player_cloud_saves;
create policy "players read own cloud save" on public.player_cloud_saves for select to authenticated using((select auth.uid())=user_id);
drop policy if exists "players insert own cloud save" on public.player_cloud_saves;
create policy "players insert own cloud save" on public.player_cloud_saves for insert to authenticated with check((select auth.uid())=user_id);
drop policy if exists "players update own cloud save" on public.player_cloud_saves;
create policy "players update own cloud save" on public.player_cloud_saves for update to authenticated using((select auth.uid())=user_id) with check((select auth.uid())=user_id);
grant select,insert,update on public.player_cloud_saves to authenticated;

create table if not exists public.player_friendships (
 id uuid primary key default gen_random_uuid(),
 requester_id uuid not null references auth.users(id) on delete cascade,
 addressee_id uuid not null references auth.users(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted','blocked')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint player_friendships_not_self check(requester_id<>addressee_id),
 constraint player_friendships_unique_pair unique(requester_id,addressee_id)
);
alter table public.player_friendships enable row level security;
drop policy if exists "players view their friendship rows" on public.player_friendships;
create policy "players view their friendship rows" on public.player_friendships for select to authenticated using((select auth.uid()) in(requester_id,addressee_id));
drop policy if exists "players send friend requests" on public.player_friendships;
create policy "players send friend requests" on public.player_friendships for insert to authenticated with check((select auth.uid())=requester_id and status='pending');
drop policy if exists "recipient accepts friend requests" on public.player_friendships;
create policy "recipient accepts friend requests" on public.player_friendships for update to authenticated using((select auth.uid())=addressee_id and status='pending') with check((select auth.uid())=addressee_id and status in('accepted','blocked'));
grant select,insert on public.player_friendships to authenticated;
grant update(status) on public.player_friendships to authenticated;
create index if not exists player_friendships_requester_idx on public.player_friendships(requester_id);
create index if not exists player_friendships_addressee_idx on public.player_friendships(addressee_id);

-- Next Gen security tuning: keep spectator access without duplicate permissive policies.
drop policy if exists spectator_read_matches on public.matches;
drop policy if exists "participants can read their matches" on public.matches;
create policy "participants can read their matches" on public.matches
 for select to authenticated using(
  private.is_match_participant(id) or exists(
   select 1 from public.match_spectators s where s.match_id=matches.id and s.user_id=(select auth.uid())
  )
 );

drop policy if exists spectator_read_match_players on public.match_players;
drop policy if exists "players can read match scoreboard" on public.match_players;
create policy "players can read match scoreboard" on public.match_players
 for select to authenticated using(
  private.is_match_participant(match_id) or exists(
   select 1 from public.match_spectators s where s.match_id=match_players.match_id and s.user_id=(select auth.uid())
  )
 );

drop policy if exists spectator_read_boards on public.player_boards;
drop policy if exists "players can read only their own board" on public.player_boards;
create policy "players can read only their own board" on public.player_boards
 for select to authenticated using(
  exists(select 1 from public.match_players p where p.id=player_boards.match_player_id and p.user_id=(select auth.uid()))
  or exists(select 1 from public.match_spectators s where s.match_id=player_boards.match_id and s.user_id=(select auth.uid()))
 );

drop policy if exists spectator_read_moves on public.match_moves;
drop policy if exists "players can read only their own move history" on public.match_moves;
create policy "players can read only their own move history" on public.match_moves
 for select to authenticated using(
  exists(select 1 from public.match_players p where p.id=match_moves.match_player_id and p.user_id=(select auth.uid()))
  or exists(select 1 from public.match_spectators s where s.match_id=match_moves.match_id and s.user_id=(select auth.uid()))
 );

-- Trigger-only helper cannot be called through PostgREST.
revoke all on function public.ulp_add_clan_owner() from public,anon,authenticated;
-- RLS helpers are available to signed-in players only; anonymous/unauthenticated roles cannot call them.
revoke all on function public.ulp_is_private_tournament_member(uuid),public.ulp_is_private_tournament_owner(uuid) from public,anon;
grant execute on function public.ulp_is_private_tournament_member(uuid),public.ulp_is_private_tournament_owner(uuid) to authenticated;

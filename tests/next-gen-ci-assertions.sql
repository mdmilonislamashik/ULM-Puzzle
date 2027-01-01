do $$
declare v_count integer;
begin
 if to_regprocedure('public.create_ranked_match(text)') is null
  or to_regprocedure('public.create_clan(text,text,text)') is null
  or to_regprocedure('public.create_custom_room(text,text,text,integer)') is null
  or to_regprocedure('public.send_match_chat(uuid,text,text)') is null
  or to_regprocedure('public.claim_daily_login()') is null
  or to_regprocedure('public.get_match_replay(uuid)') is null
  or to_regprocedure('public.get_daily_login_calendar()') is null then
  raise exception 'One or more required Next Gen RPCs are missing';
 end if;
 select count(*) into v_count from pg_trigger where not tgisinternal and tgname like 'ulp_%';
 if v_count<8 then raise exception 'Expected at least 8 ULM automation triggers; found %',v_count; end if;
 if has_function_privilege('anon','public.ulp_add_clan_owner()','execute')
  or has_function_privilege('anon','public.ulp_is_private_tournament_member(uuid)','execute')
  or has_function_privilege('anon','public.ulp_is_clan_member(uuid)','execute') then
  raise exception 'Anonymous role can execute a privileged helper';
 end if;
 if not has_function_privilege('authenticated','public.ulp_is_private_tournament_member(uuid)','execute')
  or not has_function_privilege('authenticated','public.ulp_is_clan_member(uuid)','execute') then
  raise exception 'Authenticated RLS helper grant is missing';
 end if;
 select count(*) into v_count from (
  select tablename from pg_policies
  where schemaname='public' and tablename in ('matches','match_players','player_boards','match_moves') and cmd='SELECT'
  group by tablename having count(*)=1
 ) q;
 if v_count<>4 then raise exception 'Spectator RLS policies are not consolidated'; end if;
 if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname in ('clan_battles','clan_battle_contributions','player_free_season_progress','player_trophies')
  and not c.relrowsecurity) then raise exception 'RLS is disabled on a Next Gen table'; end if;
 raise notice 'Next Gen migration assertions passed.';
end $$;

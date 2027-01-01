insert into auth.users(id) values
 ('11111111-1111-4111-8111-111111111111'),
 ('22222222-2222-4222-8222-222222222222'),
 ('33333333-3333-4333-8333-333333333333'),
 ('44444444-4444-4444-8444-444444444444')
 on conflict do nothing;

do $$
declare
 u1 constant uuid:='11111111-1111-4111-8111-111111111111';
 u2 constant uuid:='22222222-2222-4222-8222-222222222222';
 u3 constant uuid:='33333333-3333-4333-8333-333333333333';
 u4 constant uuid:='44444444-4444-4444-8444-444444444444';
 c1 uuid;c2 uuid;invite_id uuid;mission_id uuid;battle_id uuid;
 room jsonb;tournament jsonb;daily jsonb;ranked jsonb;
 mid uuid;pid1 uuid;pid2 uuid;rep jsonb;wallet jsonb;
begin
 perform set_config('request.jwt.claim.sub',u1::text,false);
 c1:=(public.create_clan('ULM1','ULM Alpha','Test clan one')->>'clan_id')::uuid;
 mission_id:=(public.create_guild_mission(c1,'Clear verified lines',1,75,clock_timestamp()+interval '1 day')->>'mission_id')::uuid;
 perform public.save_player_cosmetics('gold','ocean','#22aaff','Block Master');
 perform public.save_game_settings('{"language":"bn","sound":true,"music":false}'::jsonb);
 if public.get_my_cosmetics()->>'avatar_frame'<>'gold' then raise exception 'Cosmetics save failed'; end if;
 if public.get_my_game_settings()->>'language'<>'bn' then raise exception 'Settings save failed'; end if;

 -- Clan invitation and acceptance.
 invite_id:=(public.invite_clan_member(c1,u2)->>'invite_id')::uuid;
 perform set_config('request.jwt.claim.sub',u2::text,false);
 if (public.respond_clan_invite(invite_id,true)->>'accepted')::boolean is not true then raise exception 'Clan invite acceptance failed'; end if;

 -- Custom room password and capacity flow.
 perform set_config('request.jwt.claim.sub',u1::text,false);
 room:=public.create_custom_room('Alpha','Smoke Test Room','pass123',2);
 mid:=(room->>'match_id')::uuid;
 perform set_config('request.jwt.claim.sub',u2::text,false);
 perform public.join_custom_room(room->>'room_code','pass123','Beta');
 perform set_config('request.jwt.claim.sub',u1::text,false);
 perform public.start_match(mid);
 pid1:=(select id from public.match_players where match_id=mid and user_id=u1);
 pid2:=(select id from public.match_players where match_id=mid and user_id=u2);
 perform set_config('request.jwt.claim.sub',u4::text,false);
 perform public.join_match_spectator(mid);
 perform set_config('request.jwt.claim.sub',u1::text,false);
 perform public.send_match_chat(mid,'quick','Good game!');
 if jsonb_array_length(public.get_match_chat(mid,0))<1 then raise exception 'Quick chat read failed'; end if;
 insert into public.match_moves(match_id,match_player_id,client_move_id,shape,row_index,col_index,score_delta,lines_cleared,board_revision)
 values(mid,pid1,gen_random_uuid(),'[[0,0]]',0,0,120,1,1),(mid,pid2,gen_random_uuid(),'[[0,0]]',1,1,80,1,1);
 update public.match_players set score=120,lines_cleared=1,moves_count=1 where id=pid1;
 update public.match_players set score=80,lines_cleared=1,moves_count=1 where id=pid2;
 update public.matches set status='completed',completed_at=clock_timestamp(),winner_player_id=pid1 where id=mid;
 if not exists(select 1 from public.match_replays where match_id=mid and move_count=2) then raise exception 'Replay capture failed'; end if;
 if (public.get_match_replay(mid)->>'move_count')::integer<>2 then raise exception 'Replay RPC failed'; end if;
 if (public.claim_guild_mission_reward(mission_id)->>'claimed')::boolean is not true then raise exception 'Guild mission reward failed'; end if;
 if (public.claim_free_season_reward(1)->>'claimed')::boolean is not true then raise exception 'Free season claim failed'; end if;
 if jsonb_array_length(public.get_my_trophies())<1 then raise exception 'Trophy unlock failed'; end if;
 if jsonb_array_length(public.get_global_player_statistics(20))<1 then raise exception 'Global stats failed'; end if;

 -- Ranked match: verified completion must update both players' ratings once.
 ranked:=public.create_ranked_match('Alpha');
 mid:=(ranked->>'match_id')::uuid;
 perform set_config('request.jwt.claim.sub',u2::text,false);
 perform public.join_match(mid,'Beta');
 perform set_config('request.jwt.claim.sub',u1::text,false);
 perform public.start_match(mid);
 pid1:=(select id from public.match_players where match_id=mid and user_id=u1);
 pid2:=(select id from public.match_players where match_id=mid and user_id=u2);
 update public.match_players set score=250 where id=pid1;
 update public.match_players set score=100 where id=pid2;
 update public.matches set status='completed',completed_at=clock_timestamp(),winner_player_id=pid1 where id=mid;
 if (public.get_ranked_profile()->'stats'->>'rating')::integer<>25 then raise exception 'Ranked rating failed'; end if;
 if jsonb_array_length(public.get_ranked_leaderboard(20))<1 then raise exception 'Ranked leaderboard failed'; end if;

 -- Private tournament: invite code, membership and verified match score.
 tournament:=public.create_private_tournament('Alpha Cup',4,clock_timestamp()+interval '1 second',clock_timestamp()+interval '1 day',null);
 perform set_config('request.jwt.claim.sub',u2::text,false);
 perform public.join_private_tournament(tournament->>'invite_code');
 perform set_config('request.jwt.claim.sub',u1::text,false);
 update public.private_tournaments set starts_at=clock_timestamp()-interval '1 minute' where id=(tournament->>'tournament_id')::uuid;
 ranked:=public.create_private_tournament_match((tournament->>'tournament_id')::uuid,'Alpha');
 mid:=(ranked->>'match_id')::uuid;
 perform set_config('request.jwt.claim.sub',u2::text,false);
 perform public.join_match(mid,'Beta');
 perform set_config('request.jwt.claim.sub',u1::text,false);
 perform public.start_match(mid);
 pid1:=(select id from public.match_players where match_id=mid and user_id=u1);
 pid2:=(select id from public.match_players where match_id=mid and user_id=u2);
 update public.match_players set score=300 where id=pid1;
 update public.match_players set score=200 where id=pid2;
 update public.matches set status='completed',completed_at=clock_timestamp(),winner_player_id=pid1 where id=mid;
 if jsonb_array_length(public.get_private_tournament_leaderboard((tournament->>'tournament_id')::uuid))<>2 then raise exception 'Private tournament leaderboard failed'; end if;

 -- Server-seeded daily puzzle and verified completion reward.
 daily:=public.create_daily_match('Alpha');
 mid:=(daily->>'match_id')::uuid;
 perform set_config('request.jwt.claim.sub',u2::text,false);
 perform public.join_match(mid,'Beta');
 perform set_config('request.jwt.claim.sub',u1::text,false);
 perform public.start_match(mid);
 if (select pb.tray_state from public.player_boards pb join public.match_players mp on mp.id=pb.match_player_id where mp.match_id=mid and mp.user_id=u1)
 <> (select pb.tray_state from public.player_boards pb join public.match_players mp on mp.id=pb.match_player_id where mp.match_id=mid and mp.user_id=u2) then raise exception 'Daily puzzle seed is not deterministic'; end if;
 pid1:=(select id from public.match_players where match_id=mid and user_id=u1);
 update public.match_players set score=180 where id=pid1;
 update public.matches set status='completed',completed_at=clock_timestamp(),winner_player_id=pid1 where id=mid;
 if (public.claim_daily_puzzle(mid)->>'claimed')::boolean is not true then raise exception 'Daily puzzle claim failed'; end if;

 -- Daily login reward is one claim per Dhaka calendar day.
 wallet:=public.claim_daily_login();
 if (wallet->>'claimed')::boolean is not true then raise exception 'Daily login claim failed'; end if;
 if (public.get_my_feature_wallet()->>'coins')::bigint<10 then raise exception 'Wallet reward missing'; end if;
 if jsonb_array_length(public.get_daily_login_calendar())<>30 then raise exception '30-day login calendar failed'; end if;
 perform set_config('request.jwt.claim.sub',u4::text,false);
 insert into public.player_feature_wallet(user_id,coins,login_streak,last_login_date)
 values(u4,0,30,(clock_timestamp() at time zone 'Asia/Dhaka')::date-1)
 on conflict(user_id) do update set login_streak=30,last_login_date=(clock_timestamp() at time zone 'Asia/Dhaka')::date-1;
 wallet:=public.claim_daily_login();
 if (wallet->>'streak')::integer<>1 then raise exception '30-day login cycle did not reset'; end if;
 if jsonb_array_length(public.get_daily_login_calendar())<>30 then raise exception 'User login calendar missing'; end if;


 -- Clan battle requires verified match participation by both rival clans.
 perform set_config('request.jwt.claim.sub',u3::text,false);
 c2:=(public.create_clan('ULM2','ULM Beta','Test clan two')->>'clan_id')::uuid;
 perform set_config('request.jwt.claim.sub',u1::text,false);
 battle_id:=(public.create_clan_battle(c1,c2,clock_timestamp()+interval '1 day')->>'battle_id')::uuid;
 perform set_config('request.jwt.claim.sub',u3::text,false);
 perform public.respond_clan_battle(battle_id,true);
 perform set_config('request.jwt.claim.sub',u1::text,false);
 ranked:=public.create_match('Alpha',2);
 mid:=(ranked->>'match_id')::uuid;
 perform set_config('request.jwt.claim.sub',u3::text,false);
 perform public.join_match(mid,'Gamma');
 perform set_config('request.jwt.claim.sub',u1::text,false);
 perform public.start_match(mid);
 pid1:=(select id from public.match_players where match_id=mid and user_id=u1);
 pid2:=(select id from public.match_players where match_id=mid and user_id=u3);
 update public.match_players set score=200 where id=pid1;
 update public.match_players set score=150 where id=pid2;
 update public.matches set status='completed',completed_at=clock_timestamp(),winner_player_id=pid1 where id=mid;
 if not exists(select 1 from public.clan_battles where id=battle_id and challenger_score>0 and opponent_score>0) then raise exception 'Clan battle scoring failed'; end if;
 if jsonb_array_length(public.get_my_clan_battles())<1 then raise exception 'Clan battle list failed'; end if;
 perform set_config('request.jwt.claim.sub',u3::text,false);
 if jsonb_array_length(public.get_my_notifications(20))<1 then raise exception 'Cloud notifications failed'; end if;
 perform public.mark_notifications_read(null);
 raise notice 'Next Gen RPC smoke tests passed.';
end $$;

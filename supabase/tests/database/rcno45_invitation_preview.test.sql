-- RCNO-45 参加する前に招待の内容を確認する
-- 定量目標: 有効な招待ならグループ名・人数・先に参加した最大6人の表示名・所属済みかを返し、
-- 期限切れは RC004、取り消し・存在しない・空・長すぎるトークンは RC003。所属は1件も増えない。
begin;
select plan(24);

-- 8人のグループ（members が6人で切れることを見る）と、まだ所属していない人
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000045a1', 'p1-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a2', 'p2-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a3', 'p3-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a4', 'p4-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a5', 'p5-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a6', 'p6-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a7', 'p7-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045a8', 'p8-pv@example.com'),
  ('00000000-0000-0000-0000-0000000045b1', 'joiner-pv@example.com');
update public.profiles p
   set display_name = '参加者' || right(p.id::text, 1)
 where p.id::text like '00000000-0000-0000-0000-0000000045a_';

insert into public.groups (id, name, created_by, create_request_id) values
  ('45000000-0000-0000-0000-000000000001', '確認班', '00000000-0000-0000-0000-0000000045a1', gen_random_uuid());
-- 参加の順番は p1 → p8。p8 を一番古くしないよう、あえて逆順に入れる
insert into public.group_members (group_id, user_id, role, joined_at)
select '45000000-0000-0000-0000-000000000001',
       ('00000000-0000-0000-0000-0000000045a' || n)::uuid,
       case when n = 1 then 'owner' else 'member' end,
       timestamptz '2026-11-01 00:00:00+00' + make_interval(hours => n)
from generate_series(8, 1, -1) n;

-- 招待（トークンは検証用の固定値。DBにはハッシュだけを入れる）
-- 期限切れの招待も作れるよう、作成日時は1時間前にする
insert into public.invitations (group_id, token_hash, created_by, created_at, expires_at, expires_in, revoked_at) values
  ('45000000-0000-0000-0000-000000000001', extensions.digest('pv-valid', 'sha256'),
   '00000000-0000-0000-0000-0000000045a1', now() - interval '1 hour', now() + interval '1 day', '1d', null),
  ('45000000-0000-0000-0000-000000000001', extensions.digest('pv-never', 'sha256'),
   '00000000-0000-0000-0000-0000000045a1', now() - interval '1 hour', null, 'never', null),
  ('45000000-0000-0000-0000-000000000001', extensions.digest('pv-expired', 'sha256'),
   '00000000-0000-0000-0000-0000000045a1', now() - interval '1 hour', now() - interval '1 minute', '30m', null),
  ('45000000-0000-0000-0000-000000000001', extensions.digest('pv-expires-now', 'sha256'),
   '00000000-0000-0000-0000-0000000045a1', now() - interval '1 hour', now(), '30m', null),
  ('45000000-0000-0000-0000-000000000001', extensions.digest('pv-revoked', 'sha256'),
   '00000000-0000-0000-0000-0000000045a1', now() - interval '1 hour', now() + interval '1 day', '1d', now());

create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
$$;

create temp table membership_before as
  select count(*) as n from public.group_members;
create temp table valid_expiry as
  select date_trunc('second', i.expires_at) as expires_at
  from public.invitations i where i.token_hash = extensions.digest('pv-valid', 'sha256');
create temp table pv (who text primary key, r jsonb);
grant select on membership_before, valid_expiry to authenticated;
grant select, insert on pv to authenticated;

set local role authenticated;

-- ===== 有効な招待（まだ所属していない人） =====
select pg_temp.act_as('00000000-0000-0000-0000-0000000045b1');
insert into pv select 'valid', public.ruuuto_preview_invitation('pv-valid')::jsonb;

select is((select r ->> 'group_id' from pv where who = 'valid'), '45000000-0000-0000-0000-000000000001',
  'グループIDを返す');
select is((select r ->> 'name' from pv where who = 'valid'), '確認班', 'グループ名を返す');
select is((select (r ->> 'member_count')::int from pv where who = 'valid'), 8, '人数は全員の数');
select is((select r -> 'already_member' from pv where who = 'valid'), 'false'::jsonb,
  '所属していなければ already_member は false');
select is(
  (select (r ->> 'expires_at')::timestamptz from pv where who = 'valid'),
  (select expires_at from valid_expiry),
  '有効期限を返す');
select ok((select r ->> 'expires_at' ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$' from pv where who = 'valid'),
  '有効期限は UTC の ISO 8601');

-- members
select is((select jsonb_array_length(r -> 'members') from pv where who = 'valid'), 6, 'members は6人まで');
select is(
  (select array_agg(e ->> 'display_name' order by o) from pv, jsonb_array_elements(r -> 'members') with ordinality as t(e, o)
    where who = 'valid'),
  array['参加者1', '参加者2', '参加者3', '参加者4', '参加者5', '参加者6'],
  'members は参加の古い順');

-- 返す項目はこれだけ（メールやユーザーIDを出さない）
select is(
  (select array_agg(k order by k) from pv, jsonb_object_keys(r) k where who = 'valid'),
  array['already_member', 'expires_at', 'group_id', 'member_count', 'members', 'name'],
  '返す項目は決めたものだけ');
select ok(
  (select bool_and((select array_agg(k) from jsonb_object_keys(e) k) = array['display_name'])
     from pv, jsonb_array_elements(r -> 'members') e where who = 'valid'),
  'members の各人は display_name だけ');
select ok((select r::text not like '%@example.com%' and r::text not like '%0000000045a%' from pv where who = 'valid'),
  'メールアドレスとメンバーのユーザーIDは含まない');

-- 無期限の招待
select is(public.ruuuto_preview_invitation('pv-never')::jsonb -> 'expires_at', 'null'::jsonb,
  '無期限の招待は expires_at が null');

-- ===== すでに所属している人 =====
select pg_temp.act_as('00000000-0000-0000-0000-0000000045a3');
select is(public.ruuuto_preview_invitation('pv-valid')::jsonb -> 'already_member', 'true'::jsonb,
  '所属していれば already_member は true');

-- ===== 使えない招待 =====
select pg_temp.act_as('00000000-0000-0000-0000-0000000045b1');
select throws_ok($$ select public.ruuuto_preview_invitation('pv-expired') $$,
  'RC004', null, '期限切れは RC004');
select throws_ok($$ select public.ruuuto_preview_invitation('pv-expires-now') $$,
  'RC004', null, '期限ちょうども RC004');
select throws_ok($$ select public.ruuuto_preview_invitation('pv-revoked') $$,
  'RC003', null, '取り消し済みは RC003');
select throws_ok($$ select public.ruuuto_preview_invitation('pv-missing') $$,
  'RC003', null, '存在しないトークンは RC003');
select throws_ok($$ select public.ruuuto_preview_invitation('') $$,
  'RC003', null, '空のトークンは RC003');
select throws_ok($$ select public.ruuuto_preview_invitation(null) $$,
  'RC003', null, 'null のトークンは RC003');
select throws_ok(format('select public.ruuuto_preview_invitation(%L)', repeat('a', 513)),
  'RC003', null, '長すぎるトークンは RC003');

-- ===== 所属は増えない =====
select is((select count(*) from public.group_members m
            where m.user_id = '00000000-0000-0000-0000-0000000045b1'), 0::bigint,
  '確認しただけでは所属しない');
reset role;
select is((select count(*) from public.group_members), (select n from membership_before),
  '所属の件数は変わらない');

-- ===== 未ログイン =====
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('role', 'authenticated')::text, true);
select throws_ok($$ select public.ruuuto_preview_invitation('pv-valid') $$,
  '42501', null, '未ログインは確認できない');
reset role;

-- ===== anon と public に実行権限がない =====
select ok(
  not has_function_privilege('anon', 'public.ruuuto_preview_invitation(text)', 'execute')
  and has_function_privilege('authenticated', 'public.ruuuto_preview_invitation(text)', 'execute')
  and not exists (
    select 1 from pg_proc p, aclexplode(p.proacl) a
    where p.oid = 'public.ruuuto_preview_invitation(text)'::regprocedure
      and a.grantee = 0 and a.privilege_type = 'EXECUTE'),
  'anon と public は実行できず、authenticated だけが実行できる');

select * from finish();
rollback;

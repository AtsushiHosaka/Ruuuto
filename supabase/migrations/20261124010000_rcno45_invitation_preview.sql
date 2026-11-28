-- RCNO-45 参加する前に招待の内容を確認する
--
--   ruuuto_preview_invitation(p_token) -> {group_id, name, member_count, members, already_member, expires_at}
--
-- iOSの「招待を受ける」画面で、リンクかトークンを貼ったあと「参加しますか？」の前に呼ぶ。
-- 読み取りだけで、所属は作らない。参加は今までどおり ruuuto_accept_invitation で行う。
--
-- エラーは ruuuto_accept_invitation と同じ
--   トークンが空・長すぎる・見つからない・取り消し済み → RC003（無効）
--   有効期限切れ（expires_at が null でなく now() 以下）   → RC004
--   未ログイン                                            → 42501
--
-- トークンを持っている人に見せるのは、グループ名・人数・先に参加した最大6人の表示名だけ。
-- メールアドレス、ユーザーID、役割（owner / member）、招待を作った人は返さない。
--   members:     参加の古い順に最大6人の [{display_name}]
--   expires_at:  ISO 8601（UTC）の文字列。無期限なら null（ruuuto_list_invitations と同じ形）

create function public.ruuuto_preview_invitation(p_token text)
returns json
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := private.ruuuto_require_user();
  v_invitation public.invitations%rowtype;
begin
  if p_token is null or char_length(p_token) not between 1 and 512 then
    raise exception '招待リンクが無効です' using errcode = 'RC003';
  end if;

  select * into v_invitation
  from public.invitations i
  where i.token_hash = extensions.digest(p_token, 'sha256');

  if not found or v_invitation.revoked_at is not null then
    raise exception '招待リンクが無効です' using errcode = 'RC003';
  end if;
  if v_invitation.expires_at is not null and v_invitation.expires_at <= now() then
    raise exception '招待リンクの有効期限が切れています' using errcode = 'RC004';
  end if;

  return (
    select json_build_object(
      'group_id', g.id,
      'name', g.name,
      'member_count', (select count(*) from public.group_members m where m.group_id = g.id),
      'members', coalesce((
        select json_agg(json_build_object('display_name', f.display_name) order by f.joined_at, f.user_id)
        from (
          select m.user_id, m.joined_at, p.display_name
          from public.group_members m
          join public.profiles p on p.id = m.user_id
          where m.group_id = g.id
          order by m.joined_at, m.user_id
          limit 6
        ) f
      ), '[]'::json),
      'already_member', exists (
        select 1 from public.group_members m
        where m.group_id = g.id and m.user_id = v_user_id),
      'expires_at', case when v_invitation.expires_at is null then null
                         else private.ruuuto_ts(v_invitation.expires_at) end)
    from public.groups g
    where g.id = v_invitation.group_id
  );
end;
$$;

revoke execute on function public.ruuuto_preview_invitation(text) from public, anon;
grant execute on function public.ruuuto_preview_invitation(text) to authenticated;

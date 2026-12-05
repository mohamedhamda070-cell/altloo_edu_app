-- مخطط منصة تلو (دعوات + دعم الطلاب + لوحة المالك). شغّله مرة واحدة في Supabase SQL Editor. مجاني.
-- الجداول مقفولة تماماً على الـanon key. كل حاجة بتتم من خلال دوال (RPC)،
-- ولوحة المالك محمية بمفتاح المالك المتخزن في جدول tloo_admin (مش في التطبيق).

create table if not exists tloo_users (
  id text primary key,
  code text unique not null,
  name text,
  email text,
  invited_by text,
  created_at timestamptz default now()
);
create table if not exists tloo_invites (
  invitee_id text primary key,
  inviter_code text not null,
  created_at timestamptz default now()
);
create table if not exists tloo_messages (
  id bigserial primary key,
  user_id text not null,
  from_admin boolean not null default false,
  body text not null,
  created_at timestamptz default now()
);
create table if not exists tloo_admin (secret text not null);
create index if not exists tloo_invites_inviter_idx on tloo_invites (inviter_code);
create index if not exists tloo_messages_user_idx on tloo_messages (user_id, id);

alter table tloo_users enable row level security;
alter table tloo_invites enable row level security;
alter table tloo_messages enable row level security;
alter table tloo_admin enable row level security;
-- مفيش policies للـanon = مفيش وصول مباشر للجداول.

alter table tloo_users add column if not exists email text;
drop function if exists tloo_register(text, text, text);
create or replace function tloo_register(p_id text, p_code text, p_name text default null, p_email text default null) returns void
language sql security definer set search_path = public as $$
  insert into tloo_users(id, code, name, email) values (p_id, p_code, p_name, p_email)
  on conflict (id) do update set name = coalesce(excluded.name, tloo_users.name), email = coalesce(excluded.email, tloo_users.email);
$$;

create or replace function tloo_redeem(p_id text, p_code text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from tloo_users where code = p_code) then return false; end if;
  if exists (select 1 from tloo_users where id = p_id and code = p_code) then return false; end if;
  insert into tloo_invites(invitee_id, inviter_code) values (p_id, p_code) on conflict do nothing;
  update tloo_users set invited_by = p_code where id = p_id and invited_by is null;
  return true;
end $$;

create or replace function tloo_count(p_code text) returns int
language sql security definer set search_path = public as $$
  select count(*)::int from tloo_invites where inviter_code = p_code;
$$;

create or replace function tloo_send(p_id text, p_body text) returns void
language sql security definer set search_path = public as $$
  insert into tloo_messages(user_id, from_admin, body)
  select p_id, false, left(p_body, 2000) where exists (select 1 from tloo_users where id = p_id);
$$;

create or replace function tloo_inbox(p_id text) returns table(id bigint, from_admin boolean, body text, created_at timestamptz)
language sql security definer set search_path = public as $$
  select id, from_admin, body, created_at from tloo_messages where user_id = p_id order by id;
$$;

create or replace function tloo_is_admin(p_secret text) returns boolean
language sql security definer set search_path = public as $$
  select exists (select 1 from tloo_admin where secret = p_secret);
$$;

create or replace function tloo_admin_stats(p_secret text) returns json
language plpgsql security definer set search_path = public as $$
begin
  if not tloo_is_admin(p_secret) then raise exception 'denied'; end if;
  return json_build_object(
    'total', (select count(*) from tloo_users),
    'users', coalesce((select json_agg(row_to_json(t)) from (
      select u.id, u.code, u.name, u.email, u.created_at, u.invited_by,
             (select count(*) from tloo_invites i where i.inviter_code = u.code) as invited_count,
             (select count(*) from tloo_messages m where m.user_id = u.id and not m.from_admin) as msgs,
             (select max(m.created_at) from tloo_messages m where m.user_id = u.id) as last_msg
      from tloo_users u order by u.created_at desc limit 1000) t), '[]'::json));
end $$;

create or replace function tloo_admin_thread(p_secret text, p_user text) returns table(id bigint, from_admin boolean, body text, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  if not tloo_is_admin(p_secret) then raise exception 'denied'; end if;
  return query select m.id, m.from_admin, m.body, m.created_at from tloo_messages m where m.user_id = p_user order by m.id;
end $$;

create or replace function tloo_admin_reply(p_secret text, p_user text, p_body text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not tloo_is_admin(p_secret) then raise exception 'denied'; end if;
  insert into tloo_messages(user_id, from_admin, body) values (p_user, true, left(p_body, 2000));
end $$;

revoke all on function tloo_register(text,text,text,text), tloo_redeem, tloo_count, tloo_send, tloo_inbox, tloo_is_admin, tloo_admin_stats, tloo_admin_thread, tloo_admin_reply from public;
grant execute on function tloo_register(text,text,text,text), tloo_redeem, tloo_count, tloo_send, tloo_inbox, tloo_is_admin, tloo_admin_stats, tloo_admin_thread, tloo_admin_reply to anon;

-- مفتاح المالك: غيّره قبل التشغيل (أو بعده بـ update tloo_admin set secret = '...').
-- insert into tloo_admin(secret) values ('ضع-مفتاح-المالك-هنا');

-- ===== المالك عن طريق جوجل (التحقق من الـidToken على السيرفر) =====
create extension if not exists http with schema extensions;
create table if not exists tloo_owners (email text primary key);
alter table tloo_owners enable row level security;
insert into tloo_owners(email) values ('mohamedhamda070@gmail.com') on conflict do nothing;

create or replace function tloo_is_admin(p_secret text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare r extensions.http_response; j json; em text;
begin
  if p_secret is null or p_secret = '' then return false; end if;
  if exists (select 1 from tloo_admin where secret = p_secret) then return true; end if;
  if left(p_secret, 3) <> 'eyJ' then return false; end if;
  begin
    select * into r from extensions.http_get('https://oauth2.googleapis.com/tokeninfo?id_token=' || p_secret);
    if r.status <> 200 then return false; end if;
    j := r.content::json;
    if (j->>'aud') <> '408378950421-8kp9n0q9u13k48djcr55oohgadkt6o4e.apps.googleusercontent.com' then return false; end if;
    if (j->>'email_verified') <> 'true' then return false; end if;
    if (j->>'exp')::bigint < extract(epoch from now())::bigint then return false; end if;
    em := lower(j->>'email');
  exception when others then return false;
  end;
  return exists (select 1 from tloo_owners where lower(email) = em);
end $$;
revoke all on function tloo_is_admin(text) from public;
grant execute on function tloo_is_admin(text) to anon;

-- ===== استهلاك الذكاء الاصطناعي (لدالة ai على السيرفر فقط) =====
create table if not exists tloo_usage (
  day date not null default current_date,
  who text not null,
  n int not null default 0,
  primary key (day, who)
);
alter table tloo_usage enable row level security;
create or replace function tloo_usage_hit(p_who text, p_limit int) returns boolean
language plpgsql security definer set search_path = public as $$
declare c int;
begin
  insert into tloo_usage(day, who, n) values (current_date, p_who, 1)
  on conflict (day, who) do update set n = tloo_usage.n + 1 where tloo_usage.n < p_limit
  returning n into c;
  return c is not null;
end $$;
revoke all on function tloo_usage_hit(text, int) from public, anon, authenticated;
grant execute on function tloo_usage_hit(text, int) to service_role;

-- ===== شيل مفتاح المالك الاحتياطي: المالك بإيميل جوجل بس =====
create or replace function tloo_is_admin(p_secret text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare r extensions.http_response; j json; em text;
begin
  if p_secret is null or left(p_secret, 3) <> 'eyJ' then return false; end if;
  begin
    select * into r from extensions.http_get('https://oauth2.googleapis.com/tokeninfo?id_token=' || p_secret);
    if r.status <> 200 then return false; end if;
    j := r.content::json;
    if (j->>'aud') <> '408378950421-8kp9n0q9u13k48djcr55oohgadkt6o4e.apps.googleusercontent.com' then return false; end if;
    if (j->>'email_verified') <> 'true' then return false; end if;
    if (j->>'exp')::bigint < extract(epoch from now())::bigint then return false; end if;
    em := lower(j->>'email');
  exception when others then return false;
  end;
  return exists (select 1 from tloo_owners where lower(email) = em);
end $$;
drop table if exists tloo_admin;

-- ===== شات الدعم بهوية جوجل: مفيش أي user id في الباراميتر =====
create or replace function tloo_me(p_token text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare r extensions.http_response; j json; em text; uid text;
begin
  if p_token is null or left(p_token, 3) <> 'eyJ' then return null; end if;
  begin
    select * into r from extensions.http_get('https://oauth2.googleapis.com/tokeninfo?id_token=' || p_token);
    if r.status <> 200 then return null; end if;
    j := r.content::json;
    if (j->>'aud') <> '408378950421-8kp9n0q9u13k48djcr55oohgadkt6o4e.apps.googleusercontent.com' then return null; end if;
    if (j->>'email_verified') <> 'true' then return null; end if;
    if (j->>'exp')::bigint < extract(epoch from now())::bigint then return null; end if;
    em := lower(j->>'email');
  exception when others then return null;
  end;
  select u.id into uid from tloo_users u where lower(u.email) = em order by u.created_at limit 1;
  return uid;
end $$;

create or replace function tloo_inbox_t(p_token text) returns table(id bigint, from_admin boolean, body text, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare uid text;
begin
  uid := tloo_me(p_token);
  if uid is null then return; end if;
  return query select m.id, m.from_admin, m.body, m.created_at from tloo_messages m where m.user_id = uid order by m.id;
end $$;

create or replace function tloo_send_t(p_token text, p_body text) returns boolean
language plpgsql security definer set search_path = public as $$
declare uid text;
begin
  uid := tloo_me(p_token);
  if uid is null then return false; end if;
  if length(btrim(coalesce(p_body, ''))) = 0 then return false; end if;
  insert into tloo_messages(user_id, from_admin, body) values (uid, false, left(p_body, 2000));
  return true;
end $$;

revoke all on function tloo_me(text) from public, anon, authenticated;
revoke all on function tloo_inbox_t(text) from public, anon, authenticated;
revoke all on function tloo_send_t(text, text) from public, anon, authenticated;
grant execute on function tloo_inbox_t(text) to anon;
grant execute on function tloo_send_t(text, text) to anon;

-- قفل النسخة القديمة اللي كانت بتاخد id من غير تحقق
drop function if exists tloo_inbox(text);
drop function if exists tloo_send(text, text);

-- ===== الدعوات والتسجيل بهوية جوجل: الإيميل من التوكن، مفيش إيميل من العميل =====
create or replace function tloo_email(p_token text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare r extensions.http_response; j json; em text;
begin
  if p_token is null or left(p_token, 3) <> 'eyJ' then return null; end if;
  begin
    select * into r from extensions.http_get('https://oauth2.googleapis.com/tokeninfo?id_token=' || p_token);
    if r.status <> 200 then return null; end if;
    j := r.content::json;
    if (j->>'aud') <> '408378950421-8kp9n0q9u13k48djcr55oohgadkt6o4e.apps.googleusercontent.com' then return null; end if;
    if (j->>'email_verified') <> 'true' then return null; end if;
    if (j->>'exp')::bigint < extract(epoch from now())::bigint then return null; end if;
    em := lower(j->>'email');
  exception when others then return null;
  end;
  return em;
end $$;

create or replace function tloo_me(p_token text) returns text
language plpgsql security definer set search_path = public as $$
declare em text; uid text;
begin
  em := tloo_email(p_token);
  if em is null then return null; end if;
  select u.id into uid from tloo_users u where lower(u.email) = em order by u.created_at limit 1;
  return uid;
end $$;

create or replace function tloo_register_t(p_token text, p_id text, p_code text, p_name text default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare em text;
begin
  em := tloo_email(p_token);
  if em is null then return false; end if;
  if p_id is null or length(btrim(p_id)) < 6 then return false; end if;
  if p_code is null or length(btrim(p_code)) < 4 then return false; end if;
  insert into tloo_users(id, code, name, email)
  values (left(btrim(p_id), 64), upper(btrim(p_code)), p_name, em)
  on conflict (id) do update
    set name = coalesce(excluded.name, tloo_users.name),
        email = coalesce(tloo_users.email, excluded.email);
  return true;
end $$;

create or replace function tloo_redeem_t(p_token text, p_code text) returns boolean
language plpgsql security definer set search_path = public as $$
declare uid text; c text;
begin
  uid := tloo_me(p_token);
  if uid is null then return false; end if;
  c := upper(btrim(coalesce(p_code, '')));
  if length(c) < 4 then return false; end if;
  if not exists (select 1 from tloo_users where code = c) then return false; end if;
  if exists (select 1 from tloo_users where id = uid and code = c) then return false; end if;
  insert into tloo_invites(invitee_id, inviter_code) values (uid, c) on conflict do nothing;
  update tloo_users set invited_by = c where id = uid and invited_by is null;
  return true;
end $$;

create or replace function tloo_count_t(p_token text) returns int
language plpgsql security definer set search_path = public as $$
declare uid text; c text;
begin
  uid := tloo_me(p_token);
  if uid is null then return 0; end if;
  select code into c from tloo_users where id = uid;
  if c is null then return 0; end if;
  return (select count(*)::int from tloo_invites where inviter_code = c);
end $$;

revoke all on function tloo_email(text) from public, anon, authenticated;
revoke all on function tloo_register_t(text, text, text, text) from public, anon, authenticated;
revoke all on function tloo_redeem_t(text, text) from public, anon, authenticated;
revoke all on function tloo_count_t(text) from public, anon, authenticated;
grant execute on function tloo_register_t(text, text, text, text) to anon;
grant execute on function tloo_redeem_t(text, text) to anon;
grant execute on function tloo_count_t(text) to anon;

-- قفل النسخ القديمة اللي كانت بتاخد id/email من غير تحقق
drop function if exists tloo_register(text, text, text, text);
drop function if exists tloo_redeem(text, text);
drop function if exists tloo_count(text);

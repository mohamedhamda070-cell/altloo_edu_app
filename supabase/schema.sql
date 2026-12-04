-- مخطط نظام الدعوات لمنصة تلو — شغّله مرة واحدة في Supabase (SQL Editor).
-- الخطة المجانية كفاية: الجداول صغيرة جداً.

create table if not exists tloo_users (
  id text primary key,              -- device id
  code text unique not null,        -- كود الدعوة بتاع المستخدم
  created_at timestamptz default now()
);

create table if not exists tloo_invites (
  invitee_id text primary key,      -- كل جهاز بيتحسب مرة واحدة بس
  inviter_code text not null,       -- كود اللي دعاه
  created_at timestamptz default now()
);

create index if not exists tloo_invites_inviter_idx on tloo_invites (inviter_code);

alter table tloo_users enable row level security;
alter table tloo_invites enable row level security;

-- صلاحيات لطالب واحد بيستخدم الـanon key من التطبيق
drop policy if exists "anon insert users" on tloo_users;
create policy "anon insert users" on tloo_users for insert to anon with check (true);

drop policy if exists "anon update users" on tloo_users;
create policy "anon update users" on tloo_users for update to anon using (true) with check (true);

drop policy if exists "anon read users" on tloo_users;
create policy "anon read users" on tloo_users for select to anon using (true);

drop policy if exists "anon insert invites" on tloo_invites;
create policy "anon insert invites" on tloo_invites for insert to anon with check (true);

drop policy if exists "anon update invites" on tloo_invites;
create policy "anon update invites" on tloo_invites for update to anon using (true) with check (true);

drop policy if exists "anon read invites" on tloo_invites;
create policy "anon read invites" on tloo_invites for select to anon using (true);

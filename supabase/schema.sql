-- ============================================================
-- 多人共享任务看板 · 建表与权限（在 Supabase SQL Editor 中一次性执行）
-- 说明：这是「共享看板」——所有已登录用户读写同一份任务，身份通过 updated_by 区分。
-- ============================================================

-- 1. 任务表（子任务存 JSONB，每任务一行）
create table if not exists public.tasks (
  id          uuid        primary key default gen_random_uuid(),
  title       text        not null,
  start_date  date        not null,
  end_date    date        not null,
  note        text        not null default '',
  completed   boolean     not null default false,
  subtasks    jsonb       not null default '[]',
  updated_by  text        not null default '',
  updated_at  timestamptz not null default now()
);

comment on table public.tasks is '共享任务看板：多用户共享的任务列表（子任务存 JSONB）';

-- 2. 开启行级安全（不开 = 数据裸奔）
alter table public.tasks enable row level security;

-- 3. 策略：仅「已登录用户」可读写（共享看板模型，不做按人隔离）
drop policy if exists "shared_select" on public.tasks;
create policy "shared_select" on public.tasks
  for select to authenticated using (true);

drop policy if exists "shared_insert" on public.tasks;
create policy "shared_insert" on public.tasks
  for insert to authenticated with check (true);

drop policy if exists "shared_update" on public.tasks;
create policy "shared_update" on public.tasks
  for update to authenticated using (true) with check (true);

drop policy if exists "shared_delete" on public.tasks;
create policy "shared_delete" on public.tasks
  for delete to authenticated using (true);

-- 4. 实时订阅（Realtime）：
--    replica identity full 让 RLS 表也能收到完整变更事件（含 DELETE 的旧行）
alter table public.tasks replica identity full;

--    把表加入 supabase_realtime 发布，前端才能订阅 postgres_changes
--    （幂等写法：重复执行不会再报 42710）
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'tasks'
  ) then
    alter publication supabase_realtime add table public.tasks;
  end if;
end $$;

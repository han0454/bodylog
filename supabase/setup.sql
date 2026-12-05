-- 바디로그 서버 준비 (Supabase → SQL Editor → New query → 전체 붙여넣기 → Run)
-- 여러 번 실행해도 괜찮아요.

-- 1) 코치 한 명당 한 줄: 고객 목록·수치·설정 전체(data)를 저장
create table if not exists public.coach_data (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  email        text,
  coach        text,
  client_count int  not null default 0,
  plan         text not null default 'free',   -- 'free' | 'premium'(프로)
  data         jsonb not null,
  updated_at   timestamptz not null default now()
);
alter table public.coach_data enable row level security;
-- 새 Supabase 프로젝트는 표를 앱에 자동으로 열어주지 않아서, 로그인한 코치에게만 열어줌 (본인 줄만 보이는 건 아래 규칙이 막음)
grant usage on schema public to authenticated;
grant select, insert, update, delete on table public.coach_data to authenticated;
revoke all on table public.coach_data from anon;

drop policy if exists "coach_data own select" on public.coach_data;
drop policy if exists "coach_data own insert" on public.coach_data;
drop policy if exists "coach_data own update" on public.coach_data;
drop policy if exists "coach_data own delete" on public.coach_data;
create policy "coach_data own select" on public.coach_data for select to authenticated using (auth.uid() = user_id);
create policy "coach_data own insert" on public.coach_data for insert to authenticated with check (auth.uid() = user_id);
create policy "coach_data own update" on public.coach_data for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "coach_data own delete" on public.coach_data for delete to authenticated using (auth.uid() = user_id);

-- 2) 사진 보관함 (비공개). 경로: <코치 id>/img/<사진 id>.jpg , <코치 id>/thumb/<기록 id>.jpg
insert into storage.buckets (id, name, public) values ('photos', 'photos', false)
on conflict (id) do nothing;

drop policy if exists "photos own select" on storage.objects;
drop policy if exists "photos own insert" on storage.objects;
drop policy if exists "photos own update" on storage.objects;
drop policy if exists "photos own delete" on storage.objects;
create policy "photos own select" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos own insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos own update" on storage.objects for update to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- 3) 회원 탈퇴: 앱이 사진을 먼저 지운 뒤 이 함수로 계정(과 coach_data)을 지움
create or replace function public.delete_me() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_me() from public, anon;
grant execute on function public.delete_me() to authenticated;

-- Zero-Money Skill-Swap Board — Supabase schema
-- Run in Supabase SQL editor (in order).

-- 1. Profiles (one per auth user)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  location text,
  timezone text,
  swaps_completed integer not null default 0,
  created_at timestamptz not null default now()
);

-- Auto-create a profile row when a user signs up
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)));
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 2. Swaps (listings)
create table if not exists public.swaps (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  category text not null,
  format text not null default 'Video call', -- 'Video call' | 'In-person' | 'Async'
  offering text not null,
  offering_details text,
  seeking text not null,
  seeking_details text,
  availability text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index if not exists swaps_active_created_idx on public.swaps (is_active, created_at desc);
create index if not exists swaps_user_idx on public.swaps (user_id);

-- 3. Swap requests
create table if not exists public.swap_requests (
  id uuid primary key default gen_random_uuid(),
  swap_id uuid not null references public.swaps(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  your_offer text not null,
  proposed_slot text,
  note text,
  status text not null default 'pending' check (status in ('pending','accepted','declined','completed')),
  meeting_link text, -- pasted when accepted (Meet/Zoom/Jitsi)
  created_at timestamptz not null default now()
);

create index if not exists swap_requests_swap_idx on public.swap_requests (swap_id);
create index if not exists swap_requests_requester_idx on public.swap_requests (requester_id);

-- 4. Messages (coordination after a request)
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.swap_requests(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now()
);

create index if not exists messages_request_idx on public.messages (request_id, created_at);

-- 5. Row Level Security
alter table public.profiles enable row level security;
alter table public.swaps enable row level security;
alter table public.swap_requests enable row level security;
alter table public.messages enable row level security;

-- profiles: readable by everyone, editable by owner
create policy "Profiles are viewable by everyone" on public.profiles
  for select using (true);
create policy "Users can insert own profile" on public.profiles
  for insert with check (auth.uid() = id);
create policy "Users can update own profile" on public.profiles
  for update using (auth.uid() = id);

-- swaps: anyone can read active swaps; owner manages their own
create policy "Active swaps are viewable by everyone" on public.swaps
  for select using (is_active = true or auth.uid() = user_id);
create policy "Users can create swaps" on public.swaps
  for insert with check (auth.uid() = user_id);
create policy "Users can update own swaps" on public.swaps
  for update using (auth.uid() = user_id);
create policy "Users can delete own swaps" on public.swaps
  for delete using (auth.uid() = user_id);

-- swap_requests: only listing owner and requester can see/manage
create policy "Participants can view requests" on public.swap_requests
  for select using (
    auth.uid() = requester_id
    or auth.uid() in (select user_id from public.swaps where id = swap_id)
  );
create policy "Authenticated users can create requests" on public.swap_requests
  for insert with check (auth.uid() = requester_id);
create policy "Participants can update requests" on public.swap_requests
  for update using (
    auth.uid() = requester_id
    or auth.uid() in (select user_id from public.swaps where id = swap_id)
  );

-- messages: only the two participants of the request
create policy "Participants can view messages" on public.messages
  for select using (
    exists (
      select 1 from public.swap_requests r
      join public.swaps s on s.id = r.swap_id
      where r.id = request_id
        and (auth.uid() = r.requester_id or auth.uid() = s.user_id)
    )
  );
create policy "Participants can send messages" on public.messages
  for insert with check (
    auth.uid() = sender_id
    and exists (
      select 1 from public.swap_requests r
      join public.swaps s on s.id = r.swap_id
      where r.id = request_id
        and (auth.uid() = r.requester_id or auth.uid() = s.user_id)
    )
  );

-- 6. Realtime: enable for requests and messages
-- In Supabase Dashboard > Database > Replication, add tables:
--   swap_requests, messages
-- Or via SQL (requires supabase_realtime publication):
alter publication supabase_realtime add table public.swap_requests;
alter publication supabase_realtime add table public.messages;

-- 7. Convenience view: swaps with owner profile
create or replace view public.swaps_with_profile as
  select s.*, p.display_name, p.location, p.timezone, p.swaps_completed
  from public.swaps s
  join public.profiles p on p.id = s.user_id;

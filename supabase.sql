-- =====================================================================
--  SEISMIC DETECTION SYSTEM  |  Supabase schema
--  Hardware : ESP32 + 2x MPU6050  (0x68 = Sensor A, 0x69 = Sensor B)
--  Run this whole file inside: Supabase Dashboard -> SQL Editor -> New query
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. LIVE READINGS  (heartbeat stream from the node)
-- ---------------------------------------------------------------------
create table if not exists public.seismic_readings (
    id          bigserial primary key,
    device_id   text        not null default 'node-01',
    created_at  timestamptz not null default now(),

    mag_a       real        not null default 0,   -- Sensor A vibration magnitude (g, gravity removed)
    mag_b       real        not null default 0,   -- Sensor B vibration magnitude (g)
    ratio_a     real        not null default 0,   -- Sensor A STA/LTA ratio
    ratio_b     real        not null default 0,   -- Sensor B STA/LTA ratio
    peak_g      real        not null default 0,   -- peak magnitude since previous row (g)

    status      text        not null default 'IDLE'
                check (status in ('IDLE','SINGLE','SHAKING'))
);

create index if not exists idx_readings_device_time
    on public.seismic_readings (device_id, created_at desc);

-- ---------------------------------------------------------------------
-- 2. EVENTS  (one row per confirmed / suspected shake)
-- ---------------------------------------------------------------------
create table if not exists public.seismic_events (
    id           bigserial primary key,
    device_id    text        not null default 'node-01',
    started_at   timestamptz not null default now(),
    duration_ms  integer     not null default 0,
    peak_g       real        not null default 0,
    peak_ratio   real        not null default 0,
    level        text        not null default 'MICRO'
                 check (level in ('MICRO','LIGHT','MODERATE','STRONG')),
    confirmed    boolean     not null default false  -- true = both sensors fired
);

create index if not exists idx_events_time
    on public.seismic_events (device_id, started_at desc);

-- ---------------------------------------------------------------------
-- 3. ROW LEVEL SECURITY
--    Demo-level policy: the anon key may INSERT (ESP32) and SELECT (website).
--    Nobody can UPDATE or DELETE with the anon key.
-- ---------------------------------------------------------------------
alter table public.seismic_readings enable row level security;
alter table public.seismic_events   enable row level security;

drop policy if exists readings_anon_insert on public.seismic_readings;
create policy readings_anon_insert on public.seismic_readings
    for insert to anon with check (true);

drop policy if exists readings_anon_select on public.seismic_readings;
create policy readings_anon_select on public.seismic_readings
    for select to anon using (true);

drop policy if exists events_anon_insert on public.seismic_events;
create policy events_anon_insert on public.seismic_events
    for insert to anon with check (true);

drop policy if exists events_anon_select on public.seismic_events;
create policy events_anon_select on public.seismic_events
    for select to anon using (true);

-- ---------------------------------------------------------------------
-- 4. HOUSEKEEPING
--    The node writes ~43k rows/day. Keep 3 days of raw trace, keep events
--    forever. Run manually, or schedule with pg_cron (see below).
-- ---------------------------------------------------------------------
create or replace function public.prune_seismic_readings()
returns void
language sql
security definer
set search_path = public
as $$
    delete from public.seismic_readings
    where created_at < now() - interval '3 days';
$$;

-- Optional: Database -> Extensions -> enable "pg_cron", then run once:
-- select cron.schedule('prune-seismic', '0 3 * * *', $$select public.prune_seismic_readings()$$);

-- ---------------------------------------------------------------------
-- 5. (Optional) Realtime push instead of polling
--    Enable if you later want websocket updates on the website.
-- ---------------------------------------------------------------------
-- alter publication supabase_realtime add table public.seismic_readings;
-- alter publication supabase_realtime add table public.seismic_events;

-- ---------------------------------------------------------------------
-- 6. Quick test row (delete after checking the website works)
-- ---------------------------------------------------------------------
-- insert into public.seismic_readings (device_id, mag_a, mag_b, ratio_a, ratio_b, peak_g, status)
-- values ('node-01', 0.004, 0.005, 1.1, 1.2, 0.006, 'IDLE');






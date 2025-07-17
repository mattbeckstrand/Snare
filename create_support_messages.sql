-- Migration: create support_messages table
-- Run this in Supabase SQL editor or through migration pipeline

create table if not exists public.support_messages (
    id uuid primary key default gen_random_uuid(),
    user_id uuid references auth.users(id) on delete set null,
    subject text not null,
    message text not null,
    created_at timestamptz not null default now()
);

alter table public.support_messages enable row level security;

-- Policy: allow authenticated users to insert their own messages
create policy "Allow insert for authenticated" on public.support_messages
    for insert
    with check (auth.uid() = user_id or user_id is null);

-- Policy: allow service_role to read
create policy "Service role read" on public.support_messages
    for select using (true); 
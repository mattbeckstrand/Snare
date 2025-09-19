-- Enable RLS and add sane policies for review_attached_songs
alter table public.review_attached_songs enable row level security;

-- Allow anyone to read attachments as reviews are publicly readable in the app
drop policy if exists select_public_review_attachments on public.review_attached_songs;
create policy select_public_review_attachments
on public.review_attached_songs
for select
using (true);

-- Allow authenticated users to manage only their own attachments
drop policy if exists manage_own_review_attachments on public.review_attached_songs;
create policy manage_own_review_attachments
on public.review_attached_songs
for all
to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());



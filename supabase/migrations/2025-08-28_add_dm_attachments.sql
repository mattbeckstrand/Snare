-- Add attachment support to direct_messages
alter table if exists public.direct_messages
  add column if not exists message_type text;

alter table if exists public.direct_messages
  add column if not exists attachment jsonb;

-- Optional: comment for clarity
comment on column public.direct_messages.message_type is 'Type of message payload (e.g., song)';
comment on column public.direct_messages.attachment is 'Arbitrary JSON payload for attachments';



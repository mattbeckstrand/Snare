-- Composite index to speed DM queries by conversation and timestamp
create index if not exists idx_direct_messages_conversation_timestamp
on public.direct_messages (conversation_id, timestamp);

-- Optional: cover descending sorts if needed later (most backends can use the same index)
-- create index if not exists idx_direct_messages_conversation_timestamp_desc
-- on public.direct_messages (conversation_id, timestamp desc);


/*
  Migration: create playlist_tracks table so we can cache a user's playlist contents.
  This lets friends view / play the playlist without needing the owner's OAuth token.
*/

create table if not exists playlist_tracks (
    playlist_id           text not null,
    position              integer not null,                 -- 0-based order in the playlist
    platform              text not null,                    -- "spotify" | "apple_music"
    platform_track_id     text not null,                    -- ID used by the platform API
    title                 text not null,
    artist                text not null,
    album                 text,
    artwork_url           text,
    inserted_at           timestamp with time zone default now(),

    primary key (playlist_id, position)
);

-- Fast lookup by playlist
create index if not exists idx_playlist_tracks_playlist_id on playlist_tracks (playlist_id); 
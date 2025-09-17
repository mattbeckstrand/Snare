-- Enable UUID generation extension if not already present
create extension if not exists "uuid-ossp";

-- Curated onboarding albums table
create table if not exists public.curated_onboarding_albums (
    id uuid primary key default uuid_generate_v4(),
    title text not null,
    artist text not null,
    spotify_id text not null unique,
    apple_music_id text null,
    display_order integer not null,
    active boolean not null default true,
    created_at timestamptz not null default now()
);

create index if not exists idx_curated_onboarding_albums_active on public.curated_onboarding_albums(active);
create index if not exists idx_curated_onboarding_albums_display_order on public.curated_onboarding_albums(display_order);

-- Seed initial Top 50 (editable later in Supabase UI). Titles are for reference; IDs drive resolution
insert into public.curated_onboarding_albums (title, artist, spotify_id, apple_music_id, display_order, active) values
('Abbey Road', 'The Beatles', '0ETFjACtuP2ADo6LFhL6HN', null, 1, true),
('Thriller', 'Michael Jackson', '2ANVost0y2y52ema1E9xAZ', null, 2, true),
('Rumours', 'Fleetwood Mac', '0BwWUstDMUbgq2NYONRqlu', null, 3, true),
('The Dark Side of the Moon', 'Pink Floyd', '4LH4d3cOWNNsVw41Gqt2kv', null, 4, true),
('Nevermind', 'Nirvana', '2guirTSEqLizK7j9i1MTTZ', null, 5, true),
('Purple Rain', 'Prince', '2umoqwMrmjBBPeaqgYu6J9', null, 6, true),
('21', 'Adele', '0pzMLxck8bTkOSNrCYzOBx', null, 7, true),
('1989 (Taylor’s Version)', 'Taylor Swift', '64LU4c1nfjz1t4VnGhagcg', null, 8, true),
('good kid, m.A.A.d city', 'Kendrick Lamar', '3DGQ1iZ9XKUQxAUWjfC34w', null, 9, true),
('Take Care', 'Drake', '6X1x82kppWZmDzlXXK3y3q', null, 10, true),
('Lemonade', 'Beyoncé', '7dK54iZuOxXFarGhXwEXfF', null, 11, true),
('My Beautiful Dark Twisted Fantasy', 'Kanye West', '20r762YmB5HeofjMCiPMLv', null, 12, true),
('After Hours', 'The Weeknd', '4yP0hdKOZPNshxUOjY0cZj', null, 13, true),
('Harry’s House', 'Harry Styles', '5r36AJ6VOJtp00oxSkBZ5h', null, 14, true),
('When We All Fall Asleep, Where Do We Go?', 'Billie Eilish', '0S0KGZnfBGSIssfF54WSJh', null, 15, true),
('SOUR', 'Olivia Rodrigo', '6s84u2TUpR3wdUv4NgKA2j', null, 16, true),
('÷ (Divide)', 'Ed Sheeran', '3T4tUhGYeRNVUGevb0wThu', null, 17, true),
('Hollywood’s Bleeding', 'Post Malone', '4g1ZRSobMefqF6nelkgibi', null, 18, true),
('Future Nostalgia', 'Dua Lipa', '7fJJK56U9fHixgO0HQkhtI', null, 19, true),
('Blonde', 'Frank Ocean', '3mH6qwIy9crq0I9YQbOuDf', null, 20, true),
('Exile on Main St.', 'The Rolling Stones', '5U4dnRZsfW8NmwBBkELFPh', null, 21, true),
('Highway 61 Revisited', 'Bob Dylan', '6YabPKtZAjxwyWbuO9p4ZD', null, 22, true),
('Led Zeppelin IV', 'Led Zeppelin', '44Ig8dzqOkvkGDzaUof9lK', null, 23, true),
('The Rise and Fall of Ziggy Stardust', 'David Bowie', '48D1hRORqJq52qsnUYZX56', null, 24, true),
('The Joshua Tree', 'U2', '5y6wlw1LnqFnQFruMeiwGU', null, 25, true),
('OK Computer', 'Radiohead', '6dVIqQ8qmQ5GBnJ9shOYGE', null, 26, true),
('A Rush of Blood to the Head', 'Coldplay', '0RHX9XECH8IVI3LNgWDpmQ', null, 27, true),
('The Marshall Mathers LP', 'Eminem', '6t7956yu5zYf5A829XRiHC', null, 28, true),
('Speakerboxxx/The Love Below', 'Outkast', '1UsmQ3bpJTyK6ygoOOjG1r', null, 29, true),
('The Blueprint', 'JAY-Z', '2CUT0104gySOIvqwtXeFsX', null, 30, true),
('To Pimp a Butterfly', 'Kendrick Lamar', '7ycBtnsMtyVbbwTfJwRjSP', null, 31, true),
('Beyoncé', 'Beyoncé', '2UJwKSBUz6rtW4QLK74kQu', null, 32, true),
('folklore', 'Taylor Swift', '2fenSS68JI1h4Fo296JfGr', null, 33, true),
('SOS', 'SZA', '07w0rG5TETcyihsEIZR3qG', null, 34, true),
('Astroworld', 'Travis Scott', '41GuZcammIkupMPKH2OJ6I', null, 35, true),
('Planet Her', 'Doja Cat', '1nAQbHeOWTfQzbOoFrvndW', null, 36, true),
('24K Magic', 'Bruno Mars', '4PgleR09JVnm3zY1fW3XBA', null, 37, true),
('Purpose', 'Justin Bieber', '6Fr2rQkZ383FcMqFyT7yPr', null, 38, true),
('thank u, next', 'Ariana Grande', '2fYhqwDWXjbpjaIJPEfKFw', null, 39, true),
('Illuminate', 'Shawn Mendes', '3wBabo4pmzsYjALMSKY7Iq', null, 40, true),
('Metallica (The Black Album)', 'Metallica', '55fq75UfkYbGMq4CncCtOH', null, 41, true),
('Back in Black', 'AC/DC', '6mUdeDZCsExyJLMdAfDuwh', null, 42, true),
('A Night at the Opera', 'Queen', '6X9k3hSsvQck2OfKYdBbXr', null, 43, true),
('Hotel California', 'Eagles', '2widuo17g5CEC66IbzveRu', null, 44, true),
('Born to Run', 'Bruce Springsteen', '43YIoHKSrEw2GJsWmhZIpu', null, 45, true),
('Whitney Houston', 'Whitney Houston', '5Vdzprr5cOqXQo44eHeV7t', null, 46, true),
('Daydream', 'Mariah Carey', '1ibYM4abQtSVQFQWvDSo4J', null, 47, true),
('Like a Prayer', 'Madonna', '48AGkmM7iO4jrELRnNZGPV', null, 48, true),
('Laundry Service', 'Shakira', '4DyMK9x2gnmRkRa16zHaEV', null, 49, true),
('The Fame', 'Lady Gaga', '1jpUMnKpRlng1OJN7LJauV', null, 50, true)
ON CONFLICT (spotify_id) DO NOTHING;

# Song swap

A party music game for 2 to 8 people. Everyone adds their top song, secretly picks a song for each other player, then votes on who picked what.

Play: https://abmaminahk.github.io/song-swap/

## What is here

- `index.html`: the whole game. It holds only the project's public (publishable) key.
- `backend/schema.sql`: the game storage, for the Supabase SQL editor.
- `backend/song-search.ts`: the `song-swap-search` Supabase Edge Function. Turn off "Verify JWT" for it.

## Moving to another Supabase project

1. Run `backend/schema.sql` in the new project and deploy `song-swap-search`.
2. In `index.html`, replace the project address (it appears twice) and the `sb_publishable_` key.

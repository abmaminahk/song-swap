// Song search for Song swap. Only looks up public song names and preview clips.
// ?q=words            search
// ?apple=ID,ID&c=us   songs from Apple Music links or a shared mix (up to 80)
// ?spotify=ID         the title of a song from a Spotify link
const H = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "apikey, authorization, content-type", "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" };
const get = async (url: string) => {
  const r = await fetch(url, { signal: AbortSignal.timeout(6000) });
  if (!r.ok) throw new Error(String(r.status));
  return await r.json();
};
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: H });
  const p = new URL(req.url).searchParams;
  const q = (p.get("q") || "").trim().slice(0, 200), apple = p.get("apple") || "", spotify = p.get("spotify") || "";
  const c = /^[a-z]{2}$/.test(p.get("c") || "") ? p.get("c") : "us";
  try {
    if (/^[A-Za-z0-9]{22}$/.test(spotify)) {
      const d = await get("https://open.spotify.com/oembed?url=" + encodeURIComponent("https://open.spotify.com/track/" + spotify));
      return new Response(JSON.stringify({ title: String(d.title || "").slice(0, 200) }), { headers: H });
    }
    let url = "";
    if (/^\d{1,15}(,\d{1,15}){0,79}$/.test(apple)) url = `https://itunes.apple.com/lookup?id=${apple}&entity=song&country=${c}`;
    else if (q) url = `https://itunes.apple.com/search?media=music&entity=song&limit=8&term=${encodeURIComponent(q)}`;
    if (!url) return new Response('{"results":[]}', { headers: H });
    const d = await get(url);
    const results = (d.results || []).map((x: Record<string, unknown>) => ({ trackId: x.trackId, trackName: x.trackName, artistName: x.artistName, previewUrl: x.previewUrl, trackViewUrl: x.trackViewUrl, artworkUrl100: x.artworkUrl100 }));
    return new Response(JSON.stringify({ results }), { headers: H });
  } catch {
    return new Response('{"error":"unavailable"}', { status: 502, headers: { ...H, "Cache-Control": "no-store" } });
  }
});

-- Migration 029: Dynamic Sticker Packs and Stickers
-- Created for Cloudflare R2 Sync & Admin Portal Dynamic Uploads

CREATE TABLE IF NOT EXISTS public.sticker_packs (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    title TEXT NOT NULL,
    icon_emoji TEXT DEFAULT '✨',
    is_animated BOOLEAN DEFAULT true,
    stickers_count INT DEFAULT 0,
    manifest_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.stickers (
    id TEXT PRIMARY KEY,
    pack_id TEXT NOT NULL REFERENCES public.sticker_packs(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    emoji TEXT DEFAULT '✨',
    url TEXT NOT NULL,
    file_name TEXT NOT NULL,
    local_asset TEXT,
    is_animated BOOLEAN DEFAULT true,
    sort_order INT DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stickers_pack_id ON public.stickers(pack_id);
CREATE INDEX IF NOT EXISTS idx_stickers_sort_order ON public.stickers(sort_order);

ALTER TABLE public.sticker_packs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stickers ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'sticker_packs' AND policyname = 'Allow public read on sticker_packs') THEN
        CREATE POLICY "Allow public read on sticker_packs" ON public.sticker_packs FOR SELECT USING (true);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'stickers' AND policyname = 'Allow public read on stickers') THEN
        CREATE POLICY "Allow public read on stickers" ON public.stickers FOR SELECT USING (true);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'sticker_packs' AND policyname = 'Allow service role on sticker_packs') THEN
        CREATE POLICY "Allow service role on sticker_packs" ON public.sticker_packs FOR ALL USING (true) WITH CHECK (true);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'stickers' AND policyname = 'Allow service role on stickers') THEN
        CREATE POLICY "Allow service role on stickers" ON public.stickers FOR ALL USING (true) WITH CHECK (true);
    END IF;
END
$$;

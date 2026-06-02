-- Fishing Game: Supabase 스키마
-- 적용: supabase db push 또는 Supabase Dashboard > SQL Editor

-- 1. 플레이어 테이블
CREATE TABLE IF NOT EXISTS fishing_players (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    player_name TEXT NOT NULL,
    gold REAL NOT NULL DEFAULT 80.0,
    rod_tier INT NOT NULL DEFAULT 1,
    line_setup TEXT NOT NULL DEFAULT 'light',
    drag_level INT NOT NULL DEFAULT 5,
    bait_index INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_login TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. 인벤토리 (물고기 보관)
CREATE TABLE IF NOT EXISTS fishing_inventory (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    player_id UUID NOT NULL REFERENCES fishing_players(id) ON DELETE CASCADE,
    fish_name TEXT NOT NULL,
    fish_rarity TEXT NOT NULL DEFAULT 'common',
    fish_value REAL NOT NULL DEFAULT 0,
    fish_appeal INT NOT NULL DEFAULT 1,
    caught_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    spot_name TEXT,
    is_exhibited BOOLEAN NOT NULL DEFAULT false
);
CREATE INDEX IF NOT EXISTS idx_inventory_player ON fishing_inventory(player_id);

-- 3. 통계
CREATE TABLE IF NOT EXISTS fishing_stats (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    player_id UUID NOT NULL REFERENCES fishing_players(id) ON DELETE CASCADE,
    total_catches INT NOT NULL DEFAULT 0,
    total_failed INT NOT NULL DEFAULT 0,
    total_gold_earned REAL NOT NULL DEFAULT 0.0,
    total_time_seconds REAL NOT NULL DEFAULT 0.0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE(player_id)
);

-- RLS: anon 접근 허용 (게임에서 anon key 사용)
ALTER TABLE fishing_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE fishing_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE fishing_stats ENABLE ROW LEVEL SECURITY;

-- anon은 모든 행 읽기/쓰기 가능 (단순 게임용)
CREATE POLICY "anon_all_fishing_players"
    ON fishing_players FOR ALL
    USING (true) WITH CHECK (true);

CREATE POLICY "anon_all_fishing_inventory"
    ON fishing_inventory FOR ALL
    USING (true) WITH CHECK (true);

CREATE POLICY "anon_all_fishing_stats"
    ON fishing_stats FOR ALL
    USING (true) WITH CHECK (true);

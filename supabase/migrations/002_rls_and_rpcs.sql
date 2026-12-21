-- TapFish Phase 2 Row Level Security & Server-Authoritative RPCs (Migration 002)
-- Enforces NFR-ONL-001 (server-authoritative trades & rankings), NFR-ONL-002 (only post-account tradeable fish),
-- and FR-COM-006 (daily trade cap = 5).

-- ---------------------------------------------------------------------------
-- Enable RLS on all tables
-- ---------------------------------------------------------------------------
ALTER TABLE public.player_profile ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fishdex_entry ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.owned_item ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.equipped_loadout ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.achievement_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.world_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fish_trades ENABLE ROW LEVEL SECURITY;

-- Profile: owner full access; authenticated users may read public summary columns via view/RPC
DROP POLICY IF EXISTS player_profile_own ON public.player_profile;
CREATE POLICY player_profile_own ON public.player_profile
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS player_settings_own ON public.player_settings;
CREATE POLICY player_settings_own ON public.player_settings
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS inventory_own ON public.inventory;
CREATE POLICY inventory_own ON public.inventory
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS fishdex_entry_own ON public.fishdex_entry;
CREATE POLICY fishdex_entry_own ON public.fishdex_entry
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS owned_item_own ON public.owned_item;
CREATE POLICY owned_item_own ON public.owned_item
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS equipped_loadout_own ON public.equipped_loadout;
CREATE POLICY equipped_loadout_own ON public.equipped_loadout
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS achievement_progress_own ON public.achievement_progress;
CREATE POLICY achievement_progress_own ON public.achievement_progress
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS world_state_own ON public.world_state;
CREATE POLICY world_state_own ON public.world_state
	FOR ALL USING (auth.uid() = player_id) WITH CHECK (auth.uid() = player_id);

DROP POLICY IF EXISTS friendships_participant_read ON public.friendships;
CREATE POLICY friendships_participant_read ON public.friendships
	FOR SELECT USING (auth.uid() = user_a OR auth.uid() = user_b);

DROP POLICY IF EXISTS gifts_participant_read ON public.gifts;
CREATE POLICY gifts_participant_read ON public.gifts
	FOR SELECT USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

DROP POLICY IF EXISTS trades_participant_read ON public.fish_trades;
CREATE POLICY trades_participant_read ON public.fish_trades
	FOR SELECT USING (auth.uid() = proposer_id OR auth.uid() = receiver_id);

-- ---------------------------------------------------------------------------
-- Helper: bump relationship XP & level
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._bump_relationship(p_u1 UUID, p_u2 UUID, p_xp_gain INT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_a UUID := LEAST(p_u1, p_u2);
	v_b UUID := GREATEST(p_u1, p_u2);
BEGIN
	UPDATE public.friendships
	SET
		relationship_xp = relationship_xp + GREATEST(0, p_xp_gain),
		relationship_level = 1 + ((relationship_xp + GREATEST(0, p_xp_gain)) / 100)
	WHERE user_a = v_a AND user_b = v_b;
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 1: Add friend by friend code (FR-COM-001)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_add_friend_by_code(p_friend_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_target UUID;
	v_target_name TEXT;
	v_a UUID;
	v_b UUID;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	SELECT player_id, display_name
	INTO v_target, v_target_name
	FROM public.player_profile
	WHERE UPPER(friend_code) = UPPER(TRIM(p_friend_code))
		AND under_13_blocked = FALSE;

	IF v_target IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'friend_not_found');
	END IF;
	IF v_target = v_me THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'cannot_add_self');
	END IF;

	v_a := LEAST(v_me, v_target);
	v_b := GREATEST(v_me, v_target);

	INSERT INTO public.friendships (user_a, user_b)
	VALUES (v_a, v_b)
	ON CONFLICT (user_a, user_b) DO NOTHING;

	RETURN jsonb_build_object(
		'ok', TRUE,
		'friend_id', v_target,
		'display_name', v_target_name
	);
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 2: Send daily gift (FR-COM-002, FR-COM-003)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_send_gift(
	p_receiver_id UUID,
	p_gift_type TEXT,
	p_gift_item_id TEXT,
	p_amount INT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_gift_id UUID;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;
	IF p_amount <= 0 OR p_gift_type NOT IN ('coins', 'bait') THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'invalid_gift');
	END IF;

	IF NOT EXISTS (
		SELECT 1 FROM public.friendships
		WHERE user_a = LEAST(v_me, p_receiver_id) AND user_b = GREATEST(v_me, p_receiver_id)
	) THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_friends');
	END IF;

	IF EXISTS (
		SELECT 1 FROM public.gifts
		WHERE sender_id = v_me AND receiver_id = p_receiver_id AND sent_date = CURRENT_DATE
	) THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'daily_gift_limit_reached');
	END IF;

	INSERT INTO public.gifts (sender_id, receiver_id, gift_type, gift_item_id, amount, sent_date)
	VALUES (v_me, p_receiver_id, p_gift_type, COALESCE(p_gift_item_id, ''), p_amount, CURRENT_DATE)
	RETURNING id INTO v_gift_id;

	PERFORM public._bump_relationship(v_me, p_receiver_id, 25);

	RETURN jsonb_build_object('ok', TRUE, 'gift_id', v_gift_id);
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 3: Claim received gift (FR-COM-003)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_claim_gift(p_gift_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_gift public.gifts%ROWTYPE;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	SELECT * INTO v_gift FROM public.gifts WHERE id = p_gift_id FOR UPDATE;
	IF NOT FOUND OR v_gift.receiver_id <> v_me THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'gift_not_found');
	END IF;
	IF v_gift.claimed THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'already_claimed');
	END IF;

	UPDATE public.gifts SET claimed = TRUE WHERE id = p_gift_id;

	IF v_gift.gift_type = 'coins' THEN
		UPDATE public.player_profile SET coins = coins + v_gift.amount WHERE player_id = v_me;
	ELSIF v_gift.gift_type = 'bait' THEN
		INSERT INTO public.owned_item (player_id, item_type, item_id, quantity, acquired_from)
		VALUES (v_me, 'bait', v_gift.gift_item_id, v_gift.amount, 'gift')
		ON CONFLICT (player_id, item_type, item_id)
		DO UPDATE SET quantity = public.owned_item.quantity + v_gift.amount;
	END IF;

	RETURN jsonb_build_object(
		'ok', TRUE,
		'gift_type', v_gift.gift_type,
		'gift_item_id', v_gift.gift_item_id,
		'amount', v_gift.amount
	);
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 4: Propose trade (FR-COM-004, FR-COM-006, NFR-ONL-002)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_propose_trade(
	p_receiver_id UUID,
	p_offer_species TEXT,
	p_offer_size TEXT,
	p_request_species TEXT,
	p_request_size TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_trades_today INT;
	v_tradeable_count INT;
	v_trade_id UUID;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	IF NOT EXISTS (
		SELECT 1 FROM public.friendships
		WHERE user_a = LEAST(v_me, p_receiver_id) AND user_b = GREATEST(v_me, p_receiver_id)
	) THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_friends');
	END IF;

	SELECT COUNT(*) INTO v_trades_today
	FROM public.fish_trades
	WHERE (proposer_id = v_me OR receiver_id = v_me)
		AND trade_date = CURRENT_DATE
		AND status IN ('pending', 'completed');

	IF v_trades_today >= 5 THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'daily_trade_cap_reached');
	END IF;

	SELECT COALESCE(SUM(count), 0) INTO v_tradeable_count
	FROM public.inventory
	WHERE player_id = v_me
		AND species_id = p_offer_species
		AND size = p_offer_size
		AND is_tradeable = TRUE;

	IF v_tradeable_count < 1 THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_tradeable');
	END IF;

	INSERT INTO public.fish_trades (
		proposer_id, receiver_id, offer_species_id, offer_size,
		request_species_id, request_size, status, trade_date
	)
	VALUES (
		v_me, p_receiver_id, p_offer_species, p_offer_size,
		p_request_species, p_request_size, 'pending', CURRENT_DATE
	)
	RETURNING id INTO v_trade_id;

	RETURN jsonb_build_object('ok', TRUE, 'trade_id', v_trade_id);
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 5: Accept trade atomically (FR-COM-004, NFR-ONL-001, NFR-ONL-002)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_accept_trade(p_trade_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_trade public.fish_trades%ROWTYPE;
	v_prop_inv public.inventory%ROWTYPE;
	v_recv_inv public.inventory%ROWTYPE;
	v_size_rank_new INT;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	SELECT * INTO v_trade FROM public.fish_trades WHERE id = p_trade_id FOR UPDATE;
	IF NOT FOUND OR v_trade.receiver_id <> v_me THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'trade_not_found');
	END IF;
	IF v_trade.status <> 'pending' THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'trade_not_pending');
	END IF;

	-- Re-check receiver daily trade cap (FR-COM-006)
	IF (
		SELECT COUNT(*) FROM public.fish_trades
		WHERE (proposer_id = v_me OR receiver_id = v_me)
			AND trade_date = CURRENT_DATE
			AND status = 'completed'
	) >= 5 THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'daily_trade_cap_reached');
	END IF;

	-- Lock proposer's offered tradeable non-favorite stack
	SELECT * INTO v_prop_inv FROM public.inventory
	WHERE player_id = v_trade.proposer_id
		AND species_id = v_trade.offer_species_id
		AND size = v_trade.offer_size
		AND is_tradeable = TRUE
		AND is_favorite = FALSE
		AND count >= 1
	LIMIT 1
	FOR UPDATE;

	IF NOT FOUND THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'proposer_not_tradeable');
	END IF;

	-- Lock receiver's requested tradeable non-favorite stack
	SELECT * INTO v_recv_inv FROM public.inventory
	WHERE player_id = v_me
		AND species_id = v_trade.request_species_id
		AND size = v_trade.request_size
		AND is_tradeable = TRUE
		AND is_favorite = FALSE
		AND count >= 1
	LIMIT 1
	FOR UPDATE;

	IF NOT FOUND THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_tradeable');
	END IF;

	-- Decrement both source stacks
	IF v_prop_inv.count <= 1 THEN
		DELETE FROM public.inventory WHERE id = v_prop_inv.id;
	ELSE
		UPDATE public.inventory SET count = count - 1 WHERE id = v_prop_inv.id;
	END IF;

	IF v_recv_inv.count <= 1 THEN
		DELETE FROM public.inventory WHERE id = v_recv_inv.id;
	ELSE
		UPDATE public.inventory SET count = count - 1 WHERE id = v_recv_inv.id;
	END IF;

	-- Credit proposer with requested fish (tradeable)
	INSERT INTO public.inventory (id, player_id, species_id, size, count, is_favorite, is_tradeable)
	VALUES (
		v_trade.proposer_id::TEXT || ':' || v_trade.request_species_id || ':' || v_trade.request_size || ':1',
		v_trade.proposer_id, v_trade.request_species_id, v_trade.request_size, 1, FALSE, TRUE
	)
	ON CONFLICT (id) DO UPDATE SET count = public.inventory.count + 1;

	-- Credit receiver with offered fish (tradeable)
	INSERT INTO public.inventory (id, player_id, species_id, size, count, is_favorite, is_tradeable)
	VALUES (
		v_me::TEXT || ':' || v_trade.offer_species_id || ':' || v_trade.offer_size || ':1',
		v_me, v_trade.offer_species_id, v_trade.offer_size, 1, FALSE, TRUE
	)
	ON CONFLICT (id) DO UPDATE SET count = public.inventory.count + 1;

	-- Update Fishdex for both users
	INSERT INTO public.fishdex_entry (player_id, species_id, first_caught_at, total_caught, best_size, sizes_caught)
	VALUES (v_trade.proposer_id, v_trade.request_species_id, NOW()::TEXT, 1, v_trade.request_size, jsonb_build_array(v_trade.request_size))
	ON CONFLICT (player_id, species_id) DO UPDATE SET total_caught = public.fishdex_entry.total_caught + 1;

	INSERT INTO public.fishdex_entry (player_id, species_id, first_caught_at, total_caught, best_size, sizes_caught)
	VALUES (v_me, v_trade.offer_species_id, NOW()::TEXT, 1, v_trade.offer_size, jsonb_build_array(v_trade.offer_size))
	ON CONFLICT (player_id, species_id) DO UPDATE SET total_caught = public.fishdex_entry.total_caught + 1;

	-- Bump unique species counts
	UPDATE public.player_profile p
	SET unique_species_count = (SELECT COUNT(*) FROM public.fishdex_entry f WHERE f.player_id = p.player_id)
	WHERE p.player_id IN (v_me, v_trade.proposer_id);

	UPDATE public.fish_trades
	SET status = 'completed', completed_at = NOW()
	WHERE id = p_trade_id;

	PERFORM public._bump_relationship(v_me, v_trade.proposer_id, 40);

	RETURN jsonb_build_object('ok', TRUE, 'trade_id', p_trade_id);
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 6: Cancel pending trade
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_cancel_trade(p_trade_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_trade public.fish_trades%ROWTYPE;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	SELECT * INTO v_trade FROM public.fish_trades WHERE id = p_trade_id FOR UPDATE;
	IF NOT FOUND OR (v_trade.proposer_id <> v_me AND v_trade.receiver_id <> v_me) THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'trade_not_found');
	END IF;
	IF v_trade.status <> 'pending' THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'trade_not_pending');
	END IF;

	UPDATE public.fish_trades SET status = 'cancelled' WHERE id = p_trade_id;
	RETURN jsonb_build_object('ok', TRUE, 'trade_id', p_trade_id);
END;
$$;

-- ---------------------------------------------------------------------------
-- RPC 7: Leaderboard query (FR-COM-005)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_get_leaderboard(
	p_scope TEXT DEFAULT 'global',
	p_metric TEXT DEFAULT 'level',
	p_limit INT DEFAULT 20
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_result JSONB;
BEGIN
	IF p_scope = 'friends' AND v_me IS NOT NULL THEN
		SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_result
		FROM (
			SELECT l.player_id, l.display_name, l.level, l.collection_pct, l.fishing_score,
				(l.player_id = v_me) AS is_player
			FROM public.leaderboard_view l
			WHERE l.player_id = v_me
				OR EXISTS (
					SELECT 1 FROM public.friendships f
					WHERE f.user_a = LEAST(v_me, l.player_id) AND f.user_b = GREATEST(v_me, l.player_id)
				)
			ORDER BY
				CASE WHEN p_metric = 'collection_pct' THEN l.collection_pct
					 WHEN p_metric = 'fishing_score' THEN l.fishing_score
					 ELSE l.level END DESC,
				l.display_name ASC
			LIMIT GREATEST(1, LEAST(100, p_limit))
		) t;
	ELSE
		SELECT COALESCE(jsonb_agg(row_to_json(t)), '[]'::jsonb) INTO v_result
		FROM (
			SELECT l.player_id, l.display_name, l.level, l.collection_pct, l.fishing_score,
				(l.player_id = v_me) AS is_player
			FROM public.leaderboard_view l
			ORDER BY
				CASE WHEN p_metric = 'collection_pct' THEN l.collection_pct
					 WHEN p_metric = 'fishing_score' THEN l.fishing_score
					 ELSE l.level END DESC,
				l.display_name ASC
			LIMIT GREATEST(1, LEAST(100, p_limit))
		) t;
	END IF;

	RETURN v_result;
END;
$$;

-- TapFish Store-Launch Migration 003: Account Deletion & Profile Provisioning
-- Compliant with Apple App Store Guideline 5.1.1(v) & Google Play Account Deletion policy.
-- Idempotent: safe to re-run.

-- ---------------------------------------------------------------------------
-- RPC 8: Ensure player_profile baseline exists for newly signed-in users
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_ensure_profile(
	p_display_name TEXT,
	p_friend_code TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
	v_me UUID := auth.uid();
	v_existing public.player_profile%ROWTYPE;
	v_clean_name TEXT;
	v_clean_code TEXT;
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	SELECT * INTO v_existing
	FROM public.player_profile
	WHERE player_id = v_me;

	IF FOUND THEN
		-- Guarantee companion singleton rows exist without overwriting progress.
		INSERT INTO public.player_settings (player_id)
		VALUES (v_me)
		ON CONFLICT (player_id) DO NOTHING;

		INSERT INTO public.equipped_loadout (player_id)
		VALUES (v_me)
		ON CONFLICT (player_id) DO NOTHING;

		INSERT INTO public.world_state (player_id)
		VALUES (v_me)
		ON CONFLICT (player_id) DO NOTHING;

		RETURN jsonb_build_object(
			'ok', TRUE,
			'player_id', v_existing.player_id,
			'display_name', v_existing.display_name,
			'friend_code', v_existing.friend_code,
			'created', FALSE
		);
	END IF;

	v_clean_name := LEFT(NULLIF(TRIM(COALESCE(p_display_name, '')), ''), 24);
	IF v_clean_name IS NULL THEN
		v_clean_name := 'Angler';
	END IF;

	v_clean_code := UPPER(LEFT(NULLIF(TRIM(COALESCE(p_friend_code, '')), ''), 16));
	IF v_clean_code IS NULL THEN
		v_clean_code := 'TF-' || UPPER(SUBSTRING(REPLACE(gen_random_uuid()::TEXT, '-', '') FROM 1 FOR 6));
	END IF;

	-- Handle rare friend_code collision cleanly.
	IF EXISTS (
		SELECT 1 FROM public.player_profile
		WHERE UPPER(friend_code) = v_clean_code
	) THEN
		v_clean_code := 'TF-' || UPPER(SUBSTRING(REPLACE(gen_random_uuid()::TEXT, '-', '') FROM 1 FOR 6));
	END IF;

	INSERT INTO public.player_profile (player_id, display_name, friend_code)
	VALUES (v_me, v_clean_name, v_clean_code)
	ON CONFLICT (player_id) DO NOTHING;

	INSERT INTO public.player_settings (player_id)
	VALUES (v_me)
	ON CONFLICT (player_id) DO NOTHING;

	INSERT INTO public.equipped_loadout (player_id)
	VALUES (v_me)
	ON CONFLICT (player_id) DO NOTHING;

	INSERT INTO public.world_state (player_id)
	VALUES (v_me)
	ON CONFLICT (player_id) DO NOTHING;

	SELECT * INTO v_existing
	FROM public.player_profile
	WHERE player_id = v_me;

	RETURN jsonb_build_object(
		'ok', TRUE,
		'player_id', v_existing.player_id,
		'display_name', v_existing.display_name,
		'friend_code', v_existing.friend_code,
		'created', TRUE
	);
END;
$$;

REVOKE ALL ON FUNCTION public.rpc_ensure_profile(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_ensure_profile(TEXT, TEXT) TO authenticated;

-- ---------------------------------------------------------------------------
-- RPC 9: Permanently delete the caller's data and auth.users account
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_delete_my_account()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
	v_me UUID := auth.uid();
BEGIN
	IF v_me IS NULL THEN
		RETURN jsonb_build_object('ok', FALSE, 'error', 'not_authenticated');
	END IF;

	-- Delete community & relational rows first.
	DELETE FROM public.fish_trades WHERE proposer_id = v_me OR receiver_id = v_me;
	DELETE FROM public.gifts WHERE sender_id = v_me OR receiver_id = v_me;
	DELETE FROM public.friendships WHERE user_a = v_me OR user_b = v_me;

	-- Delete player-owned game state rows.
	DELETE FROM public.world_state WHERE player_id = v_me;
	DELETE FROM public.achievement_progress WHERE player_id = v_me;
	DELETE FROM public.equipped_loadout WHERE player_id = v_me;
	DELETE FROM public.owned_item WHERE player_id = v_me;
	DELETE FROM public.fishdex_entry WHERE player_id = v_me;
	DELETE FROM public.inventory WHERE player_id = v_me;
	DELETE FROM public.player_settings WHERE player_id = v_me;
	DELETE FROM public.player_profile WHERE player_id = v_me;

	-- Permanently delete the Supabase Auth account row.
	DELETE FROM auth.users WHERE id = v_me;

	RETURN jsonb_build_object('ok', TRUE);
END;
$$;

REVOKE ALL ON FUNCTION public.rpc_delete_my_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_delete_my_account() TO authenticated;

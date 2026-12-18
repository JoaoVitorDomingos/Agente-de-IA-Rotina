
CREATE OR REPLACE FUNCTION private.qry_write_agent_memory(p_data jsonb)
RETURNS TABLE (
    weekly_log_id bigint,
    weekly_gaps_saved integer,
    traits_deactivated integer,
    traits_inserted integer
)
LANGUAGE plpgsql
AS $$
#variable_conflict use_column
DECLARE
    v_weekly_log_id bigint;
    v_week_end date;

    v_gap jsonb;
    v_keyword text;
    v_when_it_happened text;
    v_is_closed boolean;
    v_closing_action text;
    v_gap_id bigint;
    v_weekly_gap_id bigint;

    v_trait jsonb;
    v_trait_key text;
    v_description text;
    v_is_active boolean;
    v_end_reason text;

    v_rows integer;

    v_gaps_saved integer := 0;
    v_traits_deactivated integer := 0;
    v_traits_inserted integer := 0;
BEGIN
    IF p_data IS NULL THEN
        RAISE EXCEPTION 'O payload não pode ser NULL';
    END IF;

    -- 1. Salva ou atualiza o registro semanal
    INSERT INTO public.weekly_logs (
        week_start,
        week_end,
        resume,
        action_plan
    )
    VALUES (
        (p_data->>'week_start')::date,
        (p_data->>'week_end')::date,
        p_data->>'resume',
        p_data->>'action_plan'
    )
    ON CONFLICT (week_start, week_end) DO UPDATE
    SET
        resume = EXCLUDED.resume,
        action_plan = EXCLUDED.action_plan
    RETURNING id, week_end
    INTO v_weekly_log_id, v_week_end;

    -- 2. Processa os gaps da semana
    FOR v_gap IN
        SELECT value
        FROM jsonb_array_elements(
            COALESCE(p_data->'week_gaps', '[]'::jsonb)
        )
    LOOP
        v_keyword := lower(btrim(v_gap->>'keyword'));
        v_when_it_happened := v_gap->>'when_it_happened';
        v_is_closed := COALESCE(
            (v_gap->>'is_closed')::boolean,
            false
        );
        v_closing_action := NULLIF(
            btrim(v_gap->>'closing_action'),
            ''
        );

        IF COALESCE(v_keyword, '') = '' THEN
            CONTINUE;
        END IF;

        -- Cria o gap ou atualiza seu contexto.
        -- A ocorrência só será incrementada se a relação semanal for nova.
        INSERT INTO public.gaps (
            keyword,
            summary_when,
            occurrences,
            last_week_end,
            updated_at
        )
        VALUES (
            v_keyword,
            v_when_it_happened,
            0,
            v_week_end,
            now()
        )
        ON CONFLICT (keyword) DO UPDATE
        SET
            summary_when = CASE
                WHEN public.gaps.summary_when IS NULL
                     OR public.gaps.summary_when = ''
                    THEN EXCLUDED.summary_when
                WHEN EXCLUDED.summary_when IS NULL
                    THEN public.gaps.summary_when
                WHEN position(
                    EXCLUDED.summary_when
                    IN public.gaps.summary_when
                ) > 0
                    THEN public.gaps.summary_when
                ELSE public.gaps.summary_when
                     || ' | ' || EXCLUDED.summary_when
            END,
            updated_at = now()
        RETURNING id
        INTO v_gap_id;

        -- Tenta criar a relação entre a semana e o gap.
        INSERT INTO public.weekly_gaps (
            weekly_log_id,
            gap_id,
            when_it_happened,
            is_closed,
            closing_action
        )
        VALUES (
            v_weekly_log_id,
            v_gap_id,
            v_when_it_happened,
            v_is_closed,
            v_closing_action
        )
        ON CONFLICT (weekly_log_id, gap_id) DO NOTHING
        RETURNING id
        INTO v_weekly_gap_id;

        IF FOUND THEN
            -- Relação nova: incrementa a ocorrência apenas uma vez.
            UPDATE public.gaps
            SET
                occurrences = occurrences + 1,
                last_week_end = GREATEST(
                    last_week_end,
                    v_week_end
                ),
                updated_at = now()
            WHERE id = v_gap_id;
        ELSE
            -- Relação já existente: atualiza os dados sem incrementar.
            UPDATE public.weekly_gaps
            SET
                when_it_happened = v_when_it_happened,
                is_closed = v_is_closed,
                closing_action = v_closing_action
            WHERE weekly_log_id = v_weekly_log_id
              AND gap_id = v_gap_id;
        END IF;

        v_gaps_saved := v_gaps_saved + 1;
    END LOOP;

    -- 3. Processa os traits
    FOR v_trait IN
        SELECT value
        FROM jsonb_array_elements(
            COALESCE(p_data->'traits', '[]'::jsonb)
        )
    LOOP
        v_trait_key := lower(btrim(v_trait->>'trait_key'));
        v_description := btrim(v_trait->>'description');
        v_is_active := COALESCE(
            (v_trait->>'is_active')::boolean,
            true
        );
        v_end_reason := NULLIF(
            btrim(v_trait->>'end_reason'),
            ''
        );

        IF COALESCE(v_trait_key, '') = ''
           OR COALESCE(v_description, '') = '' THEN
            CONTINUE;
        END IF;

        IF v_is_active = false THEN
            -- Encerra o trait ativo, se existir.
            UPDATE public.user_traits ut
            SET
                is_active = false,
                ended_at = COALESCE(ut.ended_at, now()),
                end_reason = COALESCE(
                    v_end_reason,
                    ut.end_reason,
                    'Atualizado/encerrado em nova análise'
                ),
                updated_at = now()
            WHERE ut.trait_key = v_trait_key
              AND ut.is_active = true;

            GET DIAGNOSTICS v_rows = ROW_COUNT;
            v_traits_deactivated :=
                v_traits_deactivated + v_rows;

        ELSE
            -- Encerra versões anteriores com descrição diferente.
            UPDATE public.user_traits ut
            SET
                is_active = false,
                ended_at = COALESCE(ut.ended_at, now()),
                end_reason = COALESCE(
                    v_end_reason,
                    ut.end_reason,
                    'Descrição atualizada em nova análise'
                ),
                updated_at = now()
            WHERE ut.trait_key = v_trait_key
              AND ut.is_active = true
              AND ut.description IS DISTINCT FROM v_description;

            GET DIAGNOSTICS v_rows = ROW_COUNT;
            v_traits_deactivated :=
                v_traits_deactivated + v_rows;

            -- Insere apenas se ainda não existir a versão ativa.
            IF NOT EXISTS (
                SELECT 1
                FROM public.user_traits existing
                WHERE existing.trait_key = v_trait_key
                  AND existing.is_active = true
                  AND existing.description = v_description
            ) THEN
                INSERT INTO public.user_traits (
                    trait_key,
                    description,
                    is_active,
                    learned_at,
                    ended_at,
                    end_reason,
                    updated_at
                )
                VALUES (
                    v_trait_key,
                    v_description,
                    true,
                    now(),
                    NULL,
                    NULL,
                    now()
                );

                v_traits_inserted := v_traits_inserted + 1;
            END IF;
        END IF;
    END LOOP;

    -- 4. Retorna o resultado
    RETURN QUERY
    SELECT
        v_weekly_log_id,
        v_gaps_saved,
        v_traits_deactivated,
        v_traits_inserted;
END;
$$;

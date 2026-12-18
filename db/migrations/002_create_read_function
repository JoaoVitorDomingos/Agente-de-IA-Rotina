
CREATE SCHEMA IF NOT EXISTS private;

CREATE OR REPLACE FUNCTION private.qry_read_agent_memory()
RETURNS jsonb
LANGUAGE sql
STABLE
AS $function$

WITH recent_weeks AS (
    SELECT
        wl.id,
        wl.week_start,
        wl.week_end,
        wl.resume,
        wl.action_plan,
        COALESCE(
            json_agg(
                json_build_object(
                    'keyword', g.keyword,
                    'when_it_happened', wg.when_it_happened,
                    'is_closed', wg.is_closed,
                    'closing_action', wg.closing_action
                )
            ) FILTER (WHERE wg.id IS NOT NULL),
            '[]'::json
        ) AS week_gaps
    FROM public.weekly_logs wl
    LEFT JOIN public.weekly_gaps wg
        ON wg.weekly_log_id = wl.id
    LEFT JOIN public.gaps g
        ON g.id = wg.gap_id
    GROUP BY
        wl.id,
        wl.week_start,
        wl.week_end,
        wl.resume,
        wl.action_plan
    ORDER BY wl.week_end DESC
    LIMIT 2
),

top_gaps AS (
    SELECT
        keyword,
        summary_when,
        occurrences,
        last_week_end
    FROM public.gaps
    ORDER BY
        occurrences DESC,
        last_week_end DESC NULLS LAST
    LIMIT 10
),

active_traits AS (
    SELECT
        trait_key,
        description,
        learned_at
    FROM public.user_traits
    WHERE is_active = true
    ORDER BY learned_at DESC
)

SELECT jsonb_build_object(
    'recent_weeks',
    COALESCE(
        (SELECT jsonb_agg(to_jsonb(rw) ORDER BY rw.week_end DESC)
         FROM recent_weeks rw),
        '[]'::jsonb
    ),

    'top_gaps',
    COALESCE(
        (SELECT jsonb_agg(to_jsonb(tg))
         FROM top_gaps tg),
        '[]'::jsonb
    ),

    'active_traits',
    COALESCE(
        (SELECT jsonb_agg(to_jsonb(at))
         FROM active_traits at),
        '[]'::jsonb
    )
);

$function$;

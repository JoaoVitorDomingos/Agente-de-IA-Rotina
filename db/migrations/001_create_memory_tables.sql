-- 1. Histórico semanal, checkpoint (resume) e plano de ação
CREATE TABLE IF NOT EXISTS public.weekly_logs (
    id bigserial PRIMARY KEY,
    week_start date NOT NULL,
    week_end date NOT NULL,
    resume text NOT NULL,
    action_plan text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT weekly_logs_week_range_unique UNIQUE (week_start, week_end),
    CONSTRAINT weekly_logs_dates_check CHECK (week_end >= week_start)
);

-- 2. Catálogo único de brechas (evita duplicidade de escrita)
CREATE TABLE IF NOT EXISTS public.gaps (
    id bigserial PRIMARY KEY,
    keyword text NOT NULL,
    summary_when text,
    occurrences integer NOT NULL DEFAULT 1,
    last_week_end date,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT gaps_keyword_unique UNIQUE (keyword),
    CONSTRAINT gaps_occurrences_check CHECK (occurrences >= 0)
);

-- 3. Ocorrência da brecha em cada semana + vínculo com o que fechou a brecha
CREATE TABLE IF NOT EXISTS public.weekly_gaps (
    id bigserial PRIMARY KEY,
    weekly_log_id bigint NOT NULL REFERENCES public.weekly_logs(id) ON DELETE CASCADE,
    gap_id bigint NOT NULL REFERENCES public.gaps(id) ON DELETE RESTRICT,
    when_it_happened text NOT NULL,
    is_closed boolean NOT NULL DEFAULT false,
    closing_action text,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT weekly_gaps_log_gap_unique UNIQUE (weekly_log_id, gap_id)
);

-- 4. Características do usuário com histórico (sem apagar o passado)
CREATE TABLE IF NOT EXISTS public.user_traits (
    id bigserial PRIMARY KEY,
    trait_key text NOT NULL,
    description text NOT NULL,
    is_active boolean NOT NULL DEFAULT true,
    learned_at timestamptz NOT NULL DEFAULT now(),
    ended_at timestamptz,
    end_reason text,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_traits_active_dates_check CHECK (
        (is_active = true AND ended_at IS NULL) OR
        (is_active = false)
    )
);

-- Índices úteis para leitura rápida antes do agente e para histórico/perfil
CREATE INDEX IF NOT EXISTS idx_weekly_logs_week_end_desc
    ON public.weekly_logs (week_end DESC);

CREATE INDEX IF NOT EXISTS idx_gaps_occurrences_desc
    ON public.gaps (occurrences DESC, last_week_end DESC);

CREATE INDEX IF NOT EXISTS idx_weekly_gaps_weekly_log_id
    ON public.weekly_gaps (weekly_log_id);

CREATE INDEX IF NOT EXISTS idx_weekly_gaps_gap_id
    ON public.weekly_gaps (gap_id);

CREATE INDEX IF NOT EXISTS idx_user_traits_active
    ON public.user_traits (is_active, learned_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_traits_key
    ON public.user_traits (trait_key);
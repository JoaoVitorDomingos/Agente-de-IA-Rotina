CREATE OR REPLACE FUNCTION private.qry_test_read_agent_memory()
RETURNS jsonb
LANGUAGE sql
STABLE
AS $function$

SELECT jsonb_build_object(

    'recent_weeks',
    jsonb_build_array(

        jsonb_build_object(
            'id', 101,
            'week_start', '2026-12-07',
            'week_end', '2026-12-13',
            'resume',
            'A semana apresentou boa dedicação ao trabalho, mas houve dificuldade em manter consistência nos estudos e nos exercícios físicos. As atividades importantes foram realizadas, embora algumas tenham sido adiadas.',
            'action_plan',
            'Priorizar os estudos no início do dia, estabelecer horários fixos para exercícios e reduzir distrações durante os períodos de concentração.',
            'week_gaps',
            jsonb_build_array(
                jsonb_build_object(
                    'keyword', 'procrastinacao',
                    'when_it_happened', 'Adiamento dos estudos em três dias da semana.',
                    'is_closed', false,
                    'closing_action', null
                ),
                jsonb_build_object(
                    'keyword', 'atividade_fisica',
                    'when_it_happened', 'Dificuldade em cumprir os exercícios planejados.',
                    'is_closed', false,
                    'closing_action', null
                )
            )
        ),

        jsonb_build_object(
            'id', 100,
            'week_start', '2026-11-30',
            'week_end', '2026-12-06',
            'resume',
            'A semana anterior apresentou maior consistência na execução das tarefas. Houve melhora na organização, mas ainda existiram interrupções frequentes durante atividades que exigiam concentração.',
            'action_plan',
            'Manter o planejamento diário e estabelecer blocos de trabalho sem interrupções.',
            'week_gaps',
            jsonb_build_array(
                jsonb_build_object(
                    'keyword', 'distracoes',
                    'when_it_happened', 'Interrupções frequentes durante o trabalho.',
                    'is_closed', false,
                    'closing_action', null
                )
            )
        )

    ),

    'top_gaps',
    jsonb_build_array(

        jsonb_build_object(
            'keyword', 'procrastinacao',
            'summary_when', 'Adiamento recorrente de atividades importantes, especialmente estudos.',
            'occurrences', 5,
            'last_week_end', '2026-12-13'
        ),

        jsonb_build_object(
            'keyword', 'atividade_fisica',
            'summary_when', 'Dificuldade em manter a frequência de exercícios planejada.',
            'occurrences', 3,
            'last_week_end', '2026-12-13'
        ),

        jsonb_build_object(
            'keyword', 'distracoes',
            'summary_when', 'Interrupções durante atividades que exigem concentração.',
            'occurrences', 2,
            'last_week_end', '2026-12-06'
        )

    ),

    'active_traits',
    jsonb_build_array(

        jsonb_build_object(
            'trait_key', 'responsabilidade',
            'description', 'Demonstra comprometimento com responsabilidades profissionais e compromissos assumidos.',
            'learned_at', '2026-10-15'
        ),

        jsonb_build_object(
            'trait_key', 'busca_por_melhoria',
            'description', 'Demonstra interesse recorrente em identificar falhas e melhorar seus processos pessoais.',
            'learned_at', '2026-11-01'
        ),

        jsonb_build_object(
            'trait_key', 'dificuldade_de_consistencia',
            'description', 'Apresenta dificuldade em manter hábitos pessoais de maneira consistente ao longo das semanas.',
            'learned_at', '2026-12-01'
        )

    )

);

$function$;

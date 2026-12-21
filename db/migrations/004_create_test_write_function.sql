CREATE OR REPLACE FUNCTION private.qry_test_write_agent_memory(
    p_data jsonb
)
RETURNS TABLE (
    weekly_log_id bigint,
    weekly_gaps_saved integer,
    traits_deactivated integer,
    traits_inserted integer,
    rolled_back boolean
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_weekly_log_id bigint;
    v_weekly_gaps_saved integer;
    v_traits_deactivated integer;
    v_traits_inserted integer;
BEGIN

    BEGIN

        SELECT
            r.weekly_log_id,
            r.weekly_gaps_saved,
            r.traits_deactivated,
            r.traits_inserted
        INTO
            v_weekly_log_id,
            v_weekly_gaps_saved,
            v_traits_deactivated,
            v_traits_inserted
        FROM private.qry_write_agent_memory(p_data) r;

        -- Provoca rollback da subtransação
        RAISE EXCEPTION
            USING
                ERRCODE = 'ZX001',
                MESSAGE = 'CHRONUS_TEST_ROLLBACK';

    EXCEPTION
        WHEN SQLSTATE 'ZX001' THEN
            -- As alterações feitas dentro do bloco
            -- são revertidas automaticamente.
            NULL;
    END;

    RETURN QUERY
    SELECT
        v_weekly_log_id,
        v_weekly_gaps_saved,
        v_traits_deactivated,
        v_traits_inserted,
        true;

END;
$$;
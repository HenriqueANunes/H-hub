-- Sem volta pelo SQL: a data em claro só sai decifrando com a chave, no Go.
DO $$
BEGIN
    RAISE EXCEPTION '0006 é irreversível: restaure o backup anterior à cifra das datas';
END
$$;

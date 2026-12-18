-- Sem volta pelo SQL: o texto em claro só sai decifrando com a chave, no Go.
-- Pra reverter de verdade, restaurar o dump feito antes do deploy.
DO $$
BEGIN
    RAISE EXCEPTION '0004 é irreversível: restaure o backup anterior à cifra';
END
$$;

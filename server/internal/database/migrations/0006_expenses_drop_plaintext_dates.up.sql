-- Some a data em claro. Como na 0004: NOT NULL antes do DROP, numa transação,
-- então linha sem cifrar faz a migration falhar inteira em vez de perder a data.
BEGIN;

ALTER TABLE expenses
    ALTER COLUMN date_start_enc SET NOT NULL,
    ALTER COLUMN date_end_enc   SET NOT NULL;

ALTER TABLE expenses
    DROP COLUMN date_start,
    DROP COLUMN date_end;

COMMIT;

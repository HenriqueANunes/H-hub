-- Segunda metade: some o texto em claro. O SET NOT NULL vem antes do DROP e tudo
-- roda numa transação, então se sobrar alguma linha sem cifrar a migration falha
-- inteira em vez de apagar o dado.
BEGIN;

ALTER TABLE expenses
    ALTER COLUMN name_enc  SET NOT NULL,
    ALTER COLUMN value_enc SET NOT NULL;

ALTER TABLE expenses
    DROP COLUMN name,
    DROP COLUMN value_cents;

COMMIT;

ALTER TABLE expenses
    DROP COLUMN IF EXISTS name_enc,
    DROP COLUMN IF EXISTS value_enc;

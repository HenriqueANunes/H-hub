ALTER TABLE expenses
    DROP COLUMN IF EXISTS date_start_enc,
    DROP COLUMN IF EXISTS date_end_enc;

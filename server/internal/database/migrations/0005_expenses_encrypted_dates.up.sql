-- Datas também cifradas (mesmo esquema da 0003/0004). Colunas novas vazias; o Go
-- (expenses.EncryptPlaintextDatesHook) preenche entre esta migration e a 0006.
-- Data nula também vira blob, então as colunas novas nunca ficam NULL.
ALTER TABLE expenses
    ADD COLUMN date_start_enc bytea,
    ADD COLUMN date_end_enc   bytea;

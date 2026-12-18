-- Primeira metade da cifra no servidor: colunas novas, ainda vazias. Quem as
-- preenche é o Go (expenses.EncryptPlaintextRows), que roda entre esta migration
-- e a 0004 — SQL não tem a chave. Ver database.Migrate.
ALTER TABLE expenses
    ADD COLUMN name_enc  bytea,
    ADD COLUMN value_enc bytea;

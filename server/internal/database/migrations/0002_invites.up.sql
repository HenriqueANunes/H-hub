-- Cadastro só por convite. O código em si nunca é guardado: só o SHA-256 dele,
-- então um dump do banco não entrega convite usável.
CREATE TABLE invites (
    id          bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code_hash   text        NOT NULL UNIQUE,
    note        text        NOT NULL DEFAULT '',
    expires_at  timestamptz NOT NULL,
    used_at     timestamptz,
    used_by     bigint      REFERENCES users (id) ON DELETE SET NULL,
    created_at  timestamptz NOT NULL DEFAULT now()
);

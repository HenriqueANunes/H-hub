package expenses

import (
	"context"
	"fmt"
	"log"

	"hhub/internal/database"
	"hhub/internal/fieldcrypt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// EncryptPlaintextHook cifra as despesas gravadas antes da cifra no servidor. Roda
// entre a migration 0003 (cria name_enc/value_enc) e a 0004 (apaga name e
// value_cents), que só passa se nenhuma linha ficou sem cifrar.
func EncryptPlaintextHook(pool *pgxpool.Pool, keys *fieldcrypt.Keyring) database.Hook {
	return database.Hook{
		After: 3,
		Run: func(ctx context.Context) error {
			n, err := EncryptPlaintextRows(ctx, pool, keys)
			if err != nil {
				return err
			}
			if n > 0 {
				log.Printf("expenses: %d despesas antigas cifradas", n)
			}
			return nil
		},
	}
}

// EncryptPlaintextRows preenche name_enc/value_enc das linhas que ainda não têm,
// a partir das colunas em claro. Tudo numa transação, com as linhas travadas
// (FOR UPDATE): ou cifra todas, ou nenhuma. Idempotente — linha já cifrada não
// entra no SELECT. Só faz sentido com o banco exatamente na versão 3.
func EncryptPlaintextRows(ctx context.Context, pool *pgxpool.Pool, keys *fieldcrypt.Keyring) (int, error) {
	repo := &Repository{keys: keys}

	tx, err := pool.Begin(ctx)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback(ctx) // no-op depois do Commit

	rows, err := tx.Query(ctx,
		`SELECT id, user_id, name, value_cents
		   FROM expenses
		  WHERE name_enc IS NULL OR value_enc IS NULL
		  ORDER BY id
		    FOR UPDATE`)
	if err != nil {
		return 0, fmt.Errorf("select plaintext expenses: %w", err)
	}
	pending, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (Expense, error) {
		var e Expense
		err := row.Scan(&e.ID, &e.UserID, &e.Name, &e.ValueCents)
		return e, err
	})
	if err != nil {
		return 0, fmt.Errorf("read plaintext expenses: %w", err)
	}

	for _, e := range pending {
		name, value, err := repo.seal(e)
		if err != nil {
			return 0, err
		}
		if _, err := tx.Exec(ctx,
			`UPDATE expenses SET name_enc = $1, value_enc = $2 WHERE id = $3`,
			name, value, e.ID,
		); err != nil {
			return 0, fmt.Errorf("encrypt expense %d: %w", e.ID, err)
		}
	}

	if err := tx.Commit(ctx); err != nil {
		return 0, fmt.Errorf("commit encrypted expenses: %w", err)
	}
	return len(pending), nil
}

package expenses

import (
	"context"
	"fmt"
	"log"
	"time"

	"hhub/internal/database"
	"hhub/internal/fieldcrypt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// MigrationHooks são os passos em Go que cifram o que foi gravado em claro antes
// de cada etapa da cifra no servidor. O main passa todos ao database.Migrate; cada
// um só roda se o banco estiver exatamente na versão dele.
//
//	0003 cria name_enc/value_enc       → hook cifra nome e valor → 0004 apaga name/value_cents
//	0005 cria date_start_enc/date_end_enc → hook cifra as datas   → 0006 apaga date_start/date_end
//
// A 0004 e a 0006 só passam se nenhuma linha ficou sem cifrar.
func MigrationHooks(pool *pgxpool.Pool, keys *fieldcrypt.Keyring) []database.Hook {
	return []database.Hook{
		EncryptPlaintextHook(pool, keys),
		EncryptPlaintextDatesHook(pool, keys),
	}
}

// EncryptPlaintextHook cifra nome e valor (entre a 0003 e a 0004).
func EncryptPlaintextHook(pool *pgxpool.Pool, keys *fieldcrypt.Keyring) database.Hook {
	return database.Hook{After: 3, Run: func(ctx context.Context) error {
		return logged("nome e valor", func() (int, error) { return EncryptPlaintextRows(ctx, pool, keys) })
	}}
}

// EncryptPlaintextDatesHook cifra as datas (entre a 0005 e a 0006).
func EncryptPlaintextDatesHook(pool *pgxpool.Pool, keys *fieldcrypt.Keyring) database.Hook {
	return database.Hook{After: 5, Run: func(ctx context.Context) error {
		return logged("datas", func() (int, error) { return EncryptPlaintextDates(ctx, pool, keys) })
	}}
}

func logged(what string, run func() (int, error)) error {
	n, err := run()
	if err != nil {
		return err
	}
	if n > 0 {
		log.Printf("expenses: %s de %d despesas antigas cifrados", what, n)
	}
	return nil
}

// EncryptPlaintextRows preenche name_enc/value_enc das linhas que ainda não têm,
// a partir das colunas em claro. Só faz sentido com o banco na versão 3.
func EncryptPlaintextRows(ctx context.Context, pool *pgxpool.Pool, keys *fieldcrypt.Keyring) (int, error) {
	repo := &Repository{keys: keys}
	return backfill(ctx, pool,
		`SELECT id, user_id, name, value_cents
		   FROM expenses
		  WHERE name_enc IS NULL OR value_enc IS NULL
		  ORDER BY id
		    FOR UPDATE`,
		func(row pgx.CollectableRow) (Expense, error) {
			var e Expense
			return e, row.Scan(&e.ID, &e.UserID, &e.Name, &e.ValueCents)
		},
		func(tx pgx.Tx, e Expense) error {
			s, err := repo.seal(e)
			if err != nil {
				return err
			}
			_, err = tx.Exec(ctx, `UPDATE expenses SET name_enc = $1, value_enc = $2 WHERE id = $3`,
				s.name, s.value, e.ID)
			return err
		},
	)
}

// EncryptPlaintextDates preenche date_start_enc/date_end_enc a partir das datas
// em claro (nula também é cifrada). Só faz sentido com o banco na versão 5.
func EncryptPlaintextDates(ctx context.Context, pool *pgxpool.Pool, keys *fieldcrypt.Keyring) (int, error) {
	repo := &Repository{keys: keys}
	return backfill(ctx, pool,
		`SELECT id, user_id, date_start, date_end
		   FROM expenses
		  WHERE date_start_enc IS NULL OR date_end_enc IS NULL
		  ORDER BY id
		    FOR UPDATE`,
		func(row pgx.CollectableRow) (Expense, error) {
			var e Expense
			var start, end *time.Time
			err := row.Scan(&e.ID, &e.UserID, &start, &end)
			e.DateStart, e.DateEnd = start, end
			return e, err
		},
		func(tx pgx.Tx, e Expense) error {
			start, end, err := repo.sealDates(e)
			if err != nil {
				return err
			}
			_, err = tx.Exec(ctx, `UPDATE expenses SET date_start_enc = $1, date_end_enc = $2 WHERE id = $3`,
				start, end, e.ID)
			return err
		},
	)
}

// backfill lê as linhas pendentes e grava cada uma cifrada, tudo numa transação
// com as linhas travadas (FOR UPDATE no SELECT): ou cifra todas, ou nenhuma.
// Idempotente — linha já cifrada não entra no SELECT.
func backfill(
	ctx context.Context, pool *pgxpool.Pool, query string,
	scan pgx.RowToFunc[Expense], write func(pgx.Tx, Expense) error,
) (int, error) {
	tx, err := pool.Begin(ctx)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback(ctx) // no-op depois do Commit

	rows, err := tx.Query(ctx, query)
	if err != nil {
		return 0, fmt.Errorf("select plaintext expenses: %w", err)
	}
	pending, err := pgx.CollectRows(rows, scan)
	if err != nil {
		return 0, fmt.Errorf("read plaintext expenses: %w", err)
	}
	for _, e := range pending {
		if err := write(tx, e); err != nil {
			return 0, fmt.Errorf("encrypt expense %d: %w", e.ID, err)
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return 0, fmt.Errorf("commit encrypted expenses: %w", err)
	}
	return len(pending), nil
}

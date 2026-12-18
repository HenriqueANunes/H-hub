package expenses

import (
	"context"
	"errors"
	"fmt"
	"time"

	"hhub/internal/fieldcrypt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// colunas listadas em todos os SELECT/RETURNING, na ordem em que scanExpense lê.
const expenseColumns = `id, user_id, name_enc, value_enc, date_start, date_end, type, is_credit`

// Nome e valor vão cifrados (fieldcrypt): no banco só existem name_enc e
// value_enc. Datas, tipo e cartão ficam em claro — pouco dizem sem o nome e o
// valor, e mantêm o filtro de vigência no SQL.
const (
	fieldName  = "expenses.name"
	fieldValue = "expenses.value"
)

type Repository struct {
	pool *pgxpool.Pool
	keys *fieldcrypt.Keyring
}

func NewRepository(pool *pgxpool.Pool, keys *fieldcrypt.Keyring) *Repository {
	return &Repository{pool: pool, keys: keys}
}

// seal cifra os campos sensíveis, amarrados ao dono (ver fieldcrypt.AAD).
func (r *Repository) seal(e Expense) (name, value []byte, err error) {
	if name, err = r.keys.SealString(e.Name, fieldcrypt.AAD(fieldName, e.UserID)); err != nil {
		return nil, nil, fmt.Errorf("seal name: %w", err)
	}
	if value, err = r.keys.SealInt64(e.ValueCents, fieldcrypt.AAD(fieldValue, e.UserID)); err != nil {
		return nil, nil, fmt.Errorf("seal value: %w", err)
	}
	return name, value, nil
}

func (r *Repository) Create(ctx context.Context, expense Expense) (int64, error) {
	name, value, err := r.seal(expense)
	if err != nil {
		return 0, err
	}
	var id int64
	err = r.pool.QueryRow(ctx,
		`INSERT INTO expenses (user_id, name_enc, value_enc, date_start, date_end, type, is_credit)
		 VALUES ($1, $2, $3, $4, $5, $6, $7)
		 RETURNING id`,
		expense.UserID, name, value, expense.DateStart, expense.DateEnd, expense.Type,
		expense.IsCredit,
	).Scan(&id)
	if err != nil {
		return 0, fmt.Errorf("create expense: %w", err)
	}
	return id, nil
}

// List devolve as despesas do usuário. Quando activeAt não é nil, só entram as
// vigentes naquele instante (data nula = vigência aberta daquele lado).
func (r *Repository) List(ctx context.Context, userID int64, activeAt *time.Time) ([]Expense, error) {
	var expenses []Expense
	rows, err := r.pool.Query(ctx,
		`SELECT `+expenseColumns+`
		FROM expenses
		WHERE user_id = $1
		  AND (
		   $2::date IS NULL
		   OR ((date_start <= $2 OR date_start IS NULL) AND (date_end >= $2 OR date_end IS NULL))
		  )
		ORDER BY id`,
		userID, activeAt,
	)
	if err != nil {
		return nil, fmt.Errorf("list expenses: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		e, err := r.scanExpense(rows)
		if err != nil {
			return nil, fmt.Errorf("scan expenses: %w", err)
		}
		expenses = append(expenses, e)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterating expenses: %w", err)
	}
	return expenses, nil
}

func (r *Repository) GetByID(ctx context.Context, userID, id int64) (Expense, error) {
	e, err := r.scanExpense(r.pool.QueryRow(ctx,
		`SELECT `+expenseColumns+`
		 FROM expenses
		 WHERE id = $1 AND user_id = $2`,
		id, userID,
	))
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Expense{}, ErrNotFound
		}
		return Expense{}, fmt.Errorf("get expense: %w", err)
	}
	return e, nil
}

// Update sobrescreve todos os campos editáveis da despesa (PUT, não PATCH).
func (r *Repository) Update(ctx context.Context, expense Expense) (Expense, error) {
	name, value, err := r.seal(expense)
	if err != nil {
		return Expense{}, err
	}
	e, err := r.scanExpense(r.pool.QueryRow(ctx,
		`UPDATE expenses
		 SET name_enc = $1, value_enc = $2, date_start = $3, date_end = $4, type = $5, is_credit = $6
		 WHERE id = $7 AND user_id = $8
		 RETURNING `+expenseColumns,
		name, value, expense.DateStart, expense.DateEnd, expense.Type,
		expense.IsCredit, expense.ID, expense.UserID,
	))
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return Expense{}, ErrNotFound
		}
		return Expense{}, fmt.Errorf("update expense: %w", err)
	}
	return e, nil
}

func (r *Repository) Delete(ctx context.Context, userID, id int64) error {
	tag, err := r.pool.Exec(ctx,
		`DELETE FROM expenses WHERE id = $1 AND user_id = $2`,
		id, userID,
	)
	if err != nil {
		return fmt.Errorf("delete expense: %w", err)
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

// scanRow é o que pgx.Row e pgx.Rows têm em comum, para Scan servir aos dois.
type scanRow interface {
	Scan(dest ...any) error
}

// scanExpense lê uma linha e decifra nome e valor. Falha de decifragem é erro
// (vira 500): chave errada ou dado adulterado não pode passar como despesa vazia.
func (r *Repository) scanExpense(row scanRow) (Expense, error) {
	var e Expense
	var name, value []byte
	err := row.Scan(
		&e.ID,
		&e.UserID,
		&name,
		&value,
		&e.DateStart,
		&e.DateEnd,
		&e.Type,
		&e.IsCredit,
	)
	if err != nil {
		return Expense{}, err
	}
	if e.Name, err = r.keys.OpenString(name, fieldcrypt.AAD(fieldName, e.UserID)); err != nil {
		return Expense{}, fmt.Errorf("open name of expense %d: %w", e.ID, err)
	}
	if e.ValueCents, err = r.keys.OpenInt64(value, fieldcrypt.AAD(fieldValue, e.UserID)); err != nil {
		return Expense{}, fmt.Errorf("open value of expense %d: %w", e.ID, err)
	}
	return e, nil
}

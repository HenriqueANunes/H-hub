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
const expenseColumns = `id, user_id, name_enc, value_enc, date_start_enc, date_end_enc, type, is_credit`

// Nome, valor e datas vão cifrados (fieldcrypt). Tipo e cartão ficam em claro.
// Com as datas cifradas, o filtro de vigência é no Go (ver List), não no SQL.
const (
	fieldName      = "expenses.name"
	fieldValue     = "expenses.value"
	fieldDateStart = "expenses.date_start"
	fieldDateEnd   = "expenses.date_end"
)

type Repository struct {
	pool *pgxpool.Pool
	keys *fieldcrypt.Keyring
}

func NewRepository(pool *pgxpool.Pool, keys *fieldcrypt.Keyring) *Repository {
	return &Repository{pool: pool, keys: keys}
}

// sealedExpense são os campos cifrados de uma despesa, prontos pro INSERT/UPDATE.
type sealedExpense struct {
	name, value, dateStart, dateEnd []byte
}

// seal cifra os campos sensíveis, amarrados ao dono (ver fieldcrypt.AAD).
func (r *Repository) seal(e Expense) (s sealedExpense, err error) {
	if s.name, err = r.keys.SealString(e.Name, fieldcrypt.AAD(fieldName, e.UserID)); err != nil {
		return s, fmt.Errorf("seal name: %w", err)
	}
	if s.value, err = r.keys.SealInt64(e.ValueCents, fieldcrypt.AAD(fieldValue, e.UserID)); err != nil {
		return s, fmt.Errorf("seal value: %w", err)
	}
	if s.dateStart, s.dateEnd, err = r.sealDates(e); err != nil {
		return s, err
	}
	return s, nil
}

func (r *Repository) sealDates(e Expense) (start, end []byte, err error) {
	if start, err = r.keys.SealDate(e.DateStart, fieldcrypt.AAD(fieldDateStart, e.UserID)); err != nil {
		return nil, nil, fmt.Errorf("seal date_start: %w", err)
	}
	if end, err = r.keys.SealDate(e.DateEnd, fieldcrypt.AAD(fieldDateEnd, e.UserID)); err != nil {
		return nil, nil, fmt.Errorf("seal date_end: %w", err)
	}
	return start, end, nil
}

func (r *Repository) Create(ctx context.Context, expense Expense) (int64, error) {
	s, err := r.seal(expense)
	if err != nil {
		return 0, err
	}
	var id int64
	err = r.pool.QueryRow(ctx,
		`INSERT INTO expenses (user_id, name_enc, value_enc, date_start_enc, date_end_enc, type, is_credit)
		 VALUES ($1, $2, $3, $4, $5, $6, $7)
		 RETURNING id`,
		expense.UserID, s.name, s.value, s.dateStart, s.dateEnd, expense.Type, expense.IsCredit,
	).Scan(&id)
	if err != nil {
		return 0, fmt.Errorf("create expense: %w", err)
	}
	return id, nil
}

// List devolve as despesas do usuário. Quando activeAt não é nil, só entram as
// vigentes naquele dia (ver activeOn). O filtro é depois de decifrar — o banco
// devolve todas as despesas do usuário, o que é pouco pra uma pessoa.
func (r *Repository) List(ctx context.Context, userID int64, activeAt *time.Time) ([]Expense, error) {
	var expenses []Expense
	rows, err := r.pool.Query(ctx,
		`SELECT `+expenseColumns+`
		   FROM expenses
		  WHERE user_id = $1
		  ORDER BY id`,
		userID,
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
		if activeAt != nil && !activeOn(e, *activeAt) {
			continue
		}
		expenses = append(expenses, e)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterating expenses: %w", err)
	}
	return expenses, nil
}

// activeOn diz se a despesa vale no dia de at: começa até esse dia e termina
// nele ou depois; data nula é vigência aberta daquele lado. Vale o dia do
// calendário de at no fuso dele — por isso o Service passa localNow(), no
// horário de Brasília, e não o time.Now() do container (UTC).
func activeOn(e Expense, at time.Time) bool {
	day := time.Date(at.Year(), at.Month(), at.Day(), 0, 0, 0, 0, time.UTC)
	if e.DateStart != nil && e.DateStart.After(day) {
		return false
	}
	if e.DateEnd != nil && e.DateEnd.Before(day) {
		return false
	}
	return true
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
	s, err := r.seal(expense)
	if err != nil {
		return Expense{}, err
	}
	e, err := r.scanExpense(r.pool.QueryRow(ctx,
		`UPDATE expenses
		 SET name_enc = $1, value_enc = $2, date_start_enc = $3, date_end_enc = $4, type = $5, is_credit = $6
		 WHERE id = $7 AND user_id = $8
		 RETURNING `+expenseColumns,
		s.name, s.value, s.dateStart, s.dateEnd, expense.Type,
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

// scanExpense lê uma linha e decifra os campos. Falha de decifragem é erro
// (vira 500): chave errada ou dado adulterado não pode passar como despesa vazia.
func (r *Repository) scanExpense(row scanRow) (Expense, error) {
	var e Expense
	var name, value, dateStart, dateEnd []byte
	err := row.Scan(
		&e.ID,
		&e.UserID,
		&name,
		&value,
		&dateStart,
		&dateEnd,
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
	if e.DateStart, err = r.keys.OpenDate(dateStart, fieldcrypt.AAD(fieldDateStart, e.UserID)); err != nil {
		return Expense{}, fmt.Errorf("open date_start of expense %d: %w", e.ID, err)
	}
	if e.DateEnd, err = r.keys.OpenDate(dateEnd, fieldcrypt.AAD(fieldDateEnd, e.UserID)); err != nil {
		return Expense{}, fmt.Errorf("open date_end of expense %d: %w", e.ID, err)
	}
	return e, nil
}

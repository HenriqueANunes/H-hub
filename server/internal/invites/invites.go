// Package invites cuida dos códigos de convite que liberam o cadastro.
//
// Só o dono do servidor gera convite, pelo subcomando `hhub invite` (ver
// invite_cli.go na raiz). O consumo acontece no cadastro, dentro da transação
// que cria o usuário (auth.Repository.CreateWithInvite).
package invites

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// ErrNotFound: não existe convite pendente com esse id (nunca existiu, ou já foi usado).
var ErrNotFound = errors.New("invite not found")

// Invite é o que dá pra mostrar de um convite. O código não está aqui: depois
// de gerado ele só existe na saída do comando.
type Invite struct {
	ID        int64
	Note      string
	ExpiresAt time.Time
	UsedAt    *time.Time
	UsedBy    *int64
	CreatedAt time.Time
}

// NewCode gera um código de 128 bits aleatórios, em base32 (26 caracteres A-Z/2-7).
func NewCode() string {
	return rand.Text()
}

// Normalize tira o que a pessoa costuma colar junto — espaços, hífens, caixa
// baixa — para o código bater com o que foi gerado.
func Normalize(code string) string {
	code = strings.ToUpper(code)
	return strings.Map(func(r rune) rune {
		if r == ' ' || r == '-' || r == '\t' || r == '\n' || r == '\r' {
			return -1
		}
		return r
	}, code)
}

// Hash é o que vai pro banco. SHA-256 sem sal basta: o código já tem 128 bits
// de entropia, não tem dicionário pra atacar.
func Hash(code string) string {
	sum := sha256.Sum256([]byte(Normalize(code)))
	return hex.EncodeToString(sum[:])
}

type Repository struct {
	pool *pgxpool.Pool
}

func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{pool: pool}
}

// Create gera um convite novo e devolve o código em claro — única vez que ele aparece.
func (r *Repository) Create(ctx context.Context, note string, ttl time.Duration) (string, Invite, error) {
	code := NewCode()
	inv := Invite{Note: note}
	err := r.pool.QueryRow(ctx,
		`INSERT INTO invites (code_hash, note, expires_at)
		 VALUES ($1, $2, $3)
		 RETURNING id, expires_at, created_at`,
		Hash(code), note, time.Now().Add(ttl),
	).Scan(&inv.ID, &inv.ExpiresAt, &inv.CreatedAt)
	if err != nil {
		return "", Invite{}, fmt.Errorf("create invite: %w", err)
	}
	return code, inv, nil
}

// List devolve todos os convites, do mais novo pro mais velho.
func (r *Repository) List(ctx context.Context) ([]Invite, error) {
	rows, err := r.pool.Query(ctx,
		`SELECT id, note, expires_at, used_at, used_by, created_at
		 FROM invites
		 ORDER BY created_at DESC, id DESC`)
	if err != nil {
		return nil, fmt.Errorf("list invites: %w", err)
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (Invite, error) {
		var inv Invite
		err := row.Scan(&inv.ID, &inv.Note, &inv.ExpiresAt, &inv.UsedAt, &inv.UsedBy, &inv.CreatedAt)
		return inv, err
	})
}

// Revoke apaga um convite ainda não usado. Os usados ficam, como histórico de
// quem entrou por qual convite.
func (r *Repository) Revoke(ctx context.Context, id int64) error {
	tag, err := r.pool.Exec(ctx, `DELETE FROM invites WHERE id = $1 AND used_at IS NULL`, id)
	if err != nil {
		return fmt.Errorf("revoke invite: %w", err)
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

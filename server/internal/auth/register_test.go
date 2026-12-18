package auth

// Testes de integração do cadastro por convite. Precisam de um Postgres
// descartável — NUNCA o banco do servidor, porque cada teste apaga tudo:
//
//	docker run -d --rm --name hhub-test-pg -e POSTGRES_PASSWORD=test \
//	  -e POSTGRES_DB=hhub_test -p 127.0.0.1:55432:5432 postgres:17-alpine
//	TEST_DATABASE_DSN=postgres://postgres:test@127.0.0.1:55432/hhub_test go test ./...
//
// Sem TEST_DATABASE_DSN eles são pulados.

import (
	"context"
	"errors"
	"os"
	"sync"
	"testing"
	"time"

	"hhub/internal/database"
	"hhub/internal/invites"

	"github.com/jackc/pgx/v5/pgxpool"
)

func testPool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	dsn := os.Getenv("TEST_DATABASE_DSN")
	if dsn == "" {
		t.Skip("TEST_DATABASE_DSN não definido")
	}
	ctx := context.Background()
	pool, err := database.Connect(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	if err := database.Migrate(pool); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `TRUNCATE invites, expenses, users RESTART IDENTITY CASCADE`); err != nil {
		t.Fatal(err)
	}
	return pool
}

func newInvite(t *testing.T, pool *pgxpool.Pool, ttl time.Duration) string {
	t.Helper()
	code, _, err := invites.NewRepository(pool).Create(context.Background(), "teste", ttl)
	if err != nil {
		t.Fatal(err)
	}
	return code
}

func inviteState(t *testing.T, pool *pgxpool.Pool, code string) (used bool, usedBy *int64) {
	t.Helper()
	var usedAt *time.Time
	err := pool.QueryRow(context.Background(),
		`SELECT used_at, used_by FROM invites WHERE code_hash = $1`, invites.Hash(code),
	).Scan(&usedAt, &usedBy)
	if err != nil {
		t.Fatal(err)
	}
	return usedAt != nil, usedBy
}

func newTestService(pool *pgxpool.Pool) *Service {
	return NewService(NewRepository(pool), NewTokenIssuer("segredo-de-teste", time.Hour))
}

func TestRegisterWithValidInvite(t *testing.T) {
	pool := testPool(t)
	svc := newTestService(pool)
	code := newInvite(t, pool, time.Hour)

	// Colado com hífen e em minúscula também tem que valer.
	messy := code[:5] + "-" + code[5:]
	user, err := svc.Register(context.Background(), "Ana", "Ana@Exemplo.com ", "senha-boa-123", " "+messy+" ")
	if err != nil {
		t.Fatalf("Register: %v", err)
	}
	if user.Email != "ana@exemplo.com" {
		t.Errorf("email = %q", user.Email)
	}

	used, usedBy := inviteState(t, pool, code)
	if !used || usedBy == nil || *usedBy != user.ID {
		t.Errorf("convite não ficou ligado ao usuário: used=%v usedBy=%v", used, usedBy)
	}

	if _, _, err := svc.Login(context.Background(), "ana@exemplo.com", "senha-boa-123"); err != nil {
		t.Errorf("login depois do cadastro: %v", err)
	}
}

func TestRegisterRejectsBadInvites(t *testing.T) {
	pool := testPool(t)
	svc := newTestService(pool)
	ctx := context.Background()

	used := newInvite(t, pool, time.Hour)
	if _, err := svc.Register(ctx, "Primeiro", "a@x.com", "12345678", used); err != nil {
		t.Fatal(err)
	}
	expired := newInvite(t, pool, -time.Minute)

	for name, code := range map[string]string{
		"inexistente": invites.NewCode(),
		"já usado":    used,
		"vencido":     expired,
	} {
		_, err := svc.Register(ctx, "X", name+"@x.com", "12345678", code)
		if !errors.Is(err, ErrInvalidInvite) {
			t.Errorf("%s: err = %v, esperava ErrInvalidInvite", name, err)
		}
	}

	var users int
	pool.QueryRow(ctx, `SELECT count(*) FROM users`).Scan(&users)
	if users != 1 {
		t.Errorf("%d usuários, esperava só o primeiro", users)
	}
}

func TestRegisterEmailTakenKeepsInvite(t *testing.T) {
	pool := testPool(t)
	svc := newTestService(pool)
	ctx := context.Background()

	if _, err := svc.Register(ctx, "Ana", "ana@x.com", "12345678", newInvite(t, pool, time.Hour)); err != nil {
		t.Fatal(err)
	}

	code := newInvite(t, pool, time.Hour)
	_, err := svc.Register(ctx, "Outra Ana", "ANA@x.com", "12345678", code)
	if !errors.Is(err, ErrEmailTaken) {
		t.Fatalf("err = %v, esperava ErrEmailTaken", err)
	}
	if used, _ := inviteState(t, pool, code); used {
		t.Fatal("convite foi gasto num cadastro que falhou")
	}

	// O mesmo convite ainda serve pra um e-mail livre.
	if _, err := svc.Register(ctx, "Bia", "bia@x.com", "12345678", code); err != nil {
		t.Fatalf("convite devolvido não funcionou: %v", err)
	}
}

func TestRegisterSameInviteConcurrently(t *testing.T) {
	pool := testPool(t)
	svc := newTestService(pool)
	code := newInvite(t, pool, time.Hour)

	const n = 5
	var wg sync.WaitGroup
	errs := make([]error, n)
	for i := range n {
		wg.Go(func() {
			_, errs[i] = svc.Register(context.Background(), "X", string(rune('a'+i))+"@x.com", "12345678", code)
		})
	}
	wg.Wait()

	ok := 0
	for _, err := range errs {
		switch {
		case err == nil:
			ok++
		case !errors.Is(err, ErrInvalidInvite):
			t.Errorf("erro inesperado: %v", err)
		}
	}
	if ok != 1 {
		t.Fatalf("%d cadastros passaram com o mesmo convite, esperava 1", ok)
	}
}

func TestRevokeOnlyPending(t *testing.T) {
	pool := testPool(t)
	svc := newTestService(pool)
	repo := invites.NewRepository(pool)
	ctx := context.Background()

	pending := newInvite(t, pool, time.Hour)
	usedCode := newInvite(t, pool, time.Hour)
	if _, err := svc.Register(ctx, "Ana", "ana@x.com", "12345678", usedCode); err != nil {
		t.Fatal(err)
	}

	list, err := repo.List(ctx)
	if err != nil || len(list) != 2 {
		t.Fatalf("List: %v (%d convites)", err, len(list))
	}
	ids := map[bool]int64{}
	for _, inv := range list {
		ids[inv.UsedAt != nil] = inv.ID
	}

	if err := repo.Revoke(ctx, ids[true]); !errors.Is(err, invites.ErrNotFound) {
		t.Errorf("revogar usado: err = %v, esperava ErrNotFound", err)
	}
	if err := repo.Revoke(ctx, ids[false]); err != nil {
		t.Errorf("revogar pendente: %v", err)
	}
	if _, err := svc.Register(ctx, "Bia", "bia@x.com", "12345678", pending); !errors.Is(err, ErrInvalidInvite) {
		t.Errorf("convite revogado ainda funciona: %v", err)
	}
}

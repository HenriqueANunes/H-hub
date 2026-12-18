package expenses

// Testes de integração da cifra no servidor. Precisam de um Postgres descartável
// (o mesmo do README); cada teste cria e apaga um banco próprio, pra não brigar
// com os testes do auth rodando em paralelo:
//
//	TEST_DATABASE_DSN=postgres://postgres:test@127.0.0.1:55432/hhub_test go test ./...

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"os"
	"strings"
	"testing"
	"time"

	"hhub/internal/database"
	"hhub/internal/fieldcrypt"

	"github.com/jackc/pgx/v5/pgxpool"
)

// freshDB cria um banco vazio só pra este teste e devolve o pool dele.
func freshDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	dsn := os.Getenv("TEST_DATABASE_DSN")
	if dsn == "" {
		t.Skip("TEST_DATABASE_DSN não definido")
	}
	ctx := context.Background()
	admin, err := database.Connect(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(admin.Close)

	name := fmt.Sprintf("hhub_enc_%d", time.Now().UnixNano())
	if _, err := admin.Exec(ctx, "CREATE DATABASE "+name); err != nil {
		t.Fatal(err)
	}

	cfg, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		t.Fatal(err)
	}
	cfg.ConnConfig.Database = name
	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		pool.Close()
		if _, err := admin.Exec(ctx, "DROP DATABASE "+name); err != nil {
			t.Errorf("drop database %s: %v", name, err)
		}
	})
	return pool
}

func testKeys(t *testing.T) *fieldcrypt.Keyring {
	t.Helper()
	key := make([]byte, 32)
	if _, err := rand.Read(key); err != nil {
		t.Fatal(err)
	}
	k, err := fieldcrypt.ParseKeys("1:" + base64.StdEncoding.EncodeToString(key))
	if err != nil {
		t.Fatal(err)
	}
	return k
}

// legacyRows é um hook na versão 2 que grava despesas como eram antes da cifra:
// nome e valor em claro. Simula o banco do servidor no dia do deploy.
func legacyRows(pool *pgxpool.Pool) database.Hook {
	return database.Hook{After: 2, Run: func(ctx context.Context) error {
		_, err := pool.Exec(ctx, `
			INSERT INTO users (name, email, password) VALUES ('A', 'a@x', 'h'), ('B', 'b@x', 'h');
			INSERT INTO expenses (user_id, name, value_cents, date_start, date_end, type, is_credit) VALUES
				(1, 'Aluguel',      150000, NULL,         NULL,         'exit',  false),
				(1, 'Fatura Nubank', 80000, NULL,         NULL,         'exit',  true),
				(1, 'Curso velho',   30000, '2020-01-01', '2020-12-31', 'exit',  false),
				(2, 'Salário B',    900000, NULL,         NULL,         'entry', false);`)
		return err
	}}
}

func columnExists(t *testing.T, pool *pgxpool.Pool, column string) bool {
	t.Helper()
	var exists bool
	err := pool.QueryRow(context.Background(),
		`SELECT EXISTS (SELECT 1 FROM information_schema.columns
		                 WHERE table_name = 'expenses' AND column_name = $1)`, column).Scan(&exists)
	if err != nil {
		t.Fatal(err)
	}
	return exists
}

func TestMigrationEncryptsLegacyRows(t *testing.T) {
	pool := freshDB(t)
	keys := testKeys(t)
	ctx := context.Background()

	if err := database.Migrate(pool, legacyRows(pool), EncryptPlaintextHook(pool, keys)); err != nil {
		t.Fatal(err)
	}

	for _, col := range []string{"name", "value_cents"} {
		if columnExists(t, pool, col) {
			t.Errorf("coluna em claro %q ainda existe", col)
		}
	}

	// Nada em claro nos bytes gravados.
	var raw []byte
	if err := pool.QueryRow(ctx, `SELECT name_enc FROM expenses WHERE id = 1`).Scan(&raw); err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(raw, []byte("Aluguel")) {
		t.Error("nome em claro dentro de name_enc")
	}

	// E a API lê de volta o que era antes.
	svc := NewService(NewRepository(pool, keys))
	all, err := svc.List(ctx, 1, false)
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, e := range all {
		got = append(got, fmt.Sprintf("%s=%d", e.Name, e.ValueCents))
	}
	if want := "Aluguel=150000 Fatura Nubank=80000 Curso velho=30000"; strings.Join(got, " ") != want {
		t.Errorf("List = %v, esperava %s", got, want)
	}

	// Total soma no Go: só as vigentes, com e sem cartão.
	if total, err := svc.Total(ctx, 1, false); err != nil || total != 230000 {
		t.Errorf("Total com cartão = %d, %v; esperava 230000", total, err)
	}
	if total, err := svc.Total(ctx, 1, true); err != nil || total != 150000 {
		t.Errorf("Total sem cartão = %d, %v; esperava 150000", total, err)
	}

	// Subir de novo (restart do container) não refaz nada.
	if err := database.Migrate(pool, legacyRows(pool), EncryptPlaintextHook(pool, keys)); err != nil {
		t.Fatalf("segundo Migrate: %v", err)
	}
	var count int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM expenses`).Scan(&count); err != nil || count != 4 {
		t.Errorf("count = %d, %v; esperava 4 (o hook da versão 2 não pode rodar de novo)", count, err)
	}
}

// Sem o hook de cifra, a 0004 falha inteira e o texto em claro continua lá.
func TestMigrationWithoutHookKeepsData(t *testing.T) {
	pool := freshDB(t)
	err := database.Migrate(pool, legacyRows(pool))
	if err == nil {
		t.Fatal("Migrate passou da 0004 com linhas sem cifrar")
	}
	if !strings.Contains(err.Error(), "name_enc") {
		t.Errorf("falhou por outro motivo: %v", err)
	}
	var name string
	if err := pool.QueryRow(context.Background(),
		`SELECT name FROM expenses WHERE id = 1`).Scan(&name); err != nil || name != "Aluguel" {
		t.Errorf("dado em claro depois da falha: %q, %v", name, err)
	}
}

func TestCRUDRoundTripAndOwnerBinding(t *testing.T) {
	pool := freshDB(t)
	keys := testKeys(t)
	ctx := context.Background()
	if err := database.Migrate(pool, EncryptPlaintextHook(pool, keys)); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO users (name, email, password) VALUES ('A','a@x','h'), ('B','b@x','h')`); err != nil {
		t.Fatal(err)
	}
	repo := NewRepository(pool, keys)

	idA, err := repo.Create(ctx, Expense{UserID: 1, Name: "Mercado", ValueCents: 4550, Type: TypeExit})
	if err != nil {
		t.Fatal(err)
	}
	idB, err := repo.Create(ctx, Expense{UserID: 2, Name: "Academia", ValueCents: 9900, Type: TypeExit})
	if err != nil {
		t.Fatal(err)
	}

	updated, err := repo.Update(ctx, Expense{ID: idA, UserID: 1, Name: "Mercado do mês", ValueCents: 60000, Type: TypeExit})
	if err != nil || updated.Name != "Mercado do mês" || updated.ValueCents != 60000 {
		t.Fatalf("Update = %+v, %v", updated, err)
	}

	// Blob da despesa de A copiado pra despesa de B: o AAD (dono) não bate e a
	// leitura falha em vez de mostrar o nome de A pra B.
	if _, err := pool.Exec(ctx,
		`UPDATE expenses SET name_enc = (SELECT name_enc FROM expenses WHERE id = $1) WHERE id = $2`, idA, idB); err != nil {
		t.Fatal(err)
	}
	if _, err := repo.GetByID(ctx, 2, idB); !errors.Is(err, fieldcrypt.ErrCorrupt) {
		t.Errorf("GetByID com blob de outro dono: err = %v, esperava ErrCorrupt", err)
	}

	// Chave errada também é erro, não despesa vazia.
	if _, err := NewRepository(pool, testKeys(t)).GetByID(ctx, 1, idA); !errors.Is(err, fieldcrypt.ErrCorrupt) {
		t.Errorf("GetByID com outra chave: err = %v, esperava ErrCorrupt", err)
	}
}

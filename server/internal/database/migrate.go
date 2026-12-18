package database

import (
	"context"
	"embed"
	"errors"
	"fmt"

	"github.com/golang-migrate/migrate/v4"
	migratepgx "github.com/golang-migrate/migrate/v4/database/pgx/v5"
	"github.com/golang-migrate/migrate/v4/source/iofs"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/jackc/pgx/v5/stdlib"
)

//go:embed migrations/*.sql
var migrationFiles embed.FS

// Hook roda código Go no meio das migrations: o banco é levado exatamente até a
// versão After, Run executa, e só então as migrations seguintes são aplicadas.
// Serve pra transformação de dado que o SQL não faz sozinho — como cifrar com
// uma chave que só a API conhece.
//
// Run precisa ser idempotente: se a API cair depois dele e antes da migration
// seguinte, no próximo startup o banco ainda está em After e ele roda de novo.
type Hook struct {
	After uint
	Run   func(ctx context.Context) error
}

// Migrate aplica as migrations pendentes, parando nos hooks pelo caminho. Os
// arquivos vão embutidos no binário (//go:embed), então o container sobe já com o
// schema no lugar e o deploy não tem passo manual: `docker compose up` migra sozinho.
//
// O golang-migrate pega um lock no Postgres a cada passo, então duas instâncias
// subindo juntas não aplicam a mesma migration duas vezes. O hook roda fora desse
// lock — quem o escreve trava as linhas que mexe (ver expenses.EncryptPlaintextRows).
//
// Sem os hooks, um banco com despesas antigas não passa da 0004 nem da 0006 (elas
// falham em vez de perder dado) — por isso o main sempre passa
// expenses.MigrationHooks.
func Migrate(pool *pgxpool.Pool, hooks ...Hook) error {
	source, err := iofs.New(migrationFiles, "migrations")
	if err != nil {
		return fmt.Errorf("reading embedded migrations: %w", err)
	}

	// O migrate fala database/sql; esse wrapper empresta conexões do pool que já
	// temos. Fechá-lo não fecha o pool (o connector do pgx não é io.Closer).
	db := stdlib.OpenDBFromPool(pool)
	defer db.Close()

	driver, err := migratepgx.WithInstance(db, &migratepgx.Config{})
	if err != nil {
		return fmt.Errorf("creating migration driver: %w", err)
	}

	m, err := migrate.NewWithInstance("iofs", source, "pgx5", driver)
	if err != nil {
		return fmt.Errorf("creating migrator: %w", err)
	}
	// O driver pega uma conexão do pool e só devolve no Close. Sem isso ela fica
	// presa pra sempre — e um pool.Close() depois disso trava esperando por ela.
	defer m.Close()

	for _, h := range hooks {
		version, dirty, err := m.Version()
		if errors.Is(err, migrate.ErrNilVersion) {
			version, err = 0, nil
		}
		if err != nil {
			return fmt.Errorf("reading schema version: %w", err)
		}
		if dirty {
			return fmt.Errorf("schema version %d is dirty: fix it by hand before starting", version)
		}
		// Banco já depois do hook: nada a fazer (e Migrate(After) desceria a versão).
		if version > h.After {
			continue
		}
		if version < h.After {
			if err := m.Migrate(h.After); err != nil {
				return fmt.Errorf("migrating to %d: %w", h.After, err)
			}
		}
		if err := h.Run(context.Background()); err != nil {
			return fmt.Errorf("hook after migration %d: %w", h.After, err)
		}
	}

	// ErrNoChange é o caso normal: o banco já está na última versão.
	if err := m.Up(); err != nil && !errors.Is(err, migrate.ErrNoChange) {
		return fmt.Errorf("applying migrations: %w", err)
	}

	return nil
}

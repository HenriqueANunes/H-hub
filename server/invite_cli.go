package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"hhub/internal/database"
	"hhub/internal/invites"
	"io"
	"strconv"
	"text/tabwriter"
	"time"
)

const inviteUsage = `Uso: hhub invite <comando>

  create [-nota TEXTO] [-dias N]   gera um convite de uso único (padrão: 7 dias)
  list                             lista os convites
  revoke ID                        apaga um convite ainda não usado

No servidor:
  docker exec h-hub-api /hhub invite create -nota "pra fulano"
`

// runInviteCLI é o `hhub invite ...`: a única forma de gerar convite. Roda no
// servidor, com o mesmo DATABASE_DSN da API — quem tem acesso ao container é
// quem pode convidar.
func runInviteCLI(dsn string, args []string, out io.Writer) error {
	if len(args) == 0 {
		fmt.Fprint(out, inviteUsage)
		return errors.New("falta o comando")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	pool, err := database.Connect(ctx, dsn)
	if err != nil {
		return err
	}
	defer pool.Close()
	repo := invites.NewRepository(pool)

	switch args[0] {
	case "create":
		fs := flag.NewFlagSet("invite create", flag.ContinueOnError)
		fs.SetOutput(out)
		note := fs.String("nota", "", "pra quem é o convite (só pra você lembrar)")
		days := fs.Int("dias", 7, "quantos dias o convite vale")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		if *days < 1 {
			return errors.New("-dias precisa ser pelo menos 1")
		}

		code, inv, err := repo.Create(ctx, *note, time.Duration(*days)*24*time.Hour)
		if err != nil {
			return err
		}
		fmt.Fprintf(out, "Convite #%d criado, vale até %s.\n", inv.ID, inv.ExpiresAt.Local().Format("2006-01-02 15:04 MST"))
		fmt.Fprintf(out, "Código: %s\n", code)
		fmt.Fprintf(out, "Na web: <endereço do site>/?convite=%s\n", code)
		fmt.Fprintln(out, "O código não fica guardado — copie agora.")
		return nil

	case "list":
		list, err := repo.List(ctx)
		if err != nil {
			return err
		}
		if len(list) == 0 {
			fmt.Fprintln(out, "Nenhum convite.")
			return nil
		}
		now := time.Now()
		tw := tabwriter.NewWriter(out, 0, 0, 2, ' ', 0)
		fmt.Fprintln(tw, "ID\tSITUAÇÃO\tVALE ATÉ\tNOTA")
		for _, inv := range list {
			fmt.Fprintf(tw, "%d\t%s\t%s\t%s\n", inv.ID, inviteStatus(inv, now),
				inv.ExpiresAt.Local().Format("2006-01-02 15:04"), inv.Note)
		}
		return tw.Flush()

	case "revoke":
		if len(args) != 2 {
			return errors.New("uso: hhub invite revoke ID")
		}
		id, err := strconv.ParseInt(args[1], 10, 64)
		if err != nil {
			return fmt.Errorf("ID inválido: %q", args[1])
		}
		if err := repo.Revoke(ctx, id); err != nil {
			if errors.Is(err, invites.ErrNotFound) {
				return fmt.Errorf("não há convite pendente #%d (não existe ou já foi usado)", id)
			}
			return err
		}
		fmt.Fprintf(out, "Convite #%d apagado.\n", id)
		return nil

	default:
		fmt.Fprint(out, inviteUsage)
		return fmt.Errorf("comando desconhecido: %q", args[0])
	}
}

func inviteStatus(inv invites.Invite, now time.Time) string {
	switch {
	case inv.UsedAt != nil && inv.UsedBy != nil:
		return fmt.Sprintf("usado (usuário %d)", *inv.UsedBy)
	case inv.UsedAt != nil:
		return "usado (conta apagada)"
	case !inv.ExpiresAt.After(now):
		return "vencido"
	default:
		return "pendente"
	}
}

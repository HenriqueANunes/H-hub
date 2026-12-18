package expenses

import (
	"context"
	"time"
	_ "time/tzdata" // ver location
)

type Service struct {
	repo *Repository
}

func NewService(repo *Repository) *Service {
	return &Service{repo: repo}
}

// List devolve todas as despesas do usuário; com onlyActive, só as vigentes hoje.
func (s *Service) List(ctx context.Context, userID int64, onlyActive bool) ([]Expense, error) {
	if !onlyActive {
		return s.repo.List(ctx, userID, nil)
	}
	now := localNow()
	return s.repo.List(ctx, userID, &now)
}

func (s *Service) Get(ctx context.Context, userID, id int64) (Expense, error) {
	return s.repo.GetByID(ctx, userID, id)
}

func (s *Service) Create(ctx context.Context, expense Expense) (int64, error) {
	return s.repo.Create(ctx, expense)
}

func (s *Service) Update(ctx context.Context, expense Expense) (Expense, error) {
	return s.repo.Update(ctx, expense)
}

func (s *Service) Delete(ctx context.Context, userID, id int64) error {
	return s.repo.Delete(ctx, userID, id)
}

// Total soma as despesas vigentes hoje. A soma é aqui e não no SQL porque o
// valor está cifrado no banco. Ver sumExits para o que entra.
func (s *Service) Total(ctx context.Context, userID int64, excludeCredit bool) (int64, error) {
	now := localNow()
	active, err := s.repo.List(ctx, userID, &now)
	if err != nil {
		return 0, err
	}
	return sumExits(active, excludeCredit), nil
}

// sumExits soma só as saídas: entrada (salário etc.) não é despesa, e o cálculo
// mensal pede a renda num campo à parte. Com excludeCredit, as faturas de cartão
// ficam de fora (elas já aparecem dentro das outras despesas).
func sumExits(expenses []Expense, excludeCredit bool) int64 {
	var total int64
	for _, e := range expenses {
		if e.Type != TypeExit || (excludeCredit && e.IsCredit) {
			continue
		}
		total += e.ValueCents
	}
	return total
}

// location é o fuso em que "hoje" é decidido. O container roda em UTC, e das 21h
// à meia-noite de Brasília o UTC já está no dia seguinte — uma despesa que acaba
// no dia 31 sumiria às 21h do dia 31. Os usuários estão todos no Brasil.
// O banco de fusos vai embutido no binário (time/tzdata): a imagem distroless
// não traz /usr/share/zoneinfo.
var location = func() *time.Location {
	loc, err := time.LoadLocation("America/Sao_Paulo")
	if err != nil {
		panic("expenses: fuso America/Sao_Paulo: " + err.Error())
	}
	return loc
}()

// localNow é o agora no fuso do app: é dele que activeOn tira o dia.
func localNow() time.Time {
	return time.Now().In(location)
}

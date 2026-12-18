package expenses

import (
	"testing"
	"time"
)

func TestActiveOn(t *testing.T) {
	date := func(s string) *time.Time {
		d, _ := time.Parse("2006-01-02", s)
		return &d
	}
	// Meio da tarde do dia 18: vale o dia, não a hora.
	at := time.Date(2026, 12, 18, 15, 0, 0, 0, time.UTC)

	for _, c := range []struct {
		name       string
		start, end *time.Time
		want       bool
	}{
		{"sem datas", nil, nil, true},
		{"começa hoje", date("2026-12-18"), nil, true},
		{"começa amanhã", date("2026-12-19"), nil, false},
		{"termina hoje", nil, date("2026-12-18"), true},
		{"terminou ontem", nil, date("2026-12-17"), false},
		{"dentro do intervalo", date("2026-01-01"), date("2026-12-31"), true},
	} {
		if got := activeOn(Expense{DateStart: c.start, DateEnd: c.end}, at); got != c.want {
			t.Errorf("%s: activeOn = %v, esperava %v", c.name, got, c.want)
		}
	}
}

// 22h do dia 31 em Brasília já é dia 1º em UTC: a despesa que acaba no dia 31
// ainda vale, e a que começa no dia 1º ainda não.
func TestActiveOnUsesBrazilianDay(t *testing.T) {
	date := func(s string) *time.Time {
		d, _ := time.Parse("2006-01-02", s)
		return &d
	}
	at := time.Date(2027, 1, 1, 1, 0, 0, 0, time.UTC).In(location)
	if at.Day() != 31 {
		t.Fatalf("fuso não aplicado: %v", at)
	}
	if !activeOn(Expense{DateEnd: date("2026-12-31")}, at) {
		t.Error("despesa que acaba no dia 31 sumiu às 22h do dia 31")
	}
	if activeOn(Expense{DateStart: date("2027-01-01")}, at) {
		t.Error("despesa do dia 1º apareceu às 22h do dia 31")
	}
}

func TestSumExits(t *testing.T) {
	list := []Expense{
		{ValueCents: 1000, Type: TypeExit},
		{ValueCents: 200, Type: TypeExit, IsCredit: true},
		{ValueCents: 50000, Type: TypeEntry}, // salário: nunca entra no total
	}
	if got := sumExits(list, false); got != 1200 {
		t.Errorf("com cartão = %d, esperava 1200", got)
	}
	if got := sumExits(list, true); got != 1000 {
		t.Errorf("sem cartão = %d, esperava 1000", got)
	}
}

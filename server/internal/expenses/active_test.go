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

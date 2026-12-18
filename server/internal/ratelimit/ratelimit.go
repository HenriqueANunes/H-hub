// Package ratelimit limita requests por cliente (IP) com um token bucket em memória.
//
// Vive dentro do processo: um container só, sem Redis. Se a API reiniciar os
// contadores zeram, o que é aceitável para o que isto protege (força bruta no
// login e abuso do cadastro).
package ratelimit

import (
	"sync"
	"time"

	"golang.org/x/time/rate"
)

// Limiter guarda um balde por chave (normalmente o IP do cliente).
type Limiter struct {
	limit rate.Limit
	burst int
	// Depois de idle esse tempo o balde de uma chave está cheio de novo, igual a
	// um balde novo — então dá pra jogar fora sem mudar comportamento nenhum.
	idle time.Duration

	// now é trocável nos testes.
	now func() time.Time

	mu        sync.Mutex
	buckets   map[string]*bucket
	lastSweep time.Time
}

type bucket struct {
	limiter  *rate.Limiter
	lastSeen time.Time
}

// New cria um limitador que libera `burst` requests de uma vez e depois recarga
// uma a cada `every`.
func New(every time.Duration, burst int) *Limiter {
	return &Limiter{
		limit:   rate.Every(every),
		burst:   burst,
		idle:    every * time.Duration(burst),
		now:     time.Now,
		buckets: make(map[string]*bucket),
	}
}

// Allow diz se uma request da chave pode passar agora. Quando não pode,
// retryAfter é quanto falta para a próxima ficha.
func (l *Limiter) Allow(key string) (ok bool, retryAfter time.Duration) {
	l.mu.Lock()
	defer l.mu.Unlock()

	now := l.now()
	l.sweep(now)

	b, found := l.buckets[key]
	if !found {
		b = &bucket{limiter: rate.NewLimiter(l.limit, l.burst)}
		l.buckets[key] = b
	}
	b.lastSeen = now

	r := b.limiter.ReserveN(now, 1)
	if delay := r.DelayFrom(now); delay > 0 {
		// Negada: devolve a ficha reservada, senão cada tentativa barrada
		// empurraria a liberação ainda mais pra frente.
		r.CancelAt(now)
		return false, delay
	}
	return true, 0
}

// sweep remove baldes parados há mais de `idle`. Roda no máximo uma vez por
// `idle`, dentro do próprio Allow — sem goroutine pra gerenciar.
func (l *Limiter) sweep(now time.Time) {
	if now.Sub(l.lastSweep) < l.idle {
		return
	}
	l.lastSweep = now
	for key, b := range l.buckets {
		if now.Sub(b.lastSeen) >= l.idle {
			delete(l.buckets, key)
		}
	}
}

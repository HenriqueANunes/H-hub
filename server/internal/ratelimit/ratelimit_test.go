package ratelimit

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

// fakeClock deixa o teste avançar o tempo na mão.
type fakeClock struct{ t time.Time }

func (c *fakeClock) now() time.Time          { return c.t }
func (c *fakeClock) advance(d time.Duration) { c.t = c.t.Add(d) }

func newTestLimiter(every time.Duration, burst int) (*Limiter, *fakeClock) {
	clock := &fakeClock{t: time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)}
	l := New(every, burst)
	l.now = clock.now
	return l, clock
}

func TestAllowBurstThenDeny(t *testing.T) {
	l, _ := newTestLimiter(12*time.Second, 3)

	for i := range 3 {
		if ok, _ := l.Allow("1.2.3.4"); !ok {
			t.Fatalf("request %d da rajada foi negada", i+1)
		}
	}

	ok, retry := l.Allow("1.2.3.4")
	if ok {
		t.Fatal("request além da rajada passou")
	}
	if retry != 12*time.Second {
		t.Fatalf("retryAfter = %v, esperava 12s", retry)
	}
}

func TestDeniedRequestsDoNotPushRefillForward(t *testing.T) {
	l, clock := newTestLimiter(12*time.Second, 1)
	l.Allow("ip")

	// Insistir enquanto está bloqueado não pode atrasar a liberação.
	for range 5 {
		if ok, _ := l.Allow("ip"); ok {
			t.Fatal("passou com o balde vazio")
		}
	}

	clock.advance(12 * time.Second)
	if ok, _ := l.Allow("ip"); !ok {
		t.Fatal("não recarregou depois de 12s")
	}
}

func TestRefillOverTime(t *testing.T) {
	l, clock := newTestLimiter(12*time.Second, 2)
	l.Allow("ip")
	l.Allow("ip")

	clock.advance(6 * time.Second)
	if ok, retry := l.Allow("ip"); ok || retry != 6*time.Second {
		t.Fatalf("na metade da recarga: ok=%v retry=%v, esperava negado com 6s", ok, retry)
	}

	clock.advance(6 * time.Second)
	if ok, _ := l.Allow("ip"); !ok {
		t.Fatal("ficha não voltou depois do intervalo")
	}
}

func TestKeysAreIndependent(t *testing.T) {
	l, _ := newTestLimiter(time.Minute, 1)

	if ok, _ := l.Allow("a"); !ok {
		t.Fatal("a negado na primeira")
	}
	if ok, _ := l.Allow("b"); !ok {
		t.Fatal("b foi afetado pelo balde de a")
	}
	if ok, _ := l.Allow("a"); ok {
		t.Fatal("a passou duas vezes")
	}
}

func TestSweepDropsIdleBuckets(t *testing.T) {
	l, clock := newTestLimiter(10*time.Second, 2) // idle = 20s
	l.Allow("velho")

	clock.advance(15 * time.Second)
	l.Allow("novo")

	clock.advance(10 * time.Second) // "velho" parado há 25s, "novo" há 10s
	l.Allow("outro")

	if _, found := l.buckets["velho"]; found {
		t.Error("balde parado não foi removido")
	}
	if _, found := l.buckets["novo"]; !found {
		t.Error("balde recente foi removido")
	}
}

func TestClientIP(t *testing.T) {
	tests := []struct {
		name       string
		remoteAddr string
		realIP     string
		want       string
	}{
		{"direto, sem header", "100.101.102.103:5000", "", "100.101.102.103"},
		{"direto forjando header", "100.101.102.103:5000", "9.9.9.9", "100.101.102.103"},
		{"atrás do nginx (rede docker)", "172.18.0.5:41000", "203.0.113.7", "203.0.113.7"},
		{"loopback", "127.0.0.1:41000", "203.0.113.7", "203.0.113.7"},
		{"proxy sem header", "172.18.0.5:41000", "", "172.18.0.5"},
		{"proxy com header lixo", "172.18.0.5:41000", "não é ip", "172.18.0.5"},
		{"ipv6 privado", "[fd00::1]:41000", "2001:db8::1", "2001:db8::1"},
		{"ipv4 mapeado em v6", "[::ffff:172.18.0.5]:41000", "203.0.113.7", "203.0.113.7"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			r := httptest.NewRequest(http.MethodPost, "/auth/login", nil)
			r.RemoteAddr = tt.remoteAddr
			if tt.realIP != "" {
				r.Header.Set("X-Real-IP", tt.realIP)
			}
			if got := ClientIP(r); got != tt.want {
				t.Errorf("ClientIP = %q, esperava %q", got, tt.want)
			}
		})
	}
}

func TestMiddlewareReturns429WithRetryAfter(t *testing.T) {
	l, _ := newTestLimiter(12*time.Second, 1)
	calls := 0
	h := Middleware(l, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls++
		w.WriteHeader(http.StatusOK)
	}))

	do := func() *httptest.ResponseRecorder {
		r := httptest.NewRequest(http.MethodPost, "/auth/login", nil)
		r.RemoteAddr = "203.0.113.7:1234"
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w
	}

	if w := do(); w.Code != http.StatusOK {
		t.Fatalf("primeira request: %d", w.Code)
	}
	w := do()
	if w.Code != http.StatusTooManyRequests {
		t.Fatalf("segunda request: %d, esperava 429", w.Code)
	}
	if got := w.Header().Get("Retry-After"); got != "12" {
		t.Fatalf("Retry-After = %q, esperava 12", got)
	}
	if calls != 1 {
		t.Fatalf("handler chamado %d vezes, esperava 1", calls)
	}
}

func TestKey(t *testing.T) {
	tests := []struct{ ip, want string }{
		{"203.0.113.7", "203.0.113.7"},
		{"2804:14c:87d1:5042:f0ae:77dd:6d5c:a6c1", "2804:14c:87d1:5042::/64"},
		{"2804:14c:87d1:5042::1", "2804:14c:87d1:5042::/64"},
		{"2804:14c:87d1:5043::1", "2804:14c:87d1:5043::/64"},
		{"lixo", "lixo"},
	}
	for _, tt := range tests {
		if got := Key(tt.ip); got != tt.want {
			t.Errorf("Key(%q) = %q, esperava %q", tt.ip, got, tt.want)
		}
	}
}

func TestMiddlewareGroupsIPv6By64(t *testing.T) {
	l, _ := newTestLimiter(time.Minute, 1)
	h := Middleware(l, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {}))

	do := func(ip string) int {
		r := httptest.NewRequest(http.MethodPost, "/auth/login", nil)
		r.RemoteAddr = "172.18.0.5:1234" // atrás do nginx
		r.Header.Set("X-Real-IP", ip)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		return w.Code
	}

	if code := do("2804:14c:87d1:5042::1"); code != http.StatusOK {
		t.Fatalf("primeira: %d", code)
	}
	// Outro endereço do mesmo /64: mesmo balde, já vazio.
	if code := do("2804:14c:87d1:5042:ffff::9"); code != http.StatusTooManyRequests {
		t.Fatalf("mesmo /64, outro endereço: %d, esperava 429", code)
	}
	// /64 vizinho é outra conexão.
	if code := do("2804:14c:87d1:5043::1"); code != http.StatusOK {
		t.Fatalf("outro /64: %d, esperava 200", code)
	}
}

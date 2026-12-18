package ratelimit

import (
	"log"
	"math"
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"strings"
)

// Middleware barra com 429 o cliente que estourou o limite, avisando no
// `Retry-After` quantos segundos esperar.
func Middleware(l *Limiter, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ip := ClientIP(r)
		ok, retryAfter := l.Allow(Key(ip))
		if !ok {
			seconds := int(math.Ceil(retryAfter.Seconds()))
			log.Printf("rate limit: %s %s from %s (retry in %ds)", r.Method, r.URL.Path, ip, seconds)
			w.Header().Set("Retry-After", strconv.Itoa(seconds))
			http.Error(w, "Too many requests", http.StatusTooManyRequests)
			return
		}
		next.ServeHTTP(w, r)
	})
}

// ClientIP devolve o IP de quem fez a request.
//
// A API roda atrás do nginx do front, então o RemoteAddr é o container do
// nginx, e o IP real vem no `X-Real-IP` que ele coloca. Esse header só vale
// quando a conexão chega de loopback ou rede privada (as redes do Docker): um
// cliente que fala direto com a API poderia escrever o que quisesse nele.
func ClientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		host = r.RemoteAddr
	}

	peer, err := netip.ParseAddr(host)
	if err != nil {
		return host
	}
	peer = peer.Unmap()

	if peer.IsLoopback() || peer.IsPrivate() {
		if real, err := netip.ParseAddr(strings.TrimSpace(r.Header.Get("X-Real-IP"))); err == nil {
			return real.Unmap().String()
		}
	}
	return peer.String()
}

// Key é a chave do balde para um IP. IPv4 conta por endereço. IPv6 conta por /64:
// é o bloco que um provedor entrega pra uma única conexão (a Claro entrega um
// desses pra casa toda), e dentro dele quem quiser troca de endereço à vontade —
// limitar por endereço seria dar um balde novo a cada troca.
func Key(ip string) string {
	addr, err := netip.ParseAddr(ip)
	if err != nil || !addr.Is6() {
		return ip
	}
	prefix, err := addr.Prefix(64)
	if err != nil {
		return ip
	}
	return prefix.String()
}

package main

import (
	"context"
	"fmt"
	"hhub/internal/auth"
	"hhub/internal/database"
	"hhub/internal/expenses"
	"hhub/internal/fieldcrypt"
	"hhub/internal/ratelimit"
	"log"
	"net/http"
	"os"
	"time"

	"github.com/joho/godotenv"
)

// Quanto tempo um token de login vale antes de precisar logar de novo.
const tokenTTL = 24 * time.Hour

func main() {

	// Em produção as variáveis vêm do ambiente, então a ausência do .env não é erro.
	_ = godotenv.Load()

	dsn := os.Getenv("DATABASE_DSN")
	if dsn == "" {
		log.Fatal("DATABASE_DSN environment variable not set")
	}

	// `hhub invite ...`: gerencia convites de cadastro e sai, sem subir a API.
	if len(os.Args) > 1 && os.Args[1] == "invite" {
		if err := runInviteCLI(dsn, os.Args[2:], os.Stdout); err != nil {
			fmt.Fprintln(os.Stderr, "erro:", err)
			os.Exit(1)
		}
		return
	}

	jwtSecret := os.Getenv("JWT_SECRET")
	if jwtSecret == "" {
		log.Fatal("JWT_SECRET environment variable not set")
	}

	// Chave(s) que cifram nome, valor e datas das despesas no banco. Perder a chave é
	// perder esses dados: a cópia fica no Vaultwarden. Formato em fieldcrypt.ParseKeys.
	dataKeys, err := fieldcrypt.ParseKeys(os.Getenv("DATA_KEYS"))
	if err != nil {
		log.Fatal("DATA_KEYS: ", err)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	pool, err := database.Connect(ctx, dsn)
	if err != nil {
		log.Fatal("Error connecting to database: ", err)
	}
	defer pool.Close()

	if err := database.Migrate(pool, expenses.MigrationHooks(pool, dataKeys)...); err != nil {
		log.Fatal("Error running migrations: ", err)
	}

	authService := auth.NewService(auth.NewRepository(pool), auth.NewTokenIssuer(jwtSecret, tokenTTL))
	authHandler := auth.NewHandler(authService)

	repo := expenses.NewRepository(pool, dataKeys)
	service := expenses.NewService(repo)
	handler := expenses.NewHandler(service)

	mux := http.NewServeMux()

	// Públicas, com limite por IP contra força bruta e abuso do bcrypt. Cada rota
	// tem o seu balde. Ver ratelimit.ClientIP para de onde sai o IP.
	loginLimiter := ratelimit.New(12*time.Second, 10)   // 5/min, rajada de 10
	registerLimiter := ratelimit.New(12*time.Minute, 5) // 5/h, rajada de 5
	mux.Handle("POST /auth/register", ratelimit.Middleware(registerLimiter, http.HandlerFunc(authHandler.Register)))
	mux.Handle("POST /auth/login", ratelimit.Middleware(loginLimiter, http.HandlerFunc(authHandler.Login)))

	// Protegidas: exigem `Authorization: Bearer <token>`.
	protected := http.NewServeMux()
	protected.HandleFunc("GET /auth/me", authHandler.Me)
	protected.HandleFunc("GET /expenses", handler.List)
	protected.HandleFunc("GET /expenses/total", handler.Total)
	protected.HandleFunc("GET /expenses/{id}", handler.Get)
	protected.HandleFunc("POST /expenses", handler.Create)
	protected.HandleFunc("PUT /expenses/{id}", handler.Update)
	protected.HandleFunc("DELETE /expenses/{id}", handler.Delete)

	mux.Handle("/", authService.Middleware(protected))

	// Timeouts explícitos: o http.ListenAndServe puro espera para sempre um cliente
	// que manda o header devagar (slowloris). O nginx já protege o caminho público,
	// mas a porta do Tailscale chega aqui direto.
	srv := &http.Server{
		Addr:              ":8080",
		Handler:           limitBody(mux),
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      30 * time.Second,
		IdleTimeout:       120 * time.Second,
	}

	log.Println("listening on :8080")
	log.Fatal(srv.ListenAndServe())
}

// Maior corpo de request aceito. O maior JSON legítimo (uma despesa, um cadastro)
// não chega a 1 KB; isso impede que alguém mande megabytes pro json.Decoder.
const maxBodyBytes = 64 << 10 // 64 KiB

func limitBody(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		r.Body = http.MaxBytesReader(w, r.Body, maxBodyBytes)
		next.ServeHTTP(w, r)
	})
}

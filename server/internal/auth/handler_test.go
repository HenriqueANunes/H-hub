package auth

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// Validação do corpo do cadastro: barra antes de chegar no service (que aqui é nil,
// então se a validação deixasse passar o teste quebraria com panic).
func TestRegisterValidatesPasswordLength(t *testing.T) {
	h := NewHandler(nil)

	for name, tc := range map[string]struct {
		password string
		want     string
	}{
		"curta":           {strings.Repeat("a", 7), "at least 8"},
		"acima do bcrypt": {strings.Repeat("a", 73), "at most 72 bytes"},
		// 37 × "ç" (2 bytes cada) = 74 bytes: só 37 caracteres, mas o limite é em bytes.
		"multibyte acima": {strings.Repeat("ç", 37), "at most 72 bytes"},
	} {
		body := `{"name":"Ana","email":"a@x.com","invite":"X","password":"` + tc.password + `"}`
		rec := httptest.NewRecorder()
		h.Register(rec, httptest.NewRequest(http.MethodPost, "/auth/register", strings.NewReader(body)))

		if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), tc.want) {
			t.Errorf("%s: status %d, corpo %q; esperava 400 com %q", name, rec.Code, rec.Body.String(), tc.want)
		}
	}
}

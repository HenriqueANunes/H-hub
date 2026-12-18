package fieldcrypt

import (
	"bytes"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"testing"
	"time"
)

func newKey(t *testing.T) string {
	t.Helper()
	key := make([]byte, keySize)
	if _, err := rand.Read(key); err != nil {
		t.Fatal(err)
	}
	return base64.StdEncoding.EncodeToString(key)
}

func mustParse(t *testing.T, spec string) *Keyring {
	t.Helper()
	k, err := ParseKeys(spec)
	if err != nil {
		t.Fatal(err)
	}
	return k
}

func TestRoundTrip(t *testing.T) {
	k := mustParse(t, "1:"+newKey(t))
	aad := AAD("expenses.name", 5)

	blob, err := k.SealString("Aluguel", aad)
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Contains(blob, []byte("Aluguel")) {
		t.Error("texto em claro dentro do blob")
	}
	got, err := k.OpenString(blob, aad)
	if err != nil || got != "Aluguel" {
		t.Fatalf("OpenString = %q, %v", got, err)
	}

	for _, v := range []int64{0, 1, -150000, 1<<62 + 7} {
		blob, err := k.SealInt64(v, aad)
		if err != nil {
			t.Fatal(err)
		}
		got, err := k.OpenInt64(blob, aad)
		if err != nil || got != v {
			t.Errorf("OpenInt64(%d) = %d, %v", v, got, err)
		}
	}
}

func TestSameValueDifferentBlobs(t *testing.T) {
	k := mustParse(t, "1:"+newKey(t))
	a, _ := k.SealString("x", nil)
	b, _ := k.SealString("x", nil)
	if bytes.Equal(a, b) {
		t.Error("mesmo valor gerou o mesmo blob — o nonce não está variando")
	}
}

// Blob copiado pra outro dono ou outra coluna não abre.
func TestAADBindsOwnerAndField(t *testing.T) {
	k := mustParse(t, "1:"+newKey(t))
	blob, _ := k.SealString("segredo", AAD("expenses.name", 5))

	for _, aad := range [][]byte{AAD("expenses.name", 6), AAD("expenses.value", 5), nil} {
		if _, err := k.Open(blob, aad); !errors.Is(err, ErrCorrupt) {
			t.Errorf("Open com aad %q: err = %v, esperava ErrCorrupt", aad, err)
		}
	}
}

func TestTamperedBlob(t *testing.T) {
	k := mustParse(t, "1:"+newKey(t))
	blob, _ := k.SealString("segredo", nil)
	for i := range blob {
		if i == 1 {
			continue // trocar o id da chave dá ErrUnknownKey, testado abaixo
		}
		bad := bytes.Clone(blob)
		bad[i] ^= 0x01
		if _, err := k.Open(bad, nil); !errors.Is(err, ErrCorrupt) {
			t.Errorf("byte %d alterado: err = %v", i, err)
		}
	}
	if _, err := k.Open(blob[:10], nil); !errors.Is(err, ErrCorrupt) {
		t.Errorf("blob truncado: err = %v", err)
	}
}

func TestRotation(t *testing.T) {
	k1, k2 := newKey(t), newKey(t)
	old := mustParse(t, "1:"+k1)
	blobOld, _ := old.SealString("antigo", nil)

	// Chave nova com id maior: passa a cifrar, e a antiga ainda abre o que existe.
	rotated := mustParse(t, fmt.Sprintf("1:%s, 2:%s", k1, k2))
	blobNew, _ := rotated.SealString("novo", nil)
	if blobNew[1] != 2 {
		t.Errorf("cifrou com a chave %d, esperava 2", blobNew[1])
	}
	if got, err := rotated.OpenString(blobOld, nil); err != nil || got != "antigo" {
		t.Errorf("blob antigo depois da rotação: %q, %v", got, err)
	}

	// Sem a chave 2, o blob novo não abre.
	if _, err := old.Open(blobNew, nil); !errors.Is(err, ErrUnknownKey) {
		t.Errorf("err = %v, esperava ErrUnknownKey", err)
	}
}

func TestParseKeysErrors(t *testing.T) {
	good := newKey(t)
	short := base64.StdEncoding.EncodeToString(make([]byte, 16))
	for _, spec := range []string{
		"",
		" , ",
		good,                       // sem id
		"0:" + good,                // id 0
		"256:" + good,              // id fora de byte
		"x:" + good,                // id não numérico
		"1:não-é-base64!",          // base64 inválido
		"1:" + short,               // chave curta
		"1:" + good + ",1:" + good, // id repetido
	} {
		if _, err := ParseKeys(spec); err == nil {
			t.Errorf("ParseKeys(%q) aceitou", spec)
		}
	}
}

func TestDates(t *testing.T) {
	k := mustParse(t, "1:"+newKey(t))
	aad := AAD("expenses.date_start", 5)

	// Hora e fuso não importam: vale o dia do calendário, como na coluna date.
	in := time.Date(2026, 12, 18, 23, 30, 0, 0, time.FixedZone("BRT", -3*3600))
	blob, err := k.SealDate(&in, aad)
	if err != nil {
		t.Fatal(err)
	}
	got, err := k.OpenDate(blob, aad)
	if err != nil || got == nil || !got.Equal(time.Date(2026, 12, 18, 0, 0, 0, 0, time.UTC)) {
		t.Errorf("OpenDate = %v, %v", got, err)
	}

	// Data nula volta nula, mas é cifrada do mesmo jeito (não fica NULL no banco).
	blobNil, err := k.SealDate(nil, aad)
	if err != nil || len(blobNil) == 0 {
		t.Fatalf("SealDate(nil) = %x, %v", blobNil, err)
	}
	if got, err := k.OpenDate(blobNil, aad); err != nil || got != nil {
		t.Errorf("OpenDate(nil) = %v, %v", got, err)
	}
	if len(blobNil) != len(blob) {
		t.Errorf("data nula tem %d bytes cifrada e data preenchida %d: o tamanho entrega quem tem data",
			len(blobNil), len(blob))
	}

	if _, err := k.OpenDate(blobNil, AAD("expenses.date_end", 5)); !errors.Is(err, ErrCorrupt) {
		t.Errorf("data com aad de outra coluna: err = %v", err)
	}
}

package invites

import "testing"

func TestNewCode(t *testing.T) {
	a, b := NewCode(), NewCode()
	if len(a) != 26 {
		t.Errorf("len = %d, esperava 26", len(a))
	}
	if a == b {
		t.Error("dois códigos iguais")
	}
	if Normalize(a) != a {
		t.Errorf("código gerado muda ao normalizar: %q → %q", a, Normalize(a))
	}
}

func TestHashIgnoresFormatting(t *testing.T) {
	code := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	for _, typed := range []string{
		"abcdefghijklmnopqrstuvwxyz",
		" ABCDE-FGHIJ-KLMNO-PQRST-UVWXYZ \n",
		"abcde fghij klmno pqrst uvwxyz",
	} {
		if Hash(typed) != Hash(code) {
			t.Errorf("Hash(%q) não bate com o código", typed)
		}
	}
	if Hash(code) == Hash("ABCDEFGHIJKLMNOPQRSTUVWXY2") {
		t.Error("códigos diferentes com o mesmo hash")
	}
}

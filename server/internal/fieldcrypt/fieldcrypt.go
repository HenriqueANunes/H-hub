// Package fieldcrypt cifra campos sensíveis antes de irem pro banco (AES-256-GCM).
//
// A chave fica fora do banco (variável de ambiente, cópia no Vaultwarden), então um
// dump, um backup do Postgres ou alguém olhando as tabelas pelo cliente SQL só vê
// bytes. Quem tem acesso ao container da API tem a chave — isso não é E2EE, de
// propósito: ver a decisão "Cifra no servidor" no vault do H-hub.
//
// Formato de um valor cifrado:
//
//	[versão=1][id da chave][nonce 12 bytes][texto cifrado + tag 16 bytes]
//
// O id da chave permite rotação: entra uma chave nova com id maior, ela passa a
// cifrar tudo que for gravado, e as antigas continuam abrindo o que já existe.
package fieldcrypt

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"
)

const (
	formatV1  = 1
	keySize   = 32 // AES-256
	headerLen = 2  // versão + id da chave
)

var (
	// ErrUnknownKey: o valor foi cifrado com uma chave que não está no keyring.
	ErrUnknownKey = errors.New("fieldcrypt: chave desconhecida")
	// ErrCorrupt cobre formato inválido e falha de autenticação do GCM — que
	// inclui valor adulterado ou movido pra outra linha/coluna (o AAD não bate).
	ErrCorrupt = errors.New("fieldcrypt: valor inválido ou adulterado")
)

// Keyring guarda as chaves conhecidas e cifra sempre com a de maior id.
type Keyring struct {
	current byte
	aeads   map[byte]cipher.AEAD
}

// ParseKeys lê o formato da variável DATA_KEYS: pares `id:base64` separados por
// vírgula, com id de 1 a 255 e chave de 32 bytes. Ex.: `1:q0Zx...=`.
func ParseKeys(spec string) (*Keyring, error) {
	k := &Keyring{aeads: map[byte]cipher.AEAD{}}
	for _, part := range strings.Split(spec, ",") {
		part = strings.TrimSpace(part)
		if part == "" {
			continue
		}
		idStr, b64, ok := strings.Cut(part, ":")
		if !ok {
			return nil, fmt.Errorf("fieldcrypt: entrada sem id (esperado id:base64)")
		}
		id, err := strconv.ParseUint(idStr, 10, 8)
		if err != nil || id == 0 {
			return nil, fmt.Errorf("fieldcrypt: id de chave inválido %q (1 a 255)", idStr)
		}
		key, err := base64.StdEncoding.DecodeString(b64)
		if err != nil {
			return nil, fmt.Errorf("fieldcrypt: chave %d não é base64: %w", id, err)
		}
		if err := k.add(byte(id), key); err != nil {
			return nil, err
		}
	}
	if len(k.aeads) == 0 {
		return nil, errors.New("fieldcrypt: nenhuma chave definida")
	}
	return k, nil
}

func (k *Keyring) add(id byte, key []byte) error {
	if len(key) != keySize {
		return fmt.Errorf("fieldcrypt: chave %d tem %d bytes, precisa de %d", id, len(key), keySize)
	}
	if _, dup := k.aeads[id]; dup {
		return fmt.Errorf("fieldcrypt: id de chave %d repetido", id)
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return err
	}
	aead, err := cipher.NewGCM(block)
	if err != nil {
		return err
	}
	k.aeads[id] = aead
	if id > k.current {
		k.current = id
	}
	return nil
}

// Seal cifra plaintext. aad (dados associados) não vai cifrado nem gravado, mas
// precisa ser o mesmo no Open: serve pra amarrar o valor ao dono e à coluna, de
// modo que copiar o blob pra outra linha faz o Open falhar.
func (k *Keyring) Seal(plaintext, aad []byte) ([]byte, error) {
	aead := k.aeads[k.current]
	out := make([]byte, headerLen+aead.NonceSize(), headerLen+aead.NonceSize()+len(plaintext)+aead.Overhead())
	out[0], out[1] = formatV1, k.current
	nonce := out[headerLen:]
	if _, err := rand.Read(nonce); err != nil {
		return nil, fmt.Errorf("fieldcrypt: gerando nonce: %w", err)
	}
	return aead.Seal(out, nonce, plaintext, aad), nil
}

// Open decifra o que Seal produziu, com o mesmo aad.
func (k *Keyring) Open(blob, aad []byte) ([]byte, error) {
	if len(blob) < headerLen || blob[0] != formatV1 {
		return nil, ErrCorrupt
	}
	aead, ok := k.aeads[blob[1]]
	if !ok {
		return nil, fmt.Errorf("%w (id %d)", ErrUnknownKey, blob[1])
	}
	rest := blob[headerLen:]
	if len(rest) < aead.NonceSize()+aead.Overhead() {
		return nil, ErrCorrupt
	}
	plain, err := aead.Open(nil, rest[:aead.NonceSize()], rest[aead.NonceSize():], aad)
	if err != nil {
		return nil, ErrCorrupt
	}
	return plain, nil
}

func (k *Keyring) SealString(s string, aad []byte) ([]byte, error) {
	return k.Seal([]byte(s), aad)
}

func (k *Keyring) OpenString(blob, aad []byte) (string, error) {
	plain, err := k.Open(blob, aad)
	return string(plain), err
}

func (k *Keyring) SealInt64(v int64, aad []byte) ([]byte, error) {
	return k.Seal(binary.BigEndian.AppendUint64(nil, uint64(v)), aad)
}

func (k *Keyring) OpenInt64(blob, aad []byte) (int64, error) {
	plain, err := k.Open(blob, aad)
	if err != nil {
		return 0, err
	}
	if len(plain) != 8 {
		return 0, ErrCorrupt
	}
	return int64(binary.BigEndian.Uint64(plain)), nil
}

const dateLayout = "2006-01-02"

// nullDate ocupa os mesmos 10 bytes de uma data, pra que o tamanho do blob não
// entregue quais despesas têm data (GCM não esconde tamanho).
const nullDate = "----------"

// SealDate cifra uma data (só ano-mês-dia, como a coluna `date` do Postgres).
// Data nula também vira blob, do mesmo tamanho — o banco não revela nem quais
// despesas têm data.
func (k *Keyring) SealDate(d *time.Time, aad []byte) ([]byte, error) {
	if d == nil {
		return k.Seal([]byte(nullDate), aad)
	}
	return k.Seal([]byte(d.Format(dateLayout)), aad)
}

// OpenDate devolve a data à meia-noite UTC (o mesmo que o pgx dava ao ler a
// coluna `date`), ou nil se foi cifrada nula.
func (k *Keyring) OpenDate(blob, aad []byte) (*time.Time, error) {
	plain, err := k.Open(blob, aad)
	if err != nil {
		return nil, err
	}
	if string(plain) == nullDate {
		return nil, nil
	}
	d, err := time.Parse(dateLayout, string(plain))
	if err != nil {
		return nil, ErrCorrupt
	}
	return &d, nil
}

// AAD monta os dados associados de um campo: tabela.coluna + dono. Ex.:
// AAD("expenses.name", 5).
func AAD(field string, ownerID int64) []byte {
	return strconv.AppendInt([]byte(field+":"), ownerID, 10)
}

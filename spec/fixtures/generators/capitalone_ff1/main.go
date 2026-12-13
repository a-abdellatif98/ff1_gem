// Generates spec/fixtures/ff1_capitalone_vectors.json from capitalone/fpe, an independent FF1 implementation.
// Run from this directory: go run . > ../../ff1_capitalone_vectors.json
package main

import (
	"encoding/hex"
	"encoding/json"
	"math"
	"math/rand"
	"os"
	"strings"

	"github.com/capitalone/fpe/ff1"
)

const (
	seed        = 20261213
	casesPerSet = 25
	minDomain   = 1_000_000
	maxTweakLen = 32
	digits      = "0123456789abcdefghijklmnopqrstuvwxyz"
)

type vector struct {
	Key        string `json:"key"`
	Radix      int    `json:"radix"`
	Tweak      string `json:"tweak"`
	Plaintext  string `json:"plaintext"`
	Ciphertext string `json:"ciphertext"`
}

func randomBytes(r *rand.Rand, n int) []byte {
	b := make([]byte, n)
	r.Read(b)
	return b
}

func main() {
	r := rand.New(rand.NewSource(seed))
	vectors := []vector{}
	for _, keyLen := range []int{16, 24, 32} {
		for _, radix := range []int{2, 8, 10, 16, 26, 36, 7, 23} {
			minLen := int(math.Ceil(math.Log(minDomain) / math.Log(float64(radix))))
			for i := 0; i < casesPerSet; i++ {
				key := randomBytes(r, keyLen)
				tweak := randomBytes(r, r.Intn(maxTweakLen+1))
				n := minLen + r.Intn(40)
				var sb strings.Builder
				for j := 0; j < n; j++ {
					sb.WriteByte(digits[r.Intn(radix)])
				}
				cipher, err := ff1.NewCipher(radix, maxTweakLen, key, nil)
				if err != nil {
					panic(err)
				}
				ct, err := cipher.EncryptWithTweak(sb.String(), tweak)
				if err != nil {
					panic(err)
				}
				vectors = append(vectors, vector{hex.EncodeToString(key), radix, hex.EncodeToString(tweak), sb.String(), ct})
			}
		}
	}
	out := json.NewEncoder(os.Stdout)
	out.SetIndent("", "  ")
	if err := out.Encode(map[string]any{
		"source":  "github.com/capitalone/fpe v1.2.1 ff1",
		"seed":    seed,
		"vectors": vectors,
	}); err != nil {
		panic(err)
	}
}

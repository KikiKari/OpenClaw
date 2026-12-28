// abstraction-provenance: {"artifact_sha256": "9b27dd56f6696a5053509f9ad74d87fae0dc541a06fdb845eea4233acd3edb46", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "go"}
// abstractions-manager-cron.sh — portiert nach go
// Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"bufio"
	"fmt"
	"os"
	"strings"
	"syscall"
)

func main() {
	// PATH setzen
	os.Setenv("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin")

	// .env laden (entspricht `set -a; . /home/openclaw/.openclaw/.env; set +a`)
	if err := loadEnvFile("/home/openclaw/.openclaw/.env"); err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Laden von /home/openclaw/.openclaw/.env: %v\n", err)
		os.Exit(1)
	}

	// OPENROUTER_API_KEY muss gesetzt und nicht leer sein
	if os.Getenv("OPENROUTER_API_KEY") == "" {
		fmt.Fprintln(os.Stderr, "OPENROUTER_API_KEY fehlt")
		os.Exit(1)
	}

	// GITHUB_TOKEN mit Fallback-Kette: GITHUB_TOKEN -> GH_TOKEN -> GH_ACCESS_TOKEN -> ""
	tok := os.Getenv("GITHUB_TOKEN")
	if tok == "" {
		tok = os.Getenv("GH_TOKEN")
	}
	if tok == "" {
		tok = os.Getenv("GH_ACCESS_TOKEN")
	}
	os.Setenv("GITHUB_TOKEN", tok)

	// exec /usr/bin/flock --wait 900 <lock> /usr/bin/python3 <script> "$@"
	args := []string{
		"/usr/bin/flock",
		"--wait", "900",
		"/home/openclaw/.openclaw/locks/abstractions-manager.lock",
		"/usr/bin/python3",
		"/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py",
	}
	args = append(args, os.Args[1:]...)

	if err := syscall.Exec("/usr/bin/flock", args, os.Environ()); err != nil {
		fmt.Fprintf(os.Stderr, "exec fehlgeschlagen: %v\n", err)
		os.Exit(1)
	}
}

// loadEnvFile liest eine .env-Datei und exportiert alle darin gesetzten
// Variablen, analog zu `set -a; . file; set +a`.
func loadEnvFile(path string) error {
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	scanner.Buffer(make([]byte, 0, 64*1024), 1024*1024)
	for scanner.Scan() {
		line := strings.TrimRight(scanner.Text(), "\r")
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		line = strings.TrimPrefix(line, "export ")
		eq := strings.IndexByte(line, '=')
		if eq < 0 {
			continue
		}
		key := strings.TrimSpace(line[:eq])
		if key == "" {
			continue
		}
		val := parseValue(line[eq+1:])
		os.Setenv(key, val)
	}
	return scanner.Err()
}

// parseValue entfernt optionale Anführungszeichen und führt bei nicht
// einfach-gequoteten Werten die Variablen-Expansion durch (wie die Shell).
func parseValue(raw string) string {
	raw = strings.TrimSpace(raw)
	if len(raw) >= 2 && raw[0] == '\'' && raw[len(raw)-1] == '\'' {
		// Einfach gequotet: keine Expansion
		return raw[1 : len(raw)-1]
	}
	if len(raw) >= 2 && raw[0] == '"' && raw[len(raw)-1] == '"' {
		return expandEnv(raw[1 : len(raw)-1])
	}
	return expandEnv(raw)
}

// expandEnv ersetzt $NAME und ${NAME} bzw. ${NAME:-default} durch den
// aktuellen Wert der Umgebungsvariable.
func expandEnv(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		if s[i] != '$' {
			b.WriteByte(s[i])
			continue
		}
		if i+1 < len(s) && s[i+1] == '{' {
			end := strings.IndexByte(s[i+2:], '}')
			if end < 0 {
				b.WriteByte(s[i])
				continue
			}
			spec := s[i+2 : i+2+end]
			name := spec
			fallback := ""
			if c := strings.Index(spec, ":-"); c >= 0 {
				name = spec[:c]
				fallback = spec[c+2:]
			}
			v := os.Getenv(name)
			if v == "" {
				v = fallback
			}
			b.WriteString(v)
			i = i + 2 + end
			continue
		}
		j := i + 1
		for j < len(s) && (isAlphaNum(s[j]) || s[j] == '_') {
			j++
		}
		if j == i+1 {
			b.WriteByte(s[i])
			continue
		}
		b.WriteString(os.Getenv(s[i+1 : j]))
		i = j - 1
	}
	return b.String()
}

func isAlphaNum(c byte) bool {
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

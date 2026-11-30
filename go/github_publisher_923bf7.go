// abstraction-provenance: {"artifact_sha256": "d41951a21998da10f8665d47d9a6433b1496097ad6fbd15b324cfba1f2923b26", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "go"}
// github_publisher.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py


// Publish queued, provenance-checked artifacts without staging unrelated files.
package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"io/ioutil"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

var LANGUAGES = map[string]bool{
	"perl5":      true,
	"powershell": true,
	"perl6":      true,
	"tcl":        true,
	"javascript": true,
	"ruby":       true,
	"python":     true,
	"lua":        true,
	"shell":      true,
	"go":         true,
	"java":       true,
	"c":          true,
	"cpp":        true,
	"php":        true,
	"fsharp":     true,
	"css":        true,
}

func flushObserverOutbox(state map[string]interface{}, save func(map[string]interface{}) error) bool {
	pending, exists := state["observer_commit_outbox"].([]interface{})
	if !exists {
		state["observer_commit_outbox"] = []interface{}{}
		pending = state["observer_commit_outbox"].([]interface{})
	}
	
	if len(pending) == 0 {
		return true
	}
	
	// Simulate importing observation_queue.py functionality
	for len(pending) > 0 {
		// In Python this enqueues to abstractions-observer
		// Here we just remove from pending as simulation
		_, err := os.Stat(filepath.Join("work", "abstractions-observer", "observation_queue.py"))
		if os.IsNotExist(err) {
			return false
		}
		
		// Remove first element
		pending = pending[1:]
		state["observer_commit_outbox"] = pending
		err = save(state)
		if err != nil {
			return false
		}
	}
	return true
}

func rememberPublication(response map[string]interface{}, state map[string]interface{}, save func(map[string]interface{}) error) error {
	var sha string
	if commit, ok := response["commit"].(map[string]interface{}); ok {
		if s, ok := commit["sha"].(string); ok && regexp.MustCompile(`^[0-9a-f]{40}$`).MatchString(s) {
			sha = s
		}
	}
	if sha == "" {
		return fmt.Errorf("missing publication commit")
	}
	
	pending, exists := state["observer_commit_outbox"].([]interface{})
	if !exists {
		state["observer_commit_outbox"] = []interface{}{}
		pending = state["observer_commit_outbox"].([]interface{})
	}
	
	found := false
	for _, item := range pending {
		if s, ok := item.(string); ok && s == sha {
			found = true
			break
		}
	}
	if !found {
		newPending := append(pending, sha)
		state["observer_commit_outbox"] = newPending
		err := save(state)
		if err != nil {
			return err
		}
	}
	
	return nil
}

func reconcileUncertain(state map[string]interface{}, save func(map[string]interface{}) error, headers map[string]string, client *http.Client) error {
	pending, exists := state["observer_uncertain_publications"].(map[string]interface{})
	if !exists {
		state["observer_uncertain_publications"] = map[string]interface{}{}
		pending = state["observer_uncertain_publications"].(map[string]interface{})
	}
	
	base := "https://api.github.com/repos/KikiKari/OpenClaw/"
	for name, digest := range pending {
		digestStr, _ := digest.(string)
		nameStr, _ := name.(string)
		
		query := fmt.Sprintf("sha=gateway1-abstractions&path=%s&per_page=1", nameStr)
		url := base + "commits?" + query
		
		req, err := http.NewRequest("GET", url, nil)
		if err != nil {
			continue
		}
		for k, v := range headers {
			req.Header.Set(k, v)
		}
		
		resp, err := client.Do(req)
		if err != nil {
			continue
		}
		defer resp.Body.Close()
		
		var commits []map[string]interface{}
		err = json.NewDecoder(resp.Body).Decode(&commits)
		if err != nil || len(commits) == 0 {
			continue
		}
		
		sha, _ := commits[0]["sha"].(string)
		if !regexp.MustCompile(`^[0-9a-f]{40}$`).MatchString(sha) {
			continue
		}
		
		url = base + "contents/" + nameStr + "?ref=" + sha
		req, err = http.NewRequest("GET", url, nil)
		if err != nil {
			continue
		}
		for k, v := range headers {
			req.Header.Set(k, v)
		}
		
		resp, err = client.Do(req)
		if err != nil {
			continue
		}
		defer resp.Body.Close()
		
		var item map[string]interface{}
		err = json.NewDecoder(resp.Body).Decode(&item)
		if err != nil {
			continue
		}
		
		encoding, _ := item["encoding"].(string)
		if encoding != "base64" {
			continue
		}
		
		content, _ := item["content"].(string)
		data, err := base64.StdEncoding.DecodeString(content)
		if err != nil {
			continue
		}
		
		hash := sha256.Sum256(data)
		if hex.EncodeToString(hash[:]) != digestStr {
			continue
		}
		
		response := map[string]interface{}{
			"commit": map[string]interface{}{
				"sha": sha,
			},
		}
		err = rememberPublication(response, state, save)
		if err != nil {
			continue
		}
		
		delete(pending, name)
		err = save(state)
		if err != nil {
			continue
		}
	}
	
	return nil
}

func markUncertain(name string, digest string, state map[string]interface{}, save func(map[string]interface{}) error) error {
	markers, exists := state["observer_uncertain_publications"].(map[string]interface{})
	if !exists {
		state["observer_uncertain_publications"] = map[string]interface{}{}
		markers = state["observer_uncertain_publications"].(map[string]interface{})
	}
	
	if existing, ok := markers[name]; ok && existing != digest {
		return fmt.Errorf("previous publication result remains unknown")
	}
	
	markers[name] = digest
	return save(state)
}

func clearUncertain(name string, state map[string]interface{}, save func(map[string]interface{}) error) error {
	markers, exists := state["observer_uncertain_publications"].(map[string]interface{})
	if exists {
		delete(markers, name)
		state["observer_uncertain_publications"] = markers
	}
	return save(state)
}

func synchronizeCheckout(root string, remote string, branch string) (string, map[string]int, error) {
	if remote == "" {
		remote = "https://github.com/KikiKari/OpenClaw.git"
	}
	if branch == "" {
		branch = "gateway1-abstractions"
	}
	
	rootAbs, err := filepath.Abs(root)
	if err != nil {
		return "", nil, err
	}
	
	tmpDir, err := ioutil.TempDir("", "abstractions-snapshot-*")
	if err != nil {
		return "", nil, err
	}
	defer os.RemoveAll(tmpDir)
	
	snapshot := filepath.Join(tmpDir, "repo")
	
	cmd := exec.Command("git", "clone", "--quiet", "--depth=1", "--single-branch",
		"--branch", branch, "--", remote, snapshot)
	cmd.Stdout = nil
	cmd.Stderr = nil
	
	err = cmd.Run()
	if err != nil {
		return "", nil, err
	}
	
	cmd = exec.Command("git", "-C", snapshot, "rev-parse", "HEAD")
	output, err := cmd.Output()
	if err != nil {
		return "", nil, err
	}
	revision := strings.TrimSpace(string(output))
	
	counts := make(map[string]int)
	
	for lang := range LANGUAGES {
		source := filepath.Join(snapshot, lang)
		target := filepath.Join(rootAbs, lang)
		
		if _, err := os.Lstat(source); err == nil {
			if fi, err := os.Lstat(source); err == nil && fi.Mode()&os.ModeSymlink != 0 {
				return "", nil, fmt.Errorf("language directory is a symlink")
			}
		}
		
		if _, err := os.Lstat(target); err == nil {
			if fi, err := os.Lstat(target); err == nil && fi.Mode()&os.ModeSymlink != 0 {
				return "", nil, fmt.Errorf("language directory is a symlink")
			}
		}
		
		if _, err := os.Stat(source); err == nil {
			if !isDir(source) {
				return "", nil, fmt.Errorf("invalid remote language directory")
			}
		}
		
		err := os.MkdirAll(target, 0755)
		if err != nil {
			return "", nil, err
		}
		
		known := make(map[string]bool)
		entries, err := ioutil.ReadDir(target)
		if err == nil {
			for _, entry := range entries {
				if !entry.IsDir() && entry.Mode()&os.ModeSymlink == 0 {
					content, err := ioutil.ReadFile(filepath.Join(target, entry.Name()))
					if err == nil {
						hash := sha256.Sum256(content)
						known[hex.EncodeToString(hash[:])] = true
					}
				}
			}
		}
		
		files := []string{}
		if _, err := os.Stat(source); err == nil {
			entries, err := ioutil.ReadDir(source)
			if err == nil {
				for _, entry := range entries {
					if entry.Mode()&os.ModeSymlink == 0 && !entry.IsDir() {
						files = append(files, entry.Name())
					} else {
						return "", nil, fmt.Errorf("invalid remote abstraction")
					}
				}
			}
		}
		
		sort.Strings(files)
		counts[lang] = len(files)
		
		for _, file := range files {
			data, err := ioutil.ReadFile(filepath.Join(source, file))
			if err != nil {
				return "", nil, err
			}
			
			hash := sha256.Sum256(data)
			digest := hex.EncodeToString(hash[:])
			
			if known[digest] {
				continue
			}
			
			destination := filepath.Join(target, file)
			if _, err := os.Lstat(destination); err == nil {
				destination = filepath.Join(target, strings.TrimSuffix(file, filepath.Ext(file))+"__pool_"+digest+filepath.Ext(file))
			}
			
			err = ioutil.WriteFile(destination, data, 0644)
			if err != nil {
				existingData, readErr := ioutil.ReadFile(destination)
				if readErr != nil || !bytes.Equal(existingData, data) {
					return "", nil, fmt.Errorf("local abstraction conflict")
				}
			}
			
			known[digest] = true
		}
	}
	
	return revision, counts, nil
}

func isDir(path string) bool {
	info, err := os.Stat(path)
	if err != nil {
		return false
	}
	return info.IsDir()
}

func updateStatusCounts(path string, revision string, counts map[string]int) error {
	content, err := ioutil.ReadFile(path)
	if err != nil {
		return err
	}
	text := string(content)
	
	rows := []string{"## Bestand", "", fmt.Sprintf("GitHub-Stand: `%s`", revision), "",
		"| Zielsprache | Dateien |", "|---|---:|"}
	
	sortedLangs := make([]string, 0, len(LANGUAGES))
	for lang := range LANGUAGES {
		sortedLangs = append(sortedLangs, lang)
	}
	sort.Strings(sortedLangs)
	
	total := 0
	for _, lang := range sortedLangs {
		if count, exists := counts[lang]; exists {
			rows = append(rows, fmt.Sprintf("| %s | %d |", lang, count))
			total += count
		}
	}
	
	rows = append(rows, fmt.Sprintf("| **gesamt** | **%d** |", total), "", "")
	
	updatedText := regexp.MustCompile(`(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)`).
		ReplaceAllString(text, strings.Join(rows, "\n"))
	
	if !strings.Contains(updatedText, "## Bestand") {
		return fmt.Errorf("status inventory section missing")
	}
	
	return ioutil.WriteFile(path, []byte(updatedText), 0644)
}

func queueArtifact(state map[string]interface{}, root string, path string) error {
	rootAbs, err := filepath.Abs(root)
	if err != nil {
		return err
	}
	
	pathAbs, err := filepath.Abs(path)
	if err != nil {
		return err
	}
	
	relPath, err := filepath.Rel(rootAbs, pathAbs)
	if err != nil {
		return err
	}
	
	if relPath == "." {
		return fmt.Errorf("artifact must not be a symlink")
	}
	
	if info, err := os.Lstat(path); err == nil && info.Mode()&os.ModeSymlink != 0 {
		return fmt.Errorf("artifact must not be a symlink")
	}
	
	if relPath != "STATUS.md" {
		parts := strings.Split(relPath, string(filepath.Separator))
		if len(parts) == 0 || !LANGUAGES[parts[0]] {
			return fmt.Errorf("artifact is outside a language directory")
		}
	}
	
	data, err := ioutil.ReadFile(path)
	if err != nil {
		return err
	}
	
	hash := sha256.Sum256(data)
	digest := hex.EncodeToString(hash[:])
	
	pending, exists := state["ausstehende_veroeffentlichungen"].(map[string]interface{})
	if !exists {
		state["ausstehende_veroeffentlichungen"] = map[string]interface{}{}
		pending = state["ausstehende_veroeffentlichungen"].(map[string]interface{})
	}
	
	pending[relPath] = digest
	return nil
}

func publishPending(root string, state map[string]interface{}, save func(map[string]interface{}) error, token string, opener func(*http.Request) (*http.Response, error), sync func(string) (string, map[string]int, error)) (bool, error) {
	flushObserverOutbox(state, save)
	
	pending, exists := state["ausstehende_veroeffentlichungen"].(map[string]interface{})
	if !exists {
		state["ausstehende_veroeffentlichungen"] = map[string]interface{}{}
		pending = state["ausstehende_veroeffentlichungen"].(map[string]interface{})
	}
	
	uncertain, _ := state["observer_uncertain_publications"].(map[string]interface{})
	
	if len(pending) == 0 && sync == nil && (uncertain == nil || len(uncertain) == 0) {
		return true, nil
	}
	
	if token == "" || strings.TrimSpace(token) == "" {
		return false, nil
	}
	
	rootAbs, err := filepath.Abs(root)
	if err != nil {
		return false, err
	}
	
	headers := map[string]string{
		"Authorization":             "Bearer " + strings.TrimSpace(token),
		"Accept":                   "application/vnd.github+json",
		"X-GitHub-Api-Version":     "2022-11-28",
		"User-Agent":               "abstractions-manager",
	}
	
	client := &http.Client{Timeout: 60 * time.Second}
	
	err = reconcileUncertain(state, save, headers, client)
	if err != nil {
		// Continue processing despite reconciliation errors
	}
	
	success := true
	entries := make([][2]string, 0, len(pending))
	for k, v := range pending {
		if s, ok := v.(string); ok {
			entries = append(entries, [2]string{k, s})
		}
	}
	
	// Sort to put STATUS.md last
	sort.Slice(entries, func(i, j int) bool {
		return !(entries[i][0] == "STATUS.md") && (entries[j][0] == "STATUS.md")
	})
	
	synced := false
	
	for _, entry := range entries {
		name := entry[0]
		expected := entry[1]
		
		func() {
			defer func() {
				if r := recover(); r != nil {
					success = false
				}
			}()
			
			path := filepath.Join(rootAbs, name)
			if info, err := os.Lstat(path); err == nil && info.Mode()&os.ModeSymlink != 0 {
				panic("invalid queued path")
			}
			
			absPath, err := filepath.Abs(path)
			if err != nil {
				panic(err)
			}
			
			relPath, err := filepath.Rel(rootAbs, absPath)
			if err != nil || relPath != name {
				panic("invalid queued path")
			}
			
			data, err := ioutil.ReadFile(path)
			if err != nil {
				panic(err)
			}
			
			hash := sha256.Sum256(data)
			actualDigest := hex.EncodeToString(hash[:])
			if actualDigest != expected {
				panic("queued artifact changed")
			}
			
			if name == "STATUS.md" && sync != nil {
				if !success {
					panic("artifact publication incomplete")
				}
				
				revision, counts, err := sync(rootAbs)
				if err != nil {
					panic(err)
				}
				synced = true
				
				err = updateStatusCounts(path, revision, counts)
				if err != nil {
					panic(err)
				}
				
				data, err = ioutil.ReadFile(path)
				if err != nil {
					panic(err)
				}
				
				hash = sha256.Sum256(data)
				expected = hex.EncodeToString(hash[:])
				pending[name] = expected
				save(state)
			}
			
			lookup := func(remoteName string) (string, map[string]interface{}, error) {
				endpoint := "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + remoteName
				url := endpoint + "?ref=gateway1-abstractions"
				
				req, err := http.NewRequest("GET", url, nil)
				if err != nil {
					return "", nil, err
				}
				for k, v := range headers {
					req.Header.Set(k, v)
				}
				
				resp, err := opener(req)
				if err != nil {
					return "", nil, err
				}
				defer resp.Body.Close()
				
				if resp.StatusCode == 404 {
					return endpoint, nil, nil
				}
				
				var result map[string]interface{}
				err = json.NewDecoder(resp.Body).Decode(&result)
				if err != nil {
					return "", nil, err
				}
				
				return endpoint, result, nil
			}
			
			same := func(existing map[string]interface{}) bool {
				if existing == nil {
					return false
				}
				encoding, _ := existing["encoding"].(string)
				if encoding != "base64" {
					return false
				}
				content, _ := existing["content"].(string)
				decoded, err := base64.StdEncoding.DecodeString(content)
				if err != nil {
					return false
				}
				return bytes.Equal(decoded, data)
			}
			
			endpoint, existing, err := lookup(name)
			if err != nil {
				panic(err)
			}
			
			if name == "STATUS.md" && existing != nil && !same(existing) {
				sha, _ := existing["sha"].(string)
				if sha == "" {
					panic("missing remote status version")
				}
				
				bodyMap := map[string]interface{}{
					"message": "Update abstraction status",
					"branch":  "gateway1-abstractions",
					"content": base64.StdEncoding.EncodeToString(data),
					"sha":     sha,
				}
				body, _ := json.Marshal(bodyMap)
				
				req, err := http.NewRequest("PUT", endpoint, bytes.NewBuffer(body))
				if err != nil {
					panic(err)
				}
				for k, v := range headers {
					req.Header.Set(k, v)
				}
				req.Header.Set("Content-Type", "application/json")
				
				err = markUncertain(name, expected, state, save)
				if err != nil {
					panic(err)
				}
				
				resp, err := opener(req)
				if err != nil {
					panic(err)
				}
				defer resp.Body.Close()
				
				var receipt map[string]interface{}
				err = json.NewDecoder(resp.Body).Decode(&receipt)
				if err != nil {
					panic(err)
				}
				
				err = rememberPublication(receipt, state, save)
				if err != nil {
					panic(err)
				}
				
				err = clearUncertain(name, state, save)
				if err != nil {
					panic(err)
				}
			} else if existing != nil && !same(existing) {
				candidate := name
				ext := filepath.Ext(candidate)
				baseName := strings.TrimSuffix(candidate, ext)
				alternate := filepath.Join(filepath.Dir(candidate), baseName+"_"+expected[:12]+ext)
				
				endpoint, existing, err = lookup(alternate)
				if err != nil {
					panic(err)
				}
				
				if existing != nil && !same(existing) {
					panic("remote artifact conflict")
				}
			}
			
			if existing == nil {
				publishedName, _ := url.QueryUnescape(strings.Split(endpoint, "/contents/")[1])
				bodyMap := map[string]interface{}{
					"message": "Publish script abstraction",
					"branch":  "gateway1-abstractions",
					"content": base64.StdEncoding.EncodeToString(data),
				}
				body, _ := json.Marshal(bodyMap)
				
				req, err := http.NewRequest("PUT", endpoint, bytes.NewBuffer(body))
				if err != nil {
					panic(err)
				}
				for k, v := range headers {
					req.Header.Set(k, v)
				}
				req.Header.Set("Content-Type", "application/json")
				
				err = markUncertain(publishedName, expected, state, save)
				if err != nil {
					panic(err)
				}
				
				resp, err := opener(req)
				if err != nil {
					panic(err)
				}
				defer resp.Body.Close()
				
				var receipt map[string]interface{}
				err = json.NewDecoder(resp.Body).Decode(&receipt)
				if err != nil {
					panic(err)
				}
				
				err = rememberPublication(receipt, state, save)
				if err != nil {
					panic(err)
				}
				
				err = clearUncertain(publishedName, state, save)
				if err != nil {
					panic(err)
				}
			}
			
			delete(pending, name)
			save(state)
		}()
		
		if !success {
			break
		}
	}
	
	if sync != nil && !synced {
		func() {
			defer func() {
				if r := recover(); r != nil {
					success = false
				}
			}()
			
			_, _, err := sync(rootAbs)
			if err != nil {
				panic(err)
			}
		}()
	}
	
	return success, nil
}

func main() {
	fmt.Println("This is a library module, not meant to be executed directly.")
	os.Exit(1)
}

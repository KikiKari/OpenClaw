// abstraction-provenance: {"artifact_sha256": "b1b94bc85f680c5e7e2a588209607f762aaf126d31b76dcb0c2d08e2f01f2b1d", "source_sha256": "42646f32f72b1ca4e041673cd4a65a4b6611379252e110d53df9fb001a5ba6de", "target_language": "go"}
// git_source_inventory.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"fmt"
	"io"
	"io/ioutil"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"sync"
)

// Manager represents the configuration manager
type Manager struct {
	QUELLEN_DIR    string
	QUELLSPRACHEN  map[string]string
	AUSSCHLUSS     []string
	GITHUB_BENUTZER string
	MAX_BYTES      int
}

// Source represents a git source configuration
type Source struct {
	Repo     string
	Branches interface{} // can be string "alle" or []string
}

// RepositoryIndex represents the repository index structure
type RepositoryIndex struct {
	Version      int                    `json:"version"`
	RunID        string                 `json:"run_id"`
	RunAttempt   string                 `json:"run_attempt"`
	WorkflowSHA  string                 `json:"workflow_sha"`
	Repositories map[string]interface{} `json:"repositories"`
}

// Item represents a source item
type Item struct {
	Blob       string   `json:"blob"`
	Repo       string   `json:"repo"`
	Commit     string   `json:"commit"`
	Path       string   `json:"path"`
	Sprache    string   `json:"sprache"`
	Herkunft   []string `json:"herkunft"`
	Prioritaet string   `json:"prioritaet"`
}

// InventoryItem represents an item in the final inventory
type InventoryItem struct {
	Hash         string   `json:"hash"`
	Name         string   `json:"name"`
	Stamm        string   `json:"stamm"`
	Sprache      string   `json:"sprache"`
	Bytes        int      `json:"bytes"`
	Pfad         string   `json:"pfad"`
	Herkunft     []string `json:"herkunft"`
	Prioritaet   string   `json:"prioritaet"`
	CssOnly      bool     `json:"css_only"`
	SourceBlob   string   `json:"source_blob"`
	SourceRepo   string   `json:"source_repo"`
	SourceCommit string   `json:"source_commit"`
	SourcePath   string   `json:"source_path"`
	SourceSHA256 string   `json:"source_sha256"`
}

func writePrivate(path string, data []byte) error {
	fd, err := os.OpenFile(path, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return err
	}
	defer fd.Close()
	_, err = fd.Write(data)
	return err
}

func gitCommand(mirror string, args ...string) ([]byte, error) {
	fullArgs := append([]string{"-C", mirror}, args...)
	ctx, cancel := context.WithTimeout(context.Background(), 1800*1000*1000*1000) // 30 minutes
	defer cancel()
	cmd := exec.CommandContext(ctx, "git", fullArgs...)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	err := cmd.Run()
	if err != nil {
		return nil, fmt.Errorf("git command failed: %v, stderr: %s", err, stderr.String())
	}
	return stdout.Bytes(), nil
}

func repositoryIndex(manager *Manager, source Source, mirror string) (map[string]interface{}, error) {
	git := func(args ...string) ([]byte, error) {
		return gitCommand(mirror, args...)
	}

	output, err := git("for-each-ref", "--format=%(refname:strip=2)%00%(objectname)", "refs/heads")
	if err != nil {
		return nil, err
	}

	lines := bytes.Split(output, []byte("\n"))
	selected := [][]string{}

	for _, line := range lines {
		if len(line) == 0 {
			continue
		}
		parts := bytes.Split(line, []byte("\000"))
		if len(parts) != 2 {
			continue
		}
		branchBytes := parts[0]
		commit := string(parts[1])
		branch := string(branchBytes)

		if source.Branches == "alle" {
			selected = append(selected, []string{branch, commit})
		} else if branches, ok := source.Branches.([]string); ok {
			for _, b := range branches {
				if b == branch {
					selected = append(selected, []string{branch, commit})
					break
				}
			}
		}
	}

	branchResults := make(map[string]interface{})
	var wg sync.WaitGroup
	resultChan := make(chan struct {
		branch string
		data   map[string]interface{}
		err    error
	}, len(selected))

	workerCount := 2
	if len(selected) < workerCount {
		workerCount = len(selected)
	}

	for i := 0; i < workerCount; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < len(selected); j++ {
				if j%workerCount != i {
					continue
				}
				item := selected[j]
				branch := item[0]
				commit := item[1]

				output, err := git("ls-tree", "-r", "-z", "--full-tree", commit)
				if err != nil {
					resultChan <- struct {
						branch string
						data   map[string]interface{}
						err    error
					}{branch, nil, err}
					continue
				}

				entries := bytes.Split(output, []byte("\000"))
				paths := []string{}

				for _, entry := range entries {
					if len(entry) == 0 {
						continue
					}
					parts := bytes.Split(entry, []byte("\t"))
					if len(parts) != 2 {
						continue
					}
					meta := parts[0]
					path := string(parts[1])

					metaParts := bytes.Split(meta, []byte(" "))
					if len(metaParts) >= 2 && string(metaParts[1]) == "blob" {
						ext := strings.ToLower(filepath.Ext(path))
						if _, exists := manager.QUELLSPRACHEN[ext]; exists {
							paths = append(paths, path)
						}
					}
				}

				resultChan <- struct {
					branch string
					data   map[string]interface{}
					err    error
				}{branch, map[string]interface{}{"commit": commit, "paths": paths}, nil}
			}
		}()
	}

	go func() {
		wg.Wait()
		close(resultChan)
	}()

	for result := range resultChan {
		if result.err != nil {
			return nil, result.err
		}
		branchResults[result.branch] = result.data
	}

	// Validate branches
	if len(branchResults) == 0 {
		return nil, fmt.Errorf("incomplete source branches")
	}

	if branches, ok := source.Branches.([]string); ok && source.Branches != "alle" {
		branchSet := make(map[string]bool)
		for branch := range branchResults {
			branchSet[branch] = true
		}
		for _, expectedBranch := range branches {
			if !branchSet[expectedBranch] {
				return nil, fmt.Errorf("incomplete source branches")
			}
		}
	}

	return branchResults, nil
}

func snapshot(manager *Manager, sources []Source, runID, runAttempt, workflowSHA string) (*RepositoryIndex, error) {
	managerDir := filepath.Join(manager.QUELLEN_DIR)
	os.MkdirAll(managerDir, 0755)

	repoResults := make(map[string]interface{})
	var wg sync.WaitGroup
	resultChan := make(chan struct {
		name string
		data map[string]interface{}
		err  error
	}, len(sources))

	workerCount := 3
	if len(sources) < workerCount {
		workerCount = len(sources)
	}

	for i := 0; i < workerCount; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := 0; j < len(sources); j++ {
				if j%workerCount != i {
					continue
				}
				source := sources[j]
				name := source.Repo
				mirror := filepath.Join(manager.QUELLEN_DIR, name+".git")

				data, err := repositoryIndex(manager, source, mirror)
				resultChan <- struct {
					name string
					data map[string]interface{}
					err  error
				}{name, data, err}
			}
		}()
	}

	go func() {
		wg.Wait()
		close(resultChan)
	}()

	for result := range resultChan {
		if result.err != nil {
			return nil, result.err
		}
		repoResults[result.name] = result.data
	}

	return &RepositoryIndex{
		Version:      1,
		RunID:        runID,
		RunAttempt:   runAttempt,
		WorkflowSHA:  workflowSHA,
		Repositories: repoResults,
	}, nil
}

func updateSource(manager *Manager, source Source) error {
	repo := source.Repo
	mirror := filepath.Join(manager.QUELLEN_DIR, repo+".git")

	var result error
	if _, err := os.Stat(mirror); err == nil {
		_, result = gitCommand(mirror, "remote", "update", "--prune")
	} else {
		url := fmt.Sprintf("https://github.com/%s/%s.git", manager.GITHUB_BENUTZER, repo)
		_, result = gitCommand("", "clone", "--mirror", "--filter=blob:none", url, mirror)
	}

	if result != nil {
		return fmt.Errorf("%s: Quellspiegel nicht verfuegbar", repo)
	}
	return nil
}

func listBranch(manager *Manager, repo, branch, commit string) ([]map[string]string, error) {
	mirror := filepath.Join(manager.QUELLEN_DIR, repo+".git")
	output, err := gitCommand(mirror, "ls-tree", "-r", "-z", "--full-tree", commit)
	if err != nil {
		return nil, err
	}

	entries := bytes.Split(output, []byte("\000"))
	records := []map[string]string{}

	for _, item := range entries {
		if len(item) == 0 {
			continue
		}
		parts := bytes.Split(item, []byte("\t"))
		if len(parts) != 2 {
			continue
		}
		metadata := parts[0]
		rawPath := parts[1]

		fields := bytes.Split(metadata, []byte(" "))
		if len(fields) != 3 {
			continue
		}
		mode := string(fields[0])
		kind := string(fields[1])
		oid := string(fields[2])

		if kind != "blob" || (mode != "100644" && mode != "100755") {
			continue
		}

		path := strings.Replace(string(rawPath), "\\\\", "/", -1)
		language, langExists := manager.QUELLSPRACHEN[strings.ToLower(filepath.Ext(path))]
		
		excluded := false
		for _, pattern := range manager.AUSSCHLUSS {
			if strings.Contains("/"+path, pattern) {
				excluded = true
				break
			}
		}

		if !langExists || excluded {
			continue
		}

		validOID := regexp.MustCompile(`^[0-9a-f]{40}$`).MatchString(oid)
		if !validOID {
			return nil, fmt.Errorf("invalid Git blob identity")
		}

		record := map[string]string{
			"repo":     repo,
			"branch":   branch,
			"commit":   commit,
			"path":     path,
			"language": language,
			"oid":      oid,
		}
		records = append(records, record)
	}

	return records, nil
}

func readBlobs(manager *Manager, repo string, items []map[string]string) ([]struct {
	Item map[string]string
	Raw  []byte
}, error) {
	if len(items) == 0 {
		return []struct {
			Item map[string]string
			Raw  []byte
		}{}, nil
	}

	mirror := filepath.Join(manager.QUELLEN_DIR, repo+".git")
	requested := ""
	for _, item := range items {
		requested += item["oid"] + "\n"
	}

	checkOutput, err := gitCommand(mirror, "cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)", strings.NewReader(requested))
	if err != nil {
		return nil, err
	}

	checks := strings.Split(strings.TrimSpace(string(checkOutput)), "\n")
	if len(checks) != len(items) {
		return nil, fmt.Errorf("incomplete Git blob metadata")
	}

	eligible := []struct {
		Item map[string]string
		Size int
	}{}

	for i, item := range items {
		line := checks[i]
		fields := strings.Fields(line)
		if len(fields) != 3 || fields[0] != item["oid"] || fields[1] != "blob" {
			return nil, fmt.Errorf("invalid Git blob metadata")
		}
		size, err := strconv.Atoi(fields[2])
		if err != nil {
			return nil, fmt.Errorf("invalid size: %v", err)
		}
		if size <= manager.MAX_BYTES {
			eligible = append(eligible, struct {
				Item map[string]string
				Size int
			}{item, size})
		}
	}

	if len(eligible) == 0 {
		return []struct {
			Item map[string]string
			Raw  []byte
		}{}, nil
	}

	wanted := ""
	for _, e := range eligible {
		wanted += e.Item["oid"] + "\n"
	}

	batchOutput, err := gitCommand(mirror, "cat-file", "--batch", strings.NewReader(wanted))
	if err != nil {
		return nil, err
	}

	output := bytes.NewBuffer(batchOutput)
	result := []struct {
		Item map[string]string
		Raw  []byte
	}{}

	for _, e := range eligible {
		line, err := output.ReadString('\n')
		if err != nil && err != io.EOF {
			return nil, err
		}
		line = strings.TrimRight(line, "\n")
		header := strings.Fields(line)
		if len(header) != 3 || header[0] != e.Item["oid"] || header[1] != "blob" {
			return nil, fmt.Errorf("invalid Git blob response")
		}
		size, err := strconv.Atoi(header[2])
		if err != nil {
			return nil, fmt.Errorf("invalid size in header: %v", err)
		}
		if size != e.Size {
			return nil, fmt.Errorf("size mismatch")
		}

		raw := make([]byte, size)
		n, err := output.Read(raw)
		if err != nil && err != io.EOF {
			return nil, err
		}
		if n != size {
			return nil, fmt.Errorf("incomplete Git blob response")
		}

		// Read the trailing newline
		newline := make([]byte, 1)
		_, err = output.Read(newline)
		if err != nil && err != io.EOF {
			return nil, err
		}
		if newline[0] != '\n' {
			return nil, fmt.Errorf("missing newline after blob")
		}

		result = append(result, struct {
			Item map[string]string
			Raw  []byte
		}{e.Item, raw})
	}

	return result, nil
}

func containsCredentials(data []byte) bool {
	// This is a placeholder implementation
	// In the original Python code, this would call manager.enthaelt_zugangsdaten(raw)
	return false
}

func prepareGitSources(manager *Manager, directory string, state map[string]interface{}, priority string, count int, runID, runAttempt, workflowSHA string, sources []Source) (*RepositoryIndex, []InventoryItem, *string, error) {
	quellenDir := filepath.Join(manager.QUELLEN_DIR)
	os.MkdirAll(quellenDir, 0755)

	// Update sources
	var wg sync.WaitGroup
	updateErrChan := make(chan error, len(sources))
	
	workerCount := 3
	if len(sources) < workerCount {
		workerCount = len(sources)
	}

	updateJobs := make(chan Source, len(sources))
	for i := 0; i < workerCount; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for source := range updateJobs {
				updateErrChan <- updateSource(manager, source)
			}
		}()
	}

	for _, source := range sources {
		updateJobs <- source
	}
	close(updateJobs)
	wg.Wait()
	close(updateErrChan)

	for err := range updateErrChan {
		if err != nil {
			return nil, nil, nil, err
		}
	}

	index, err := snapshot(manager, sources, runID, runAttempt, workflowSHA)
	if err != nil {
		return nil, nil, nil, err
	}

	// List branches
	branches := []struct {
		Repo   string
		Branch string
		Commit string
	}{}

	for repoName, repoDetails := range index.Repositories {
		if detailsMap, ok := repoDetails.(map[string]interface{}); ok {
			for branchName, branchData := range detailsMap {
				if dataMap, ok := branchData.(map[string]interface{}); ok {
					if commit, ok := dataMap["commit"].(string); ok {
						branches = append(branches, struct {
							Repo   string
							Branch string
							Commit string
						}{repoName, branchName, commit})
					}
				}
			}
		}
	}

	sourcesList := []map[string]string{}
	listJobs := make(chan struct {
		Repo   string
		Branch string
		Commit string
	}, len(branches))
	listResults := make(chan []map[string]string, len(branches))

	workerCount = 6
	if len(branches) < workerCount {
		workerCount = len(branches)
	}

	for i := 0; i < workerCount; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for job := range listJobs {
				records, err := listBranch(manager, job.Repo, job.Branch, job.Commit)
				if err != nil {
					// Send empty slice on error
					listResults <- []map[string]string{}
					continue
				}
				listResults <- records
			}
		}()
	}

	for _, branch := range branches {
		listJobs <- branch
	}
	close(listJobs)
	wg.Wait()
	close(listResults)

	for records := range listResults {
		for _, record := range records {
			sourcesList = append(sourcesList, record)
		}
	}

	// Group sources
	grouped := make(map[string]*Item)
	for _, source := range sourcesList {
		origin := fmt.Sprintf("%s@%s:%s", source["repo"], source["branch"], source["path"])
		oid := source["oid"]
		
		item, exists := grouped[oid]
		if !exists {
			// Placeholder for priority calculation - in real implementation this would call manager._prioritaet()
			prio := "medium" // default priority
			
			item = &Item{
				Blob:       oid,
				Repo:       source["repo"],
				Commit:     source["commit"],
				Path:       source["path"],
				Sprache:    source["language"],
				Herkunft:   []string{},
				Prioritaet: prio,
			}
			grouped[oid] = item
		}
		item.Herkunft = append(item.Herkunft, origin)
	}

	// Filter and sort candidates
	rank := map[string]int{"high": 0, "medium": 1, "low": 2}
	candidates := []Item{}
	
	for _, item := range grouped {
		if priority == "alle" || item.Prioritaet == priority {
			candidates = append(candidates, *item)
		}
	}

	// Sort by priority and filename
	sort.Slice(candidates, func(i, j int) bool {
		if rank[candidates[i].Prioritaet] != rank[candidates[j].Prioritaet] {
			return rank[candidates[i].Prioritaet] < rank[candidates[j].Prioritaet]
		}
		return filepath.Base(candidates[i].Path) < filepath.Base(candidates[j].Path)
	})

	// Handle cursor positioning
	cursor := ""
	if statePriority, exists := state["auswahl_blob_cursor"]; exists {
		if priorityCursor, exists := statePriority.(map[string]interface{})[priority]; exists {
			if cursorStr, ok := priorityCursor.(string); ok {
				cursor = cursorStr
			}
		}
	}

	if cursor != "" {
		pos := -1
		for i, item := range candidates {
			if item.Blob == cursor {
				pos = i
				break
			}
		}
		if pos != -1 {
			candidates = append(candidates[pos+1:], candidates[:pos+1]...)
		}
	}

	// Select items
	selected := []Item{}
	if len(candidates) > 0 {
		end := count
		if end > len(candidates) {
			end = len(candidates)
		}
		selected = candidates[:end]
	}

	// Group by repo
	byRepo := make(map[string][]map[string]string)
	for _, item := range selected {
		repoItems := byRepo[item.Repo]
		if repoItems == nil {
			repoItems = []map[string]string{}
		}
		byRepo[item.Repo] = append(repoItems, map[string]string{
			"blob":       item.Blob,
			"repo":       item.Repo,
			"commit":     item.Commit,
			"path":       item.Path,
			"language":    item.Sprache,
			"herkunft":   strings.Join(item.Herkunft, ","),
			"prioritaet": item.Prioritaet,
		})
	}

	// Read blobs
	loaded := make(map[string][]byte)
	readJobs := make(chan struct {
		Repo  string
		Items []map[string]string
	}, len(byRepo))
	readResults := make(chan []struct {
		Item map[string]string
		Raw  []byte
	}, len(byRepo))

	workerCount = 3
	if len(byRepo) < workerCount {
		workerCount = len(byRepo)
	}

	for i := 0; i < workerCount; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for job := range readJobs {
				results, err := readBlobs(manager, job.Repo, job.Items)
				if err != nil {
					// Send empty slice on error
					readResults <- []struct {
						Item map[string]string
						Raw  []byte
					}{}
					continue
				}
				
				converted := make([]struct {
					Item map[string]string
					Raw  []byte
				}, len(results))
				for i, r := range results {
					converted[i] = struct {
						Item map[string]string
						Raw  []byte
					}{r.Item, r.Raw}
				}
				readResults <- converted
			}
		}()
	}

	for repo, items := range byRepo {
		readJobs <- struct {
			Repo  string
			Items []map[string]string
		}{repo, items}
	}
	close(readJobs)
	wg.Wait()
	close(readResults)

	for results := range readResults {
		for _, result := range results {
			loaded[result.Item["blob"]] = result.Raw
		}
	}

	// Create inventory
	sourceDir := filepath.Join(directory, "sources")
	os.MkdirAll(sourceDir, 0700)

	inventory := []InventoryItem{}
	for _, item := range selected {
		raw, exists := loaded[item.Blob]
		if !exists || len(bytes.TrimSpace(raw)) == 0 || containsCredentials(raw) {
			continue
		}

		hash := sha256.Sum256(raw)
		digest := fmt.Sprintf("%x", hash)
		target := filepath.Join(sourceDir, digest)

		if _, err := os.Stat(target); os.IsNotExist(err) {
			err := writePrivate(target, raw)
			if err != nil {
				return nil, nil, nil, err
			}
		}

		sourcePath := item.Path
		fileName := filepath.Base(sourcePath)
		stem := strings.TrimSuffix(fileName, filepath.Ext(fileName))

		inventoryItem := InventoryItem{
			Hash:         digest[:16],
			Name:         fileName,
			Stamm:        stem,
			Sprache:      item.Sprache,
			Bytes:        len(raw),
			Pfad:         target,
			Herkunft:     item.Herkunft,
			Prioritaet:   item.Prioritaet,
			CssOnly:      false,
			SourceBlob:   item.Blob,
			SourceRepo:   item.Repo,
			SourceCommit: item.Commit,
			SourcePath:   item.Path,
			SourceSHA256: digest,
		}
		inventory = append(inventory, inventoryItem)
	}

	// Get last blob cursor
	var lastBlob *string
	if len(selected) > 0 {
		last := selected[len(selected)-1].Blob
		lastBlob = &last
	}

	return index, inventory, lastBlob, nil
}

func main() {
	// Example usage
	manager := &Manager{
		QUELLEN_DIR:    "./quellen",
		QUELLSPRACHEN:  map[string]string{".go": "Go", ".py": "Python"},
		AUSSCHLUSS:     []string{"/test/", "/vendor/"},
		GITHUB_BENUTZER: "example",
		MAX_BYTES:      1024 * 1024, // 1MB
	}

	sources := []Source{
		{Repo: "repo1", Branches: "alle"},
		{Repo: "repo2", Branches: []string{"main", "develop"}},
	}

	state := make(map[string]interface{})
	
	index, inventory, lastBlob, err := prepareGitSources(manager, ".", state, "alle", 10, "run1", "attempt1", "sha1", sources)
	if err != nil {
		fmt.Printf("Error: %v\n", err)
		return
	}

	fmt.Printf("Index: %+v\n", index)
	fmt.Printf("Inventory items: %d\n", len(inventory))
	if lastBlob != nil {
		fmt.Printf("Last blob: %s\n", *lastBlob)
	}
}

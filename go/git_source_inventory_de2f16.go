// abstraction-provenance: {"artifact_sha256": "68f39f7c5e68c27cd53fbf2732339d2464fa957be8dd44eb2baaeed8d44905ff", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "go"}
// git_source_inventory.py — portiert nach go
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

type Source struct {
	Repo     string
	Branches interface{} // "alle" oder []string
}

type BranchInfo struct {
	Commit string   `json:"commit"`
	Paths  []string `json:"paths"`
}

type RepositoryIndex struct {
	Branches map[string]BranchInfo `json:"-"`
	Order    []string              `json:"-"`
}

type SnapshotIndex struct {
	Version      int                         `json:"version"`
	RunID        interface{}                 `json:"run_id"`
	RunAttempt   interface{}                 `json:"run_attempt"`
	WorkflowSHA  interface{}                 `json:"workflow_sha"`
	Repositories map[string]RepositoryIndex  `json:"-"`
}

type InventoryEntry struct {
	Hash        string   `json:"hash"`
	Name        string   `json:"name"`
	Stamm       string   `json:"stamm"`
	Sprache     string   `json:"sprache"`
	Bytes       int      `json:"bytes"`
	Pfad        string   `json:"pfad"`
	Herkunft    []string `json:"herkunft"`
	Prioritaet  string   `json:"prioritaet"`
	CSSOnly     bool     `json:"css_only"`
	SourceBlob  string   `json:"source_blob"`
	SourceRepo  string   `json:"source_repo"`
	SourceCommit string  `json:"source_commit"`
	SourcePath  string   `json:"source_path"`
	SourceSHA256 string  `json:"source_sha256"`
}

type Manager struct {
	QUELLEN_DIR     string
	QUELLEN         []Source
	GITHUB_BENUTZER string
	QUELLSPRACHEN   map[string]string
	AUSSCHLUSS      []string
	MAX_BYTES       int64

	// GitFunc entspricht dem Git-Aufruf des Managers für Update- und Klonvorgänge.
	GitFunc                 func(args []string, directory string) error
	PrioritaetFunc          func(pfad, sprache string) string
	EnthaeltZugangsdatenFunc func(raw []byte) bool
}

type blobItem struct {
	Blob        string
	Repo        string
	Commit      string
	Path        string
	Sprache     string
	Herkunft    []string
	Prioritaet  string
}

type sourceRecord struct {
	Repo   string
	Branch string
	Commit string
	Path   string
	Sprache string
	Blob   string
}

func (m *Manager) git(mirror string, args ...string) ([]byte, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 1800*time.Second)
	defer cancel()

	allArgs := append([]string{"-C", mirror}, args...)
	cmd := exec.CommandContext(ctx, "git", allArgs...)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		if ctx.Err() != nil {
			return nil, fmt.Errorf("git command timed out: %w", ctx.Err())
		}
		return nil, fmt.Errorf("git command failed: %w: %s", err, strings.TrimSpace(stderr.String()))
	}
	return stdout.Bytes(), nil
}

func (m *Manager) runManagerGit(args []string, directory string) error {
	if m.GitFunc != nil {
		return m.GitFunc(args, directory)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 1800*time.Second)
	defer cancel()
	var cmd *exec.Cmd
	if directory != "" {
		cmd = exec.CommandContext(ctx, "git", append([]string{"-C", directory}, args...)...)
	} else {
		cmd = exec.CommandContext(ctx, "git", args...)
	}
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		if ctx.Err() != nil {
			return fmt.Errorf("git command timed out: %w", ctx.Err())
		}
		return fmt.Errorf("git command failed: %w: %s", err, strings.TrimSpace(stderr.String()))
	}
	return nil
}

func (m *Manager) priority(pfad, sprache string) string {
	if m.PrioritaetFunc != nil {
		return m.PrioritaetFunc(pfad, sprache)
	}
	return "low"
}

func (m *Manager) containsCredentials(raw []byte) bool {
	return m.EnthaeltZugangsdatenFunc != nil && m.EnthaeltZugangsdatenFunc(raw)
}

func sourceName(source Source) string {
	return source.Repo
}

func branchSelected(branches interface{}, branch string) bool {
	switch value := branches.(type) {
	case string:
		return value == "alle"
	case []string:
		for _, candidate := range value {
			if candidate == branch {
				return true
			}
		}
	case []interface{}:
		for _, candidate := range value {
			if text, ok := candidate.(string); ok && text == branch {
				return true
			}
		}
	}
	return false
}

func isAllBranches(branches interface{}) bool {
	value, ok := branches.(string)
	return ok && value == "alle"
}

func requestedBranches(branches interface{}) []string {
	switch value := branches.(type) {
	case []string:
		return value
	case []interface{}:
		result := make([]string, 0, len(value))
		for _, candidate := range value {
			if text, ok := candidate.(string); ok {
				result = append(result, text)
			}
		}
		return result
	default:
		return nil
	}
}

func (m *Manager) snapshotRepository(source Source) (string, RepositoryIndex, error) {
	name := sourceName(source)
	mirror := filepath.Join(m.QUELLEN_DIR, name+".git")

	refData, err := m.git(mirror, "for-each-ref", "--format=%(refname:strip=2)%00%(objectname)", "refs/heads")
	if err != nil {
		return "", RepositoryIndex{}, err
	}

	type selectedBranch struct {
		branch string
		commit string
	}
	selected := make([]selectedBranch, 0)
	for _, line := range bytes.Split(refData, []byte{'\n'}) {
		if len(line) == 0 {
			continue
		}
		parts := bytes.SplitN(line, []byte{0}, 2)
		if len(parts) != 2 {
			return "", RepositoryIndex{}, fmt.Errorf("invalid Git branch reference")
		}
		branch := string(parts[0])
		if branchSelected(source.Branches, branch) {
			selected = append(selected, selectedBranch{branch: branch, commit: string(parts[1])})
		}
	}

	branches := make(map[string]BranchInfo, len(selected))
	order := make([]string, len(selected))
	errs := make([]error, len(selected))
	var wg sync.WaitGroup
	sem := make(chan struct{}, 2)

	for i, item := range selected {
		wg.Add(1)
		go func(i int, item selectedBranch) {
			defer wg.Done()
			sem <- struct{}{}
			defer func() { <-sem }()

			tree, gitErr := m.git(mirror, "ls-tree", "-r", "-z", "--full-tree", item.commit)
			if gitErr != nil {
				errs[i] = gitErr
				return
			}
			paths := make([]string, 0)
			for _, entry := range bytes.Split(tree, []byte{0}) {
				if len(entry) == 0 {
					continue
				}
				fields := bytes.SplitN(entry, []byte{'\t'}, 2)
				if len(fields) != 2 {
					errs[i] = fmt.Errorf("invalid Git tree entry")
					return
				}
				meta := bytes.Split(fields[0], []byte{' '})
				if len(meta) < 2 || string(meta[1]) != "blob" {
					continue
				}
				filePath := string(fields[1])
				if path.Base(filePath) == "test-skill-contract.py" {
					continue
				}
				if _, ok := m.QUELLSPRACHEN[strings.ToLower(path.Ext(filePath))]; ok {
					paths = append(paths, filePath)
				}
			}
			branches[item.branch] = BranchInfo{Commit: item.commit, Paths: paths}
			order[i] = item.branch
		}(i, item)
	}
	wg.Wait()
	for _, err := range errs {
		if err != nil {
			return "", RepositoryIndex{}, err
		}
	}

	if len(branches) == 0 {
		return "", RepositoryIndex{}, errors.New("incomplete source branches")
	}
	if !isAllBranches(source.Branches) {
		expected := requestedBranches(source.Branches)
		if len(branches) != len(expected) {
			return "", RepositoryIndex{}, errors.New("incomplete source branches")
		}
		for _, branch := range expected {
			if _, ok := branches[branch]; !ok {
				return "", RepositoryIndex{}, errors.New("incomplete source branches")
			}
		}
	}

	return name, RepositoryIndex{Branches: branches, Order: order}, nil
}

// Snapshot indexiert die ausgewählten Git-Bäume.
func Snapshot(manager *Manager, runID, runAttempt, workflowSHA interface{}) (SnapshotIndex, error) {
	index := SnapshotIndex{
		Version:      1,
		RunID:        runID,
		RunAttempt:   runAttempt,
		WorkflowSHA:  workflowSHA,
		Repositories: make(map[string]RepositoryIndex, len(manager.QUELLEN)),
	}

	errs := make([]error, len(manager.QUELLEN))
	results := make([]struct {
		name  string
		index RepositoryIndex
	}, len(manager.QUELLEN))

	var wg sync.WaitGroup
	sem := make(chan struct{}, 3)
	for i, source := range manager.QUELLEN {
		wg.Add(1)
		go func(i int, source Source) {
			defer wg.Done()
			sem <- struct{}{}
			defer func() { <-sem }()
			name, repository, err := manager.snapshotRepository(source)
			if err != nil {
				errs[i] = err
				return
			}
			results[i] = struct {
				name  string
				index RepositoryIndex
			}{name: name, index: repository}
		}(i, source)
	}
	wg.Wait()
	for _, err := range errs {
		if err != nil {
			return SnapshotIndex{}, err
		}
	}
	for _, result := range results {
		index.Repositories[result.name] = result.index
	}
	return index, nil
}

func updateSource(manager *Manager, source Source) error {
	repo := sourceName(source)
	mirror := filepath.Join(manager.QUELLEN_DIR, repo+".git")
	if _, err := os.Stat(mirror); err == nil {
		if err := manager.runManagerGit([]string{"remote", "update", "--prune"}, mirror); err != nil {
			return fmt.Errorf("%s: Quellspiegel nicht verfuegbar", repo)
		}
		return nil
	} else if !os.IsNotExist(err) {
		return err
	}

	url := fmt.Sprintf("https://github.com/%s/%s.git", manager.GITHUB_BENUTZER, repo)
	if err := manager.runManagerGit([]string{"clone", "--mirror", "--filter=blob:none", url, mirror}, ""); err != nil {
		return fmt.Errorf("%s: Quellspiegel nicht verfuegbar", repo)
	}
	return nil
}

func listBranch(manager *Manager, repo, branch, commit string) ([]sourceRecord, error) {
	mirror := filepath.Join(manager.QUELLEN_DIR, repo+".git")
	tree, err := manager.git(mirror, "ls-tree", "-r", "-z", "--full-tree", commit)
	if err != nil {
		return nil, err
	}

	oidPattern := regexp.MustCompile(`^[0-9a-f]{40}$`)
	records := make([]sourceRecord, 0)
	for _, entry := range bytes.Split(tree, []byte{0}) {
		if len(entry) == 0 {
			continue
		}
		fields := bytes.SplitN(entry, []byte{'\t'}, 2)
		if len(fields) != 2 {
			return nil, fmt.Errorf("invalid Git tree entry")
		}
		meta := bytes.Split(fields[0], []byte{' '})
		if len(meta) != 3 {
			return nil, fmt.Errorf("invalid Git tree metadata")
		}
		mode, kind, oid := string(meta[0]), string(meta[1]), string(meta[2])
		if kind != "blob" || (mode != "100644" && mode != "100755") {
			continue
		}
		filePath := strings.ReplaceAll(string(fields[1]), "\\\\", "/")
		language, ok := manager.QUELLSPRACHEN[strings.ToLower(path.Ext(filePath))]
		if path.Base(filePath) == "test-skill-contract.py" || !ok {
			continue
		}
		excluded := false
		for _, pattern := range manager.AUSSCHLUSS {
			if strings.Contains("/"+filePath, pattern) {
				excluded = true
				break
			}
		}
		if excluded {
			continue
		}
		if !oidPattern.MatchString(oid) {
			return nil, errors.New("invalid Git blob identity")
		}
		records = append(records, sourceRecord{
			Repo: repo, Branch: branch, Commit: commit,
			Path: filePath, Sprache: language, Blob: oid,
		})
	}
	return records, nil
}

func readBlobs(manager *Manager, repo string, items []*blobItem) ([]struct {
	item *blobItem
	raw  []byte
}, error) {
	mirror := filepath.Join(manager.QUELLEN_DIR, repo+".git")
	var requested bytes.Buffer
	for _, item := range items {
		requested.WriteString(item.Blob)
		requested.WriteByte('\n')
	}
	checkOutput, err := manager.git(mirror, "cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)")
	if err != nil {
		// Die Batch-Eingabe wird über stdin an Git übergeben.
		checkOutput, err = gitWithInput(manager, mirror, []byte(requested.String()), "cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)")
	}
	if err != nil {
		return nil, err
	}
	checks := bytes.Split(bytes.TrimSuffix(checkOutput, []byte{'\n'}), []byte{'\n'})
	if len(checks) != len(items) {
		return nil, errors.New("incomplete Git blob metadata")
	}

	type eligibleBlob struct {
		item *blobItem
		size int
	}
	eligible := make([]eligibleBlob, 0, len(items))
	for i, item := range items {
		fields := bytes.Fields(checks[i])
		if len(fields) != 3 || string(fields[0]) != item.Blob || string(fields[1]) != "blob" {
			return nil, errors.New("invalid Git blob metadata")
		}
		size64, parseErr := strconv.ParseInt(string(fields[2]), 10, 64)
		if parseErr != nil {
			return nil, errors.New("invalid Git blob metadata")
		}
		if size64 <= manager.MAX_BYTES {
			eligible = append(eligible, eligibleBlob{item: item, size: int(size64)})
		}
	}
	if len(eligible) == 0 {
		return nil, nil
	}

	requested.Reset()
	for _, entry := range eligible {
		requested.WriteString(entry.item.Blob)
		requested.WriteByte('\n')
	}
	output, err := gitWithInput(manager, mirror, requested.Bytes(), "cat-file", "--batch")
	if err != nil {
		return nil, err
	}

	result := make([]struct {
		item *blobItem
		raw  []byte
	}, 0, len(eligible))
	reader := bytes.NewReader(output)
	for _, entry := range eligible {
		header, readErr := reader.ReadBytes('\n')
		if readErr != nil {
			return nil, errors.New("invalid Git blob response")
		}
		fields := bytes.Fields(bytes.TrimSuffix(header, []byte{'\n'}))
		if len(fields) != 3 || string(fields[0]) != entry.item.Blob || string(fields[1]) != "blob" {
			return nil, errors.New("invalid Git blob response")
		}
		size, parseErr := strconv.Atoi(string(fields[2]))
		if parseErr != nil || size != entry.size {
			return nil, errors.New("invalid Git blob response")
		}
		raw := make([]byte, size)
		if _, readErr := io.ReadFull(reader, raw); readErr != nil {
			return nil, errors.New("incomplete Git blob response")
		}
		newline, readErr := reader.ReadByte()
		if readErr != nil || newline != '\n' {
			return nil, errors.New("incomplete Git blob response")
		}
		result = append(result, struct {
			item *blobItem
			raw  []byte
		}{item: entry.item, raw: raw})
	}
	return result, nil
}

func gitWithInput(manager *Manager, mirror string, input []byte, args ...string) ([]byte, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 1800*time.Second)
	defer cancel()
	allArgs := append([]string{"-C", mirror}, args...)
	cmd := exec.CommandContext(ctx, "git", allArgs...)
	cmd.Stdin = bytes.NewReader(input)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		if ctx.Err() != nil {
			return nil, fmt.Errorf("git command timed out: %w", ctx.Err())
		}
		return nil, fmt.Errorf("git command failed: %w: %s", err, strings.TrimSpace(stderr.String()))
	}
	return stdout.Bytes(), nil
}

func cursorForPriority(state map[string]interface{}, priority string) string {
	raw, ok := state["auswahl_blob_cursor"]
	if !ok {
		return ""
	}
	cursors, ok := raw.(map[string]interface{})
	if ok {
		value, _ := cursors[priority].(string)
		return value
	}
	stringCursors, ok := raw.(map[string]string)
	if ok {
		return stringCursors[priority]
	}
	return ""
}

// PrepareGitSources indexiert festgelegte Git-Bäume und materialisiert nur ausgewählte Quell-Blobs.
func PrepareGitSources(
	manager *Manager,
	directory string,
	state map[string]interface{},
	priority string,
	count int,
	runID, runAttempt, workflowSHA interface{},
) (SnapshotIndex, []InventoryEntry, *string, error) {
	if err := os.MkdirAll(manager.QUELLEN_DIR, 0o755); err != nil {
		return SnapshotIndex{}, nil, nil, err
	}

	var updateWG sync.WaitGroup
	updateErrs := make([]error, len(manager.QUELLEN))
	updateSem := make(chan struct{}, 3)
	for i, source := range manager.QUELLEN {
		updateWG.Add(1)
		go func(i int, source Source) {
			defer updateWG.Done()
			updateSem <- struct{}{}
			defer func() { <-updateSem }()
			updateErrs[i] = updateSource(manager, source)
		}(i, source)
	}
	updateWG.Wait()
	for _, err := range updateErrs {
		if err != nil {
			return SnapshotIndex{}, nil, nil, err
		}
	}

	index, err := Snapshot(manager, runID, runAttempt, workflowSHA)
	if err != nil {
		return SnapshotIndex{}, nil, nil, err
	}

	type branchJob struct {
		repo   string
		branch string
		commit string
	}
	branches := make([]branchJob, 0)
	for _, source := range manager.QUELLEN {
		repository, ok := index.Repositories[source.Repo]
		if !ok {
			continue
		}
		for _, branch := range repository.Order {
			details := repository.Branches[branch]
			branches = append(branches, branchJob{repo: source.Repo, branch: branch, commit: details.Commit})
		}
	}

	branchResults := make([][]sourceRecord, len(branches))
	branchErrs := make([]error, len(branches))
	var branchWG sync.WaitGroup
	branchSem := make(chan struct{}, 6)
	for i, job := range branches {
		branchWG.Add(1)
		go func(i int, job branchJob) {
			defer branchWG.Done()
			branchSem <- struct{}{}
			defer func() { <-branchSem }()
			branchResults[i], branchErrs[i] = listBranch(manager, job.repo, job.branch, job.commit)
		}(i, job)
	}
	branchWG.Wait()
	sources := make([]sourceRecord, 0)
	for i, records := range branchResults {
		if branchErrs[i] != nil {
			return SnapshotIndex{}, nil, nil, branchErrs[i]
		}
		sources = append(sources, records...)
	}

	grouped := make(map[string]*blobItem)
	for _, source := range sources {
		origin := fmt.Sprintf("%s@%s:%s", source.Repo, source.Branch, source.Path)
		item := grouped[source.Blob]
		if item == nil {
			item = &blobItem{
				Blob: source.Blob, Repo: source.Repo, Commit: source.Commit,
				Path: source.Path, Sprache: source.Sprache,
				Herkunft: make([]string, 0),
				Prioritaet: manager.priority(source.Path, source.Sprache),
			}
			grouped[source.Blob] = item
		}
		item.Herkunft = append(item.Herkunft, origin)
	}

	rank := map[string]int{"high": 0, "medium": 1, "low": 2}
	candidates := make([]*blobItem, 0, len(grouped))
	for _, item := range grouped {
		if priority == "alle" || item.Prioritaet == priority {
			candidates = append(candidates, item)
		}
	}
	sort.SliceStable(candidates, func(i, j int) bool {
		left, leftOK := rank[candidates[i].Prioritaet]
		right, rightOK := rank[candidates[j].Prioritaet]
		if !leftOK {
			left = len(rank)
		}
		if !rightOK {
			right = len(rank)
		}
		if left != right {
			return left < right
		}
		return path.Base(candidates[i].Path) < path.Base(candidates[j].Path)
	})

	cursor := cursorForPriority(state, priority)
	if cursor != "" {
		for i, item := range candidates {
			if item.Blob == cursor {
				rotated := make([]*blobItem, 0, len(candidates))
				rotated = append(rotated, candidates[i+1:]...)
				rotated = append(rotated, candidates[:i+1]...)
				candidates = rotated
				break
			}
		}
	}

	selectedCount := count
	if selectedCount < 0 {
		selectedCount = len(candidates) + selectedCount
	}
	if selectedCount < 0 {
		selectedCount = 0
	}
	if selectedCount > len(candidates) {
		selectedCount = len(candidates)
	}
	selected := candidates[:selectedCount]

	byRepo := make(map[string][]*blobItem)
	repoOrder := make([]string, 0)
	for _, item := range selected {
		if _, exists := byRepo[item.Repo]; !exists {
			repoOrder = append(repoOrder, item.Repo)
		}
		byRepo[item.Repo] = append(byRepo[item.Repo], item)
	}

	loaded := make(map[string][]byte)
	readResults := make([][]struct {
		item *blobItem
		raw  []byte
	}, len(repoOrder))
	readErrors := make([]error, len(repoOrder))
	var readWG sync.WaitGroup
	readSem := make(chan struct{}, 3)
	for i, repo := range repoOrder {
		readWG.Add(1)
		go func(i int, repo string) {
			defer readWG.Done()
			readSem <- struct{}{}
			defer func() { <-readSem }()
			readResults[i], readErrors[i] = readBlobs(manager, repo, byRepo[repo])
		}(i, repo)
	}
	readWG.Wait()
	for i, results := range readResults {
		if readErrors[i] != nil {
			return SnapshotIndex{}, nil, nil, readErrors[i]
		}
		for _, result := range results {
			loaded[result.item.Blob] = result.raw
		}
	}

	sourceDir := filepath.Join(directory, "sources")
	if err := os.MkdirAll(sourceDir, 0o700); err != nil {
		return SnapshotIndex{}, nil, nil, err
	}

	inventory := make([]InventoryEntry, 0, len(selected))
	for _, item := range selected {
		raw, ok := loaded[item.Blob]
		if !ok || len(bytes.TrimSpace(raw)) == 0 || manager.containsCredentials(raw) {
			continue
		}
		sum := sha256.Sum256(raw)
		digest := hex.EncodeToString(sum[:])
		target := filepath.Join(sourceDir, digest)
		if _, err := os.Stat(target); os.IsNotExist(err) {
			if err := writePrivate(target, raw); err != nil {
				return SnapshotIndex{}, nil, nil, err
			}
		} else if err != nil {
			return SnapshotIndex{}, nil, nil, err
		}

		name := path.Base(item.Path)
		stem := strings.TrimSuffix(name, path.Ext(name))
		inventory = append(inventory, InventoryEntry{
			Hash: digest[:16], Name: name, Stamm: stem,
			Sprache: item.Sprache, Bytes: len(raw), Pfad: target,
			Herkunft: item.Herkunft, Prioritaet: item.Prioritaet,
			CSSOnly: false, SourceBlob: item.Blob, SourceRepo: item.Repo,
			SourceCommit: item.Commit, SourcePath: item.Path, SourceSHA256: digest,
		})
	}

	var lastBlob *string
	if len(selected) > 0 {
		value := selected[len(selected)-1].Blob
		lastBlob = &value
	}
	return index, inventory, lastBlob, nil
}

func writePrivate(filename string, data []byte) error {
	file, err := os.OpenFile(filename, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	_, writeErr := file.Write(data)
	closeErr := file.Close()
	if writeErr != nil {
		return writeErr
	}
	return closeErr
}

// abstraction-provenance: {"artifact_sha256": "23ef49fa67c1aa91ea3419c3c78b47fc65772baa6d6bee66c0824743a6db1754", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "go"}
// Update-ModelChains.ps1 — portiert nach go
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
)

const (
	revision   = "b75cb5653e29c7af7532473274d024e3f095a616"
	expected   = "ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea"
	targets    = []string{"openclaw-node", "abstractions-manager"}
)

type FileReport struct {
	Path   string `json:"path"`
	Backup string `json:"backup,omitempty"`
	UID    int    `json:"uid"`
	GID    int    `json:"gid"`
	Mode   string `json:"mode"`
}

type ContainerInfo struct {
	Image  string   `json:"Image"`
	Running bool    `json:"State" `
	Mounts []struct {
		Destination string `json:"Destination"`
	} `json:"Mounts"`
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}
}

func run() error {
	// Ensure we're running on Windows
	if runtime := syscall.GetVersion(); runtime&0xff < 10 {
		return fmt.Errorf("this script is intended for Windows Docker hosts")
	}

	// Create directory
	directory := filepath.Join(os.Getenv("LOCALAPPDATA"), "AbstractionManager", "model-chains")
	if err := os.MkdirAll(directory, 0755); err != nil {
		return fmt.Errorf("failed to create directory %s: %w", directory, err)
	}

	// Download updater script
	updater := filepath.Join(directory, "update-model-chains.py")
	if err := downloadFile(updater); err != nil {
		return fmt.Errorf("failed to download updater: %w", err)
	}

	// Verify checksum
	if err := verifyChecksum(updater); err != nil {
		return err
	}

	// Prepare containers map
	containers := make(map[string]struct {
		info     ContainerInfo
		python   string
	})

	// First pass: validate containers
	for _, name := range targets {
		info, err := inspectContainer(name)
		if err != nil {
			return fmt.Errorf("failed to inspect container %s: %w", name, err)
		}
		if !info.Running {
			return fmt.Errorf("%s is not running. Start the existing container and rerun.", name)
		}

		python, err := findPython(name)
		if err != nil || python == "" {
			return fmt.Errorf("no Python in %s; nothing has been changed", name)
		}

		containers[name] = struct {
			info     ContainerInfo
			python   string
		}{info: info, python: python}

		// Copy updater to container
		if err := dockerExec("cp", updater, name+":/tmp/update-model-chains.py"); err != nil {
			return fmt.Errorf("failed to copy updater to %s: %w", name, err)
		}

		// Validate container
		if err := dockerExec("exec", "--user", "0", name, python, "/tmp/update-model-chains.py"); err != nil {
			return fmt.Errorf("validation failed for %s: %w", name, err)
		}
	}

	// Second pass: apply updates
	for _, name := range targets {
		info := containers[name].info
		python := containers[name].python

		// Apply updates
		if err := dockerExec("exec", "--user", "0", name, python, "/tmp/update-model-chains.py", "--apply"); err != nil {
			return fmt.Errorf("apply failed for %s: %w", name, err)
		}

		// Copy report
		reportPath := filepath.Join(directory, name+"-models.json")
		if err := dockerExec("cp", name+":/tmp/abstraction-model-update.json", reportPath); err != nil {
			return fmt.Errorf("failed to copy report from %s: %w", name, err)
		}

		// Parse report
		report, err := parseReport(reportPath)
		if err != nil {
			return fmt.Errorf("failed to parse report for %s: %w", name, err)
		}

		// Prepare build directory
		buildDir := filepath.Join(directory, name+"-image")
		if err := os.MkdirAll(buildDir, 0755); err != nil {
			return fmt.Errorf("failed to create build directory %s: %w", buildDir, err)
		}

		// Build Dockerfile
		dockerfile := []string{fmt.Sprintf("FROM %s", info.Image)}
		for i, file := range report {
			if file.Backup != "" {
				backupPath := filepath.Join(directory, fmt.Sprintf("%s-backup-%d.py", name, i))
				if err := dockerExec("cp", name+":"+file.Backup, backupPath); err != nil {
					return fmt.Errorf("failed to backup %s: %w", file.Backup, err)
				}
			}

			mounted := false
			for _, m := range info.Mounts {
				if file.Path == m.Destination || strings.HasPrefix(file.Path, strings.TrimSuffix(m.Destination, "/")+"/") {
					mounted = true
					break
				}
			}

			if !mounted {
				localName := fmt.Sprintf("model-%d.py", i)
				buildPath := filepath.Join(buildDir, localName)
				if err := dockerExec("cp", name+":"+file.Path, buildPath); err != nil {
					return fmt.Errorf("failed to copy %s from %s: %w", file.Path, name, err)
				}

				copyPaths := []string{localName, file.Path}
				jsonBytes, _ := json.Marshal(copyPaths)
				dockerfile = append(dockerfile, fmt.Sprintf("COPY --chown=%d:%d --chmod=%s %s", file.UID, file.GID, file.Mode, string(jsonBytes)))
			}
		}

		if len(dockerfile) > 1 {
			image := fmt.Sprintf("local/%s:model-chains-%s", name, expected[:12])
			dockerfilePath := filepath.Join(buildDir, "Dockerfile")
			if err := os.WriteFile(dockerfilePath, []byte(strings.Join(dockerfile, "\n")+"\n"), 0644); err != nil {
				return fmt.Errorf("failed to write Dockerfile for %s: %w", name, err)
			}

			if err := dockerExec("build", "--pull=false", "--tag", image, buildDir); err != nil {
				return fmt.Errorf("build failed for %s: %w", name, err)
			}
			fmt.Printf("Image for future recreation: %s\n", image)
			fmt.Println("Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.")
		}

		// Recheck before restart
		if err := dockerExec("exec", "--user", "0", name, python, "/tmp/update-model-chains.py", "--idle"); err != nil {
			if exitErr, ok := err.(*exec.ExitError); ok {
				if exitErr.ExitCode() == 3 {
					fmt.Printf("%s has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.\n", name)
				} else {
					return fmt.Errorf("could not recheck %s before restart: %w", name, err)
				}
			} else {
				return fmt.Errorf("could not recheck %s before restart: %w", name, err)
			}
		} else {
			if err := dockerExec("restart", "--timeout", "30", name); err != nil {
				return fmt.Errorf("restart failed for %s: %w", name, err)
			}
		}

		// Final validation
		if err := dockerExec("exec", "--user", "0", name, python, "/tmp/update-model-chains.py"); err != nil {
			return fmt.Errorf("final validation failed for %s: %w", name, err)
		}
	}

	// Smoke tests
	for _, name := range targets {
		python := containers[name].python
		if err := dockerExec("exec", "--user", "0", name, python, "/tmp/update-model-chains.py", "--smoke"); err != nil {
			return fmt.Errorf("smoke test failed for %s: %w", name, err)
		}
	}

	fmt.Printf("Reports: %s\n", directory)
	fmt.Println("No model weights were removed. The Windows Companion app was not modified.")
	return nil
}

func downloadFile(dest string) error {
	url := fmt.Sprintf("https://raw.githubusercontent.com/KikiKari/OpenClaw/%s/abstraction-manager/container/update-model-chains.py", revision)
	resp, err := httpGet(url)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	out, err := os.Create(dest)
	if err != nil {
		return err
	}
	defer out.Close()

	_, err = io.Copy(out, resp.Body)
	return err
}

func verifyChecksum(path string) error {
	data, err := os.ReadFile(path)
	if err != nil {
		return err
	}

	hash := sha256.Sum256(data)
	actual := hex.EncodeToString(hash[:])
	if strings.ToLower(actual) != expected {
		return fmt.Errorf("updater checksum mismatch: expected %s, got %s", expected, actual)
	}
	return nil
}

func inspectContainer(name string) (ContainerInfo, error) {
	output, err := dockerExec("inspect", name)
	if err != nil {
		return ContainerInfo{}, err
	}

	var info []ContainerInfo
	if err := json.Unmarshal([]byte(output), &info); err != nil {
		return ContainerInfo{}, err
	}
	if len(info) == 0 {
		return ContainerInfo{}, fmt.Errorf("no container info for %s", name)
	}
	return info[0], nil
}

func findPython(name string) (string, error) {
	output, err := dockerExec("exec", name, "sh", "-c", "command -v python3 || command -v python")
	if err != nil {
		return "", err
	}
	output = strings.TrimSpace(output)
	if output == "" {
		return "", nil
	}
	return strings.Split(output, "\n")[0], nil
}

func parseReport(path string) ([]FileReport, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}

	var report []FileReport
	if err := json.Unmarshal(data, &report); err != nil {
		return nil, err
	}
	return report, nil
}

// Helper functions for Docker execution
func dockerExec(args ...string) (string, error) {
	cmd := exec.Command("docker", args...)
	output, err := cmd.CombinedOutput()
	if err != nil {
		return "", fmt.Errorf("docker %s failed: %w", strings.Join(args, " "), err)
	}
	return string(output), nil
}

// Minimal HTTP client replacement for Windows
func httpGet(url string) (*http.Response, error) {
	// Use PowerShell to download via Invoke-WebRequest
	tmpFile := filepath.Join(os.TempDir(), fmt.Sprintf("download-%d.tmp", os.Getpid()))
	defer os.Remove(tmpFile)

	cmd := exec.Command("powershell", "-Command",
		fmt.Sprintf(`Invoke-WebRequest -UseBasicParsing -Uri "%s" -OutFile "%s"`, url, tmpFile))
	if err := cmd.Run(); err != nil {
		return nil, err
	}

	return os.Open(tmpFile)
}

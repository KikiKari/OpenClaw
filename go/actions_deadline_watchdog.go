// abstraction-provenance: {"artifact_sha256": "6547297dee28506f36561924962213a992dbc49bea4d4c55fb3a18cba7381c72", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "go"}
// actions_deadline_watchdog.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Cancel only over-age Projects abstraction runs, including queued runs.
package main

import (
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"
)

const (
	BASE              = "https://api.github.com/repos/KikiKari/Projects/actions"
	WORKFLOW          = "abstraktionen.yml"
	MAX_AGE_SECONDS    = 5 * 60 * 60
	MAX_PAGE_SIZE     = 100
	MAX_JOBS_PER_PAGE = 100
	MAX_DATA_SIZE     = 2_000_001
	TIMEOUT           = 20 * time.Second
)

var (
	ACTIVE = []string{"queued", "in_progress", "waiting", "pending"}
	LOG    = log.New(os.Stdout, "", log.Ldate|log.Ltime|log.Lshortfile)
)

type WorkflowRun struct {
	ID        int    `json:"id"`
	CreatedAt string `json:"created_at"`
}

type Job struct {
	Steps []Step `json:"steps"`
}

type Step struct {
	Status    string `json:"status"`
	StartedAt string `json:"started_at"`
	Name      string `json:"name"`
}

type Outcome struct {
	RunID  int
	Status string
}

func requestJSON(url, token, method string) (map[string]interface{}, error) {
	client := &http.Client{Timeout: TIMEOUT}
	var req *http.Request
	var err error

	if method == "POST" {
		req, err = http.NewRequest(method, url, strings.NewReader(""))
	} else {
		req, err = http.NewRequest(method, url, nil)
	}

	if err != nil {
		return nil, err
	}

	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "application/vnd.github+json")
	req.Header.Set("User-Agent", "openclaw-actions-deadline-watchdog")

	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	data, err := io.ReadAll(io.LimitReader(resp.Body, MAX_DATA_SIZE))
	if err != nil {
		return nil, err
	}

	if len(data) > 2_000_000 {
		return nil, fmt.Errorf("response too large")
	}

	if len(data) == 0 {
		return make(map[string]interface{}), nil
	}

	var result map[string]interface{}
	err = json.Unmarshal(data, &result)
	if err != nil {
		return nil, err
	}

	return result, nil
}

func parseTime(timeStr string) (time.Time, error) {
	// Replace Z with +00:00 for proper parsing
	if strings.HasSuffix(timeStr, "Z") {
		timeStr = strings.TrimSuffix(timeStr, "Z") + "+00:00"
	}
	return time.Parse(time.RFC3339, timeStr)
}

func poll(token string, now time.Time) ([]Outcome, error) {
	if token == "" {
		return nil, fmt.Errorf("github credential missing")
	}

	seen := make(map[int]bool)
	var outcomes []Outcome

	for _, status := range ACTIVE {
		for page := 1; page <= 100; page++ {
			url := fmt.Sprintf("%s/workflows/%s/runs?status=%s&per_page=%d&page=%d", BASE, WORKFLOW, status, MAX_PAGE_SIZE, page)
			data, err := requestJSON(url, token, "GET")
			if err != nil {
				return nil, fmt.Errorf("invalid github response: %v", err)
			}

			runsData, ok := data["workflow_runs"].([]interface{})
			if !ok {
				return nil, fmt.Errorf("invalid github response")
			}

			var runs []WorkflowRun
			for _, runData := range runsData {
				runMap, ok := runData.(map[string]interface{})
				if !ok {
					continue
				}

				id, idOk := runMap["id"].(float64)
				createdAt, createdAtOk := runMap["created_at"].(string)

				if !idOk || !createdAtOk {
					continue
				}

				runs = append(runs, WorkflowRun{
					ID:        int(id),
					CreatedAt: createdAt,
				})
			}

			for _, run := range runs {
				rid := run.ID
				created := run.CreatedAt

				if _, exists := seen[rid]; exists {
					continue
				}
				seen[rid] = true

				started, err := parseTime(created)
				if err != nil {
					continue
				}

				age := now.Sub(started).Seconds()
				if age < float64(MAX_AGE_SECONDS) {
					if (status == "queued" || status == "waiting" || status == "pending") && age >= 3600 {
						outcomes = append(outcomes, Outcome{RunID: rid, Status: "workflow_queue_wait_long"})
					}
					if status == "in_progress" {
						jobInspectionFailed := false
						for jobPage := 1; jobPage <= 100; jobPage++ {
							jobURL := fmt.Sprintf("%s/runs/%d/jobs?per_page=%d&page=%d", BASE, rid, MAX_JOBS_PER_PAGE, jobPage)
							response, err := requestJSON(jobURL, token, "GET")
							if err != nil {
								jobInspectionFailed = true
								break
							}

							jobsData, ok := response["jobs"].([]interface{})
							if !ok {
								jobInspectionFailed = true
								break
							}

							var jobs []Job
							for _, jobData := range jobsData {
								jobMap, ok := jobData.(map[string]interface{})
								if !ok {
									continue
								}

								stepsData, stepsOk := jobMap["steps"].([]interface{})
								if !stepsOk {
									continue
								}

								var steps []Step
								for _, stepData := range stepsData {
									stepMap, ok := stepData.(map[string]interface{})
									if !ok {
										continue
									}

									status, statusOk := stepMap["status"].(string)
									startedAt, startedAtOk := stepMap["started_at"].(string)
									name, nameOk := stepMap["name"].(string)

									if !statusOk || !startedAtOk || !nameOk {
										continue
									}

									steps = append(steps, Step{
										Status:    status,
										StartedAt: startedAt,
										Name:      name,
									})
								}

								jobs = append(jobs, Job{Steps: steps})
							}

							for _, job := range jobs {
								for _, step := range job.Steps {
									if step.Status != "in_progress" || step.StartedAt == "" {
										continue
									}
									when, err := parseTime(step.StartedAt)
									if err != nil {
										continue
									}
									if now.Sub(when).Seconds() < 1800 {
										continue
									}
									if step.Name == "Gateway-Auftrag vorbereiten" {
										outcomes = append(outcomes, Outcome{RunID: rid, Status: "workflow_source_preparation_slow"})
									} else if step.Name == "Ergebnis empfangen und pruefen" {
										outcomes = append(outcomes, Outcome{RunID: rid, Status: "workflow_gateway_result_wait_long"})
									}
								}
							}

							if len(jobsData) < MAX_JOBS_PER_PAGE {
								break
							}
						}

						if jobInspectionFailed {
							outcomes = append(outcomes, Outcome{RunID: rid, Status: "watchdog_job_inspection_unavailable"})
						}
					}
					continue
				}

				// Cancel the run
				cancelURL := fmt.Sprintf("%s/runs/%d/cancel", BASE, rid)
				_, cancelErr := requestJSON(cancelURL, token, "POST")
				if cancelErr != nil {
					if httpErr, ok := cancelErr.(*http.Error); ok && httpErr.StatusCode == 409 {
						outcomes = append(outcomes, Outcome{RunID: rid, Status: "already_terminal"})
					} else {
						outcomes = append(outcomes, Outcome{RunID: rid, Status: "cancel_failed"})
					}
				} else {
					statusText := "workflow_run_age_exceeded"
					if status == "in_progress" {
						statusText = "workflow_queue_delay_exceeded"
					}
					outcomes = append(outcomes, Outcome{RunID: rid, Status: statusText})
				}
			}

			if len(runsData) < MAX_PAGE_SIZE {
				break
			}
		}
	}

	return outcomes, nil
}

func main() {
	log.SetFlags(log.LstdFlags)
	token := os.Getenv("GITHUB_TOKEN")
	if token == "" {
		token = os.Getenv("GH_TOKEN")
	}
	if token == "" {
		token = os.Getenv("GH_ACCESS_TOKEN")
	}

	now := time.Now().UTC()
	outcomes, err := poll(token, now)
	if err != nil {
		reason := err.Error()
		state := "watchdog_unavailable"

		if reason == "github credential missing" {
			state = "watchdog_github_auth_unavailable"
		} else if reason == "invalid github response" {
			state = "watchdog_github_response_invalid"
		} else if reason == "pagination limit" {
			state = "watchdog_pagination_incomplete"
		}

		LOG.Printf("watchdog_failed state=%s type=%T", state, err)
		os.Exit(1)
	}

	for _, outcome := range outcomes {
		LOG.Printf("run=%d status=%s", outcome.RunID, outcome.Status)
	}

	LOG.Printf("batch_wakeup=not_implemented")
	os.Exit(0)
}

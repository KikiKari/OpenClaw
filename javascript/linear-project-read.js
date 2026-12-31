#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "2b9faa7aaabd3441e964cdaff96da32f0d67ee03db93abbb094f4cb590d311de", "source_sha256": "c68129cb81421b5e40a7a2af667b4af2f8238b64a02c9336097587d0be4d9bf6", "target_language": "javascript"}
// linear-project-read.py — portiert nach javascript
// Quelle: python, Manager: linear-project-read.py
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

const https = require('https');

const key = process.env.LINEAR_API;
if (!key) {
    console.error("LINEAR_API is not set in this shell.");
    process.exit(1);
}

/**
 * Führt eine GraphQL-Abfrage an die Linear API durch.
 * @param {string} document - Der GraphQL-Dokument-String.
 * @param {object} variables - Die Variablen für die Abfrage.
 * @returns {Promise<object>} Die Daten aus der Antwort.
 */
function query(document, variables) {
    return new Promise((resolve, reject) => {
        const postData = JSON.stringify({ query: document, variables: variables });

        const options = {
            hostname: 'api.linear.app',
            path: '/graphql',
            method: 'POST',
            headers: {
                'Authorization': key,
                'Content-Type': 'application/json',
                'Content-Length': Buffer.byteLength(postData)
            }
        };

        const req = https.request(options, (res) => {
            let responseBody = '';
            res.on('data', (chunk) => {
                responseBody += chunk;
            });
            res.on('end', () => {
                try {
                    const result = JSON.parse(responseBody);
                    if (result.errors) {
                        console.error(JSON.stringify(result.errors, null, 2));
                        process.exit(1);
                    }
                    resolve(result.data);
                } catch (e) {
                    reject(e);
                }
            });
        });

        req.on('error', (e) => {
            reject(e);
        });

        req.write(postData);
        req.end();
    });
}

async function main() {
    // Abfrage, um Projekte zu finden
    const projectQuery = `
        query($after: String) {
            projects(first: 100, after: $after) {
                nodes { id name slugId url }
                pageInfo { hasNextPage endCursor }
            }
        }
    `;
    let cursor = null;
    let project = null;

    while (true) {
        try {
            const data = await query(projectQuery, { after: cursor });
            const page = data.projects;

            project = page.nodes.find(p => p.slugId === "d6a29bedb6a1");

            if (project || !page.pageInfo.hasNextPage) {
                break;
            }
            cursor = page.pageInfo.endCursor;
        } catch (error) {
            console.error("Fehler beim Abrufen der Projekte:", error);
            process.exit(1);
        }
    }

    if (!project) {
        console.error("Project d6a29bedb6a1 not found or inaccessible.");
        process.exit(1);
    }

    // Abfrage, um Issues zu holen
    const issuesQuery = `
        query($id: String!, $after: String) {
            project(id: $id) {
                issues(first: 100, after: $after) {
                    nodes { identifier title description url state { name type } }
                    pageInfo { hasNextPage endCursor }
                }
            }
        }
    `;
    cursor = null;
    const issues = [];

    while (true) {
        try {
            const data = await query(issuesQuery, { id: project.id, after: cursor });
            const projectData = data.project;
            const page = projectData.issues;

            issues.push(...page.nodes);

            if (!page.pageInfo.hasNextPage) {
                break;
            }
            cursor = page.pageInfo.endCursor;
        } catch (error) {
            console.error("Fehler beim Abrufen der Issues:", error);
            process.exit(1);
        }
    }

    // Ausgabe im gewünschten JSON-Format
    console.log(JSON.stringify({ project: project, issues: issues }, null, 2));
}

main().catch(err => {
    console.error("Ein unerwarteter Fehler ist aufgetreten:", err);
    process.exit(1);
});

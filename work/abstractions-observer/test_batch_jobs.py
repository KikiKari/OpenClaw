"""Contract tests without live model, node or GitHub requests."""
import copy
import base64
import hashlib
import tempfile
import types
import unittest
import uuid
from pathlib import Path
from unittest.mock import patch

import batch_state
import batch_executor
import batch_preparer
import batch_coordinator
import batch_results
import secure_result_channel
import github_result_outbox
import actions_batch_service
import abstractions_observer
import runner_result_client
import runner_planner
import runner_apply
import runner_manager
import github_actions_inbox as inbox
import observation_queue
import linear_run_triage
import manager_validation_monitor


def source_job(target, source="html"):
    return {"job_id": str(uuid.uuid4()), "source_repository": "KikiKari/Projects",
            "source_commit": "a" * 40, "source_path": "site/index.html",
            "source_sha256": "b" * 64, "source_language": source,
            "target_language": target}


class PublicationCredentialTests(unittest.TestCase):
    def test_missing_publication_credentials_leave_run_partial_and_retryable(self):
        with tempfile.TemporaryDirectory() as temp:
            db_path = Path(temp) / "observer.sqlite3"
            with patch.object(observation_queue, "DB_PATH", db_path), \
                 patch.object(manager_validation_monitor, "scan", return_value=[]), \
                 patch.object(linear_run_triage, "process", return_value={"groups": 0, "archived": 0}), \
                 patch.object(abstractions_observer.dependabot, "REPOSITORIES", ()), \
                 patch.object(abstractions_observer, "discover_actions_requests", return_value=[]), \
                 patch.object(abstractions_observer, "refresh_source_index", return_value={}), \
                 patch.object(abstractions_observer, "synchronize_if_due", return_value="not_due"), \
                 patch.object(abstractions_observer, "advance_actions_batches", return_value={}), \
                 patch.dict("os.environ", {"GITHUB_TOKEN": "", "GH_TOKEN": "", "GH_ACCESS_TOKEN": "", "VERCEL_KEY": "", "VERCEL_CODEX": ""}):
                observation_queue.enqueue("KikiKari/Projects", "a" * 40, "main")
                summary = abstractions_observer.run_once()
                with observation_queue.connect() as db:
                    status, attempts = db.execute("SELECT status, attempts FROM publications").fetchone()
                self.assertIn("publication_credentials_missing", summary["errors"])
                self.assertEqual((status, attempts), ("credentials_missing", 1))


class FormatTests(unittest.TestCase):
    def test_v2_artifact_is_bound_to_active_workflow_and_public_key(self):
        import io
        import json
        import zipfile
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
        public = key.public_key().public_bytes(serialization.Encoding.PEM,
                                               serialization.PublicFormat.SubjectPublicKeyInfo).decode()
        run = {"workflow_id": inbox.WORKFLOW_ID, "status": "in_progress", "head_branch": "main",
               "head_repository": {"full_name": inbox.REPOSITORY}, "event": "schedule",
               "id": 42, "run_attempt": 1, "head_sha": "a" * 40}
        manifest = {"run_id": 42, "run_attempt": 1, "workflow_sha": "a" * 40,
                    "priority": "low", "count": 1, "jobs": [source_job("python")],
                    "runner_public_key": public}
        data = io.BytesIO()
        with zipfile.ZipFile(data, "w") as archive:
            archive.writestr("request.json", json.dumps(manifest))
        listing = {"total_count": 1, "artifacts": [{"id": 7,
            "name": "openclaw-gateway-request-v2-42-1", "expired": False}]}
        with patch.object(inbox, "api_json", return_value=listing), patch.object(inbox, "read_url", return_value=data.getvalue()):
            found = inbox.requests_for_run(run, "token")
            self.assertEqual(found[0]["artifact_id"], 7)
            self.assertEqual(found[0]["runner_public_key"], public)
            self.assertEqual(inbox.requests_for_run({**run, "head_branch": "other"}, "token"), [])

    def test_runner_plan_binds_immutable_source_and_filters_completed_targets(self):
        raw = b"<style>body { color: red; }</style>"
        digest = hashlib.sha256(raw).hexdigest()
        entry = {"hash": "content", "sprache": "html", "bytes": len(raw), "prioritaet": "low",
                 "pfad": "ignored", "name": "index.html", "stamm": "index", "herkunft": []}
        manager = types.SimpleNamespace(PARSER_SPRACHEN={"java"}, verfuegbare_parser=lambda: {"java"},
            MAX_BYTES=200000, enthaelt_zugangsdaten=lambda value: False,
            zielsprachen_fuer=lambda language, text: ["java", "css"],
            vorhandenes_erzeugnis=lambda entry, target, text: None)
        source = {"source_repository": "KikiKari/Projects", "source_commit": "a" * 40,
                  "source_path": "site/index.html", "source_sha256": digest, "source_language": "html"}
        request, entries = runner_planner.plan(manager, [entry], {"erledigt": {"content": ["java"]}},
            priority="low", count=1, run_id=42, run_attempt=1, workflow_sha="b" * 40,
            runner_public_key="public", resolve=lambda _entry, _manager: (source, raw))
        self.assertEqual([job["target_language"] for job in request["jobs"]], ["css"])
        self.assertEqual(request["jobs"][0]["source_commit"], "a" * 40)
        self.assertEqual(entries[request["jobs"][0]["job_id"]]["source_sha256"], digest)

    def test_runner_apply_rechecks_source_and_validates_code(self):
        import json
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp) / "source.html"
            source.write_text("<style>body { color: red; }</style>")
            item = source_job("python")
            item["source_sha256"] = hashlib.sha256(source.read_bytes()).hexdigest()
            entry = {"pfad": str(source), "hash": "source", "source_sha256": item["source_sha256"]}
            manifest = {"run_id": 42, "run_attempt": 1, "workflow_sha": "a" * 40, "count": 1, "jobs": [item]}
            job = {**item, "attempt_id": "attempt-1", "selected_node": "node2"}
            record = {"job": job, "status": "completed", "result": {"status": "ok",
                "job_id": item["job_id"], "selected_node": "node2", "target_language": "python", "code": "pass"}}
            result = json.loads(batch_results.build(manifest, [record]))
            saved = []
            manager = types.SimpleNamespace(_modell_code_bereinigen=lambda code, lang: code,
                erzeugnis_pruefen=lambda code, lang, text: (code == "pass", "checked"),
                ablegen=lambda entry, lang, code, occupied, text: Path(tmp) / "result.py")
            state = {}
            counts = runner_apply.apply(manager, manifest, {item["job_id"]: entry}, result, state,
                                         lambda value: saved.append(copy.deepcopy(value)))
            self.assertEqual(counts["erzeugt"], 1)
            self.assertEqual(saved[-1]["erledigt"]["source"], ["python"])
            source.write_text("changed")
            with self.assertRaises(ValueError):
                runner_apply.apply(manager, manifest, {item["job_id"]: entry}, result, {}, lambda value: None)

    def test_runner_manager_prepares_private_key_and_request_without_secrets_in_artifact(self):
        with tempfile.TemporaryDirectory() as tmp:
            item = source_job("python")
            state = {"erledigt": {}}
            manager = types.SimpleNamespace(zustand_laden=lambda: state, quellen_holen=lambda: ["source"],
                inventar_bauen=lambda trees: ["inventory"], zustand_speichern=lambda data: None)
            def plan(_manager, _inventory, _state, **values):
                return ({"run_id": values["run_id"], "run_attempt": values["run_attempt"],
                    "workflow_sha": values["workflow_sha"], "priority": values["priority"],
                    "count": values["count"], "jobs": [item], "runner_public_key": values["runner_public_key"]}, {})
            with patch.object(runner_planner, "plan", side_effect=plan), \
                 patch("runner_source_index.snapshot", return_value={"version": 1, "repositories": {}}):
                n = runner_manager.prepare(manager, tmp, priority="reihum", count=1, run_id=42,
                                           run_attempt=1, workflow_sha="a" * 40)
            self.assertEqual(n, 1)
            self.assertNotIn("PRIVATE KEY", (Path(tmp) / "request.json").read_text())
            self.assertEqual((Path(tmp) / "runner-private.pem").stat().st_mode & 0o777, 0o600)

    def test_signed_encrypted_result_requires_gateway_key_and_correct_run(self):
        import json
        import subprocess
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        with tempfile.TemporaryDirectory() as tmp:
            key = Path(tmp) / "gateway"
            subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(key)], check=True)
            runner = rsa.generate_private_key(public_exponent=65537, key_size=3072)
            public = runner.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
            private = runner.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                           serialization.NoEncryption())
            trusted = key.with_suffix(".pub").read_text().strip()
            identity = {"run_id": 42, "run_attempt": 1, "workflow_sha": "a" * 40, "request_sha256": "b" * 64}
            encoded = secure_result_channel.seal(b"private result", public, identity, key)
            self.assertNotIn(b"private result", encoded)
            self.assertEqual(secure_result_channel.open_envelope(encoded, private, identity, trusted), b"private result")
            with self.assertRaises(ValueError):
                secure_result_channel.open_envelope(encoded, private, {**identity, "run_attempt": 2}, trusted)
            altered = json.loads(encoded)
            altered["ciphertext"] = altered["ciphertext"][:-2] + "AA"
            with self.assertRaises(ValueError):
                secure_result_channel.open_envelope(json.dumps(altered).encode(), private, identity, trusted)

    def test_each_target_language_is_accepted(self):
        jobs = [source_job(lang) for lang in sorted(inbox.LANGUAGES)]
        self.assertEqual(len(jobs), 16)
        inbox.validate_jobs(jobs, 1)

    def test_duplicate_pair_and_job_id_are_rejected(self):
        job = source_job("python")
        other = source_job("python")
        with self.assertRaises(ValueError):
            inbox.validate_jobs([job, other], 1)
        other = source_job("java")
        other["job_id"] = job["job_id"]
        with self.assertRaises(ValueError):
            inbox.validate_jobs([job, other], 1)

    def test_css_only_for_html_and_no_self_translation(self):
        with self.assertRaises(ValueError):
            inbox.validate_jobs([source_job("css", "python")], 1)
        with self.assertRaises(ValueError):
            inbox.validate_jobs([source_job("python", "python")], 1)

    def test_path_and_source_quota(self):
        job = source_job("java")
        job["source_path"] = "../outside.py"
        with self.assertRaises(ValueError):
            inbox.validate_jobs([job], 1)
        job = source_job("java")
        second = source_job("java")
        second["source_path"] = "other.html"
        with self.assertRaises(ValueError):
            inbox.validate_jobs([job, second], 1)


class BatchStateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.db_patch = patch.object(observation_queue, "DB_PATH", Path(self.tmp.name) / "state.sqlite3")
        self.db_patch.start()
        self.addCleanup(self.db_patch.stop)
        self.addCleanup(self.tmp.cleanup)
        self.batch = {"run_id": 42, "run_attempt": 1, "workflow_sha": "a" * 40,
                      "artifact_id": 100, "priority": "medium", "count": 1, "jobs": []}

    def test_observer_records_execution_and_partial_status(self):
        from contextlib import closing
        with patch.object(abstractions_observer, "WORKSPACE", Path(self.tmp.name)), \
             patch.object(abstractions_observer, "configure_logging"), \
             patch.object(abstractions_observer, "run_once", return_value={
                 "requests": 0, "publications": 0, "errors": ["actions_discovery"]}):
            abstractions_observer.main()
        with closing(observation_queue.connect()) as db:
            row = db.execute("SELECT status,finished_at,summary FROM observer_runs").fetchone()
        self.assertEqual(row[0], "partial")
        self.assertIsNotNone(row[1])
        self.assertIn("actions_discovery", row[2])

    def test_abandoned_receipt_is_interrupted_without_inventing_end_time(self):
        from contextlib import closing
        import json
        with closing(observation_queue.connect()) as db, db:
            db.execute("CREATE TABLE observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)")
            db.execute("INSERT INTO observer_runs VALUES ('old',1,NULL,'running','{}')")
        with patch.object(abstractions_observer, "WORKSPACE", Path(self.tmp.name)), \
             patch.object(abstractions_observer, "configure_logging"), \
             patch.object(abstractions_observer, "run_once", return_value={"requests":0,"publications":0,"errors":[]}):
            abstractions_observer.main()
        with closing(observation_queue.connect()) as db:
            status,ended,summary=db.execute("SELECT status,finished_at,summary FROM observer_runs WHERE run_id='old'").fetchone()
        self.assertEqual(status,'interrupted');self.assertIsNone(ended)
        self.assertEqual(json.loads(summary)['signal_sender'],'unknown')

    def test_observer_records_exception_type_without_message(self):
        from contextlib import closing
        with patch.object(abstractions_observer, "WORKSPACE", Path(self.tmp.name)), \
             patch.object(abstractions_observer, "configure_logging"), \
             patch.object(abstractions_observer, "run_once", side_effect=RuntimeError("sensitive provider detail")):
            with self.assertRaises(RuntimeError):
                abstractions_observer.main()
        with closing(observation_queue.connect()) as db:
            row = db.execute("SELECT status,summary FROM observer_runs").fetchone()
        self.assertEqual(row[0], "failed")
        self.assertNotIn("sensitive provider detail", row[1])

    def test_idempotence_and_conflicting_batch(self):
        self.assertTrue(batch_state.register_batch(self.batch))
        self.assertFalse(batch_state.register_batch(self.batch))
        other = copy.deepcopy(self.batch)
        other["artifact_id"] = 101
        with self.assertRaises(ValueError):
            batch_state.register_batch(other)

    def test_claim_once_and_identical_outcome(self):
        batch_state.register_batch(self.batch)
        job = {"job_id": "job-1", "attempt_id": "attempt-1", "selected_node": "node2", "target_language": "python"}
        self.assertTrue(batch_state.register_job(42, 1, job))
        self.assertEqual(batch_state.claim_job(42, 1, "job-1"), job)
        self.assertIsNone(batch_state.claim_job(42, 1, "job-1"))
        self.assertTrue(batch_state.record_outcome(42, 1, "job-1", "attempt-1", "unknown"))
        self.assertIsNone(batch_state.claim_job(42, 1, "job-1"))
        result = {"status": "ok", "job_id": "job-1", "selected_node": "node2", "target_language": "python", "code": "pass"}
        invalid = dict(result, selected_node="node3")
        with self.assertRaises(ValueError):
            batch_state.record_outcome(42, 1, "job-1", "attempt-1", "completed", invalid)
        self.assertTrue(batch_state.record_outcome(42, 1, "job-1", "attempt-1", "completed", result))
        self.assertFalse(batch_state.record_outcome(42, 1, "job-1", "attempt-1", "completed", result))

    def test_transport_reconciles_without_resubmission(self):
        batch_state.register_batch(self.batch)
        job = {"job_id": "job-1", "attempt_id": "attempt-1", "selected_node": "node2",
               "selected_device_id": "device-2", "target_language": "python",
               "source_text": "echo hello", "source_sha256": hashlib.sha256(b"echo hello").hexdigest()}

        class Transport:
            def __init__(self):
                self.operations = []

            def _request(self, node, request, device_id):
                self.operations.append(request["operation"])
                if len(self.operations) == 1:
                    raise OSError("response lost")
                if request["operation"] == "release":
                    return {"status": "released", "job_id": "job-1", "attempt_id": "attempt-1",
                            "selected_node": "node2", "target_language": "python"}
                return {"status": "completed", "job_id": "job-1", "attempt_id": "attempt-1",
                        "selected_node": "node2", "target_language": "python",
                        "response": {"status": "ok", "job_id": "job-1", "selected_node": "node2",
                                     "target_language": "python", "code": "print('hello')"}}

        transport = Transport()
        self.assertEqual(batch_executor.execute_or_resume(42, 1, job, transport)["status"], "unknown")
        recovered = batch_executor.execute_or_resume(42, 1, job, transport)
        self.assertEqual(recovered["status"], "completed")
        self.assertEqual(recovered["result"]["code"], "print('hello')")
        self.assertTrue(recovered["released"])
        self.assertTrue(batch_executor.execute_or_resume(42, 1, job, transport)["released"])
        self.assertEqual(transport.operations, ["execute", "status", "release"])

    def test_lost_release_response_is_retried_without_reexecution(self):
        batch_state.register_batch(self.batch)
        job = {"job_id": "job-1", "attempt_id": "attempt-1", "selected_node": "node2",
               "selected_device_id": "device-2", "target_language": "python",
               "source_text": "source", "source_sha256": hashlib.sha256(b"source").hexdigest()}

        class Transport:
            def __init__(self):
                self.operations = []

            def _request(self, node, request, device_id):
                operation = request["operation"]
                self.operations.append(operation)
                identity = {"job_id": "job-1", "attempt_id": "attempt-1",
                            "selected_node": "node2", "target_language": "python"}
                if operation == "execute":
                    return {**identity, "status": "completed", "response": {
                        "status": "ok", "job_id": "job-1", "selected_node": "node2",
                        "target_language": "python", "code": "pass"}}
                if self.operations.count("release") == 1:
                    raise OSError("release response lost")
                return {**identity, "status": "released"}

        transport = Transport()
        first = batch_executor.execute_or_resume(42, 1, job, transport)
        self.assertEqual(first["status"], "completed")
        self.assertFalse(first["released"])
        second = batch_executor.execute_or_resume(42, 1, job, transport)
        self.assertTrue(second["released"])
        self.assertEqual(transport.operations, ["execute", "release", "release"])

    def test_coordinator_resumes_persisted_node_without_preparing_again(self):
        item = source_job("python")
        item["source_sha256"] = hashlib.sha256(b"source").hexdigest()
        manifest = {**self.batch, "jobs": [item]}
        job = {"job_id": item["job_id"], "attempt_id": "attempt-1", "selected_node": "node2",
               "selected_device_id": "device-2", "target_language": "python", "source_language": "html",
               "source_text": "source", "source_sha256": item["source_sha256"]}

        class Transport:
            def __init__(self):
                self.operations = []

            def _request(self, node, request, device_id):
                self.operations.append((node, request["operation"], device_id))
                identity = {"job_id": job["job_id"], "attempt_id": "attempt-1",
                            "selected_node": "node2", "target_language": "python"}
                if request["operation"] == "execute":
                    raise OSError("response lost")
                if request["operation"] == "release":
                    return {**identity, "status": "released"}
                return {**identity, "status": "completed", "response": {
                    "status": "ok", "job_id": job["job_id"], "selected_node": "node2",
                    "target_language": "python", "code": "pass"}}

        transport = Transport()
        with patch.object(batch_preparer, "prepare", return_value=[job]) as prepare:
            self.assertEqual(batch_coordinator.process(manifest, "token", transport)[0]["status"], "unknown")
            self.assertEqual(batch_coordinator.process(manifest, "token", transport)[0]["status"], "completed")
        self.assertEqual(prepare.call_count, 1)
        self.assertEqual(transport.operations, [("node2", "execute", "device-2"),
                                               ("node2", "status", "device-2"),
                                               ("node2", "release", "device-2")])

    def test_coordinator_does_not_submit_second_job_on_busy_node(self):
        items = [source_job("python"), source_job("java")]
        for item in items:
            item["source_sha256"] = hashlib.sha256(b"source").hexdigest()
        manifest = {**self.batch, "jobs": items}
        jobs = [{"job_id": item["job_id"], "attempt_id": str(uuid.uuid4()), "selected_node": "node2",
                 "selected_device_id": "device-2", "target_language": item["target_language"],
                 "source_language": "html", "source_text": "source", "source_sha256": item["source_sha256"]}
                for item in items]

        class Transport:
            def __init__(self):
                self.operations = []

            def _request(self, node, request, device_id):
                self.operations.append(request["operation"])
                job = request["job"]
                return {"status": "running", **{key: job[key] for key in
                        ("job_id", "attempt_id", "selected_node", "target_language")}}

        transport = Transport()
        with patch.object(batch_preparer, "prepare", return_value=jobs):
            result = batch_coordinator.process(manifest, "token", transport)
        self.assertEqual([item["status"] for item in result], ["submitted", "pending"])
        self.assertEqual(transport.operations, ["execute"])

    def test_result_envelope_rejects_tampering_and_wrong_run(self):
        import json
        item = source_job("python")
        manifest = {**self.batch, "jobs": [item]}
        job = {**item, "attempt_id": "attempt-1", "selected_node": "node2"}
        response = {"status": "ok", "job_id": item["job_id"], "selected_node": "node2",
                    "target_language": "python", "code": "print('ok')"}
        record = {"job": job, "status": "completed", "result": response}
        envelope = batch_results.build(manifest, [record])
        self.assertEqual(batch_results.verify(envelope, manifest)["results"][0]["code"], "print('ok')")
        changed = json.loads(envelope)
        changed["results"][0]["code"] = "print('changed')"
        with self.assertRaises(ValueError):
            batch_results.verify(json.dumps(changed).encode(), manifest)
        with self.assertRaises(ValueError):
            batch_results.verify(envelope, {**manifest, "run_attempt": 2})
        with self.assertRaises(ValueError):
            batch_results.build(manifest, [{"job": job, "status": "unknown"}])

    def test_outbox_recovers_lost_blob_and_status_responses(self):
        import io
        import json
        import urllib.error
        payload = b"encrypted signed result"
        digest = github_result_outbox.put(42, 1, "a" * 40, payload)
        remote = {"blob": None, "status": None, "posts": []}

        def opener(req, timeout):
            path = req.full_url.split("/repos/KikiKari/Projects", 1)[1]
            if req.method == "POST":
                body = json.loads(req.data)
                remote["posts"].append(path)
                if path == "/git/blobs":
                    remote["blob"] = body["content"]
                else:
                    remote["status"] = body
                raise OSError("response lost")
            if path.startswith("/git/blobs/"):
                if remote["blob"] is None:
                    raise urllib.error.HTTPError(req.full_url, 404, "not found", {}, None)
                value = {"sha": digest, "encoding": "base64", "content": remote["blob"]}
            else:
                value = {"statuses": [remote["status"]] if remote["status"] else []}
            return io.BytesIO(json.dumps(value).encode())

        self.assertEqual(github_result_outbox.deliver(42, 1, "token", opener=opener), digest)
        self.assertEqual(github_result_outbox.deliver(42, 1, "token", opener=opener), digest)
        self.assertEqual(remote["posts"], ["/git/blobs", "/statuses/" + "a" * 40])
        with self.assertRaises(ValueError):
            github_result_outbox.put(42, 1, "a" * 40, b"different")

    def test_service_persists_authenticated_result_before_delivery(self):
        import subprocess
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        item = source_job("python")
        runner = rsa.generate_private_key(public_exponent=65537, key_size=3072)
        public = runner.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
        private = runner.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                       serialization.NoEncryption())
        manifest = {**self.batch, "jobs": [item], "runner_public_key": public.decode()}
        job = {**item, "attempt_id": "attempt-1", "selected_node": "node2"}
        response = {"status": "ok", "job_id": item["job_id"], "selected_node": "node2",
                    "target_language": "python", "code": "pass"}
        record = {"job": job, "status": "completed", "result": response, "released": True}
        key = Path(self.tmp.name) / "gateway-signing"
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(key)], check=True)

        def deliver(run_id, attempt, token):
            from contextlib import closing
            with closing(observation_queue.connect()) as db, db:
                payload = db.execute("SELECT payload FROM actions_result_outbox WHERE run_id=? AND run_attempt=?",
                                     (run_id, attempt)).fetchone()[0]
            decoded = secure_result_channel.open_envelope(payload, private,
                actions_batch_service.request_identity(manifest), key.with_suffix(".pub").read_text().strip())
            self.assertEqual(batch_results.verify(decoded, manifest)["results"][0]["code"], "pass")
            return "confirmed"

        with patch.object(batch_coordinator, "process", return_value=[record]):
            self.assertEqual(actions_batch_service.tick(manifest, "token", transport=object(),
                             signing_key=key, deliver=deliver), "delivered")

    def test_observer_drives_v2_without_dispatching_legacy_requests(self):
        request = {"run_id": 42, "run_attempt": 1, "runner_public_key": "public"}
        legacy = {"run_id": 43, "run_attempt": 1}
        with patch.object(abstractions_observer, "tick_actions_batch", return_value="delivered") as tick:
            abstractions_observer.advance_actions_batches([request, legacy], "token", deadline_seconds=1)
        tick.assert_called_once_with(request, "token")

    def test_runner_receives_only_signed_run_bound_result(self):
        import io
        import json
        import subprocess
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        item = source_job("python")
        runner = rsa.generate_private_key(public_exponent=65537, key_size=3072)
        public = runner.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
        private = runner.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                       serialization.NoEncryption())
        manifest = {**self.batch, "jobs": [item], "runner_public_key": public.decode()}
        job = {**item, "attempt_id": "attempt-1", "selected_node": "node2"}
        record = {"job": job, "status": "completed", "released": True, "result": {
            "status": "ok", "job_id": item["job_id"], "selected_node": "node2",
            "target_language": "python", "code": "pass"}}
        key = Path(self.tmp.name) / "result-signing"
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(key)], check=True)
        plaintext = batch_results.build(manifest, [record])
        envelope = secure_result_channel.seal(plaintext, public, actions_batch_service.request_identity(manifest), key)
        sha = github_result_outbox.git_blob_sha(envelope)

        def opener(req, timeout):
            if "/statuses?" in req.full_url:
                value = [{"context": "openclaw/actions-result/42/1", "state": "success", "description": "result-v1 " + sha}]
            else:
                value = {"sha": sha, "encoding": "base64", "content": base64.b64encode(envelope).decode()}
            return io.BytesIO(json.dumps(value).encode())

        result = runner_result_client.receive(manifest, "token", private, key.with_suffix(".pub").read_text().strip(), opener=opener)
        self.assertEqual(result["results"][0]["code"], "pass")


class PreparationTests(unittest.TestCase):
    def test_all_targets_bind_source_and_available_node(self):
        source = b"<style>body { color: red; }</style>"
        jobs = [source_job(lang) for lang in sorted(inbox.LANGUAGES)]
        for item in jobs:
            item["source_sha256"] = hashlib.sha256(source).hexdigest()
        manager = types.SimpleNamespace(MAX_BYTES=200000, QUELLSPRACHEN={".html": "html"},
            enthaelt_zugangsdaten=lambda raw: False, zielsprachen_fuer=lambda lang, text: list(inbox.LANGUAGES),
            node_speicherstatus=lambda: {"device-2": 5 * 1024 ** 3},
            node_hat_reserve=lambda node, device, free: free.get(device, 0) >= 4 * 1024 ** 3,
            ZIELSPRACHEN={lang: {"bezeichnung": lang} for lang in inbox.LANGUAGES},
            system_anweisung=lambda lang: "prompt", markup_hinweis=lambda src, lang: "",
            MODELLE=["model"], VERSUCHE=3, ZEITLIMIT=240)
        transport = types.SimpleNamespace(available=lambda: {"node2": True, "node_ids": {"node2": "device-2"}})
        response = {"type": "file", "encoding": "base64", "content": base64.b64encode(source).decode()}
        manifest = {"run_id": 42, "run_attempt": 1, "count": 1, "jobs": jobs}
        with patch.object(batch_preparer, "load_manager", return_value=manager), \
             patch.object(batch_preparer, "api_json", return_value=response):
            result = batch_preparer.prepare(manifest, "token", transport)
        self.assertEqual({item["target_language"] for item in result}, inbox.LANGUAGES)
        self.assertTrue(all(item["selected_node"] == "node2" and item["source_text"] == source.decode() for item in result))

    def test_rejects_wrong_source_hash(self):
        item = source_job("python")
        manager = types.SimpleNamespace(MAX_BYTES=200000)
        response = {"type": "file", "encoding": "base64", "content": base64.b64encode(b"other").decode()}
        with patch.object(batch_preparer, "api_json", return_value=response), self.assertRaises(ValueError):
            batch_preparer.fetch_source(item, "token", manager)


if __name__ == "__main__":
    unittest.main()

"""Decision rules for reviewed findings; no external mutations are made here."""
from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
import re


class Priority(str, Enum):
    HIGH = "high"
    MEDIUM = "medium"
    LOW = "low"


@dataclass(frozen=True)
class Decision:
    next_status: str
    work_on_finding: bool
    artifact_removal_allowed: bool
    future_exclusion_allowed: bool


@dataclass(frozen=True)
class ArtifactEvidence:
    """Identity of a specific reviewed artifact and its finding."""
    repository: str
    path: str
    commit_sha: str
    content_sha256: str
    finding: str

    def valid(self) -> bool:
        parts = self.path.split("/")
        return (self.repository in {"KikiKari/OpenClaw", "KikiKari/Projects", "KikiKari/Onboarding"}
                and len(parts) >= 1 and all(p not in {"", ".", ".."} for p in parts)
                and "\\" not in self.path and not self.path.startswith("/")
                and bool(re.fullmatch(r"[0-9a-f]{40}", self.commit_sha))
                and bool(re.fullmatch(r"[0-9a-f]{64}", self.content_sha256))
                and bool(self.finding.strip()))


def decide(priority: Priority, status: str, feasible: bool, *,
           verified_complete: bool = False,
           evidence: ArtifactEvidence | None = None) -> Decision:
    """Return workflow decisions after assessment, not proof of remediation.

    Evidence describes an assessed finding; callers must independently verify
    the current remote content and finding before any artifact-specific action.
    """
    if not isinstance(priority, Priority):
        raise ValueError("priority must be assessed")
    if status not in {"In Review", "In Progress", "Backlog"}:
        raise ValueError("status outside assessment workflow")
    if type(feasible) is not bool or type(verified_complete) is not bool:
        raise ValueError("decision flags must be boolean")
    if evidence is not None and (not isinstance(evidence, ArtifactEvidence) or not evidence.valid()):
        raise ValueError("invalid artifact evidence")
    eligible = evidence is not None and priority in {Priority.HIGH, Priority.MEDIUM}
    if verified_complete:
        return Decision("Done", False, eligible, eligible)
    if priority == Priority.HIGH:
        return Decision("In Progress", feasible, eligible, eligible)
    if feasible:
        return Decision("In Progress", True, eligible, eligible)
    return Decision("Backlog", False, eligible, eligible)


def exclude_credential_source(db, evidence: ArtifactEvidence) -> bool:
    """Block an exact, verified source revision after local credential detection.

    Does not retain source text or credentials. A new content hash or commit is
    evaluated independently, and no existing result artifact is modified.
    """
    if not isinstance(evidence, ArtifactEvidence) or not evidence.valid() or evidence.finding != 'source_contains_credentials':
        raise ValueError('verified credential finding required')
    import provider_catalog
    decision = provider_catalog.resolve(db, evidence.finding)
    if not decision['known'] or decision['action'] != 'exclude_exact_source_and_review_credentials':
        raise ValueError('catalog does not authorize source exclusion')
    db.execute('CREATE TABLE IF NOT EXISTS observer_translation_exclusions (repository TEXT NOT NULL, path TEXT NOT NULL, commit_sha TEXT NOT NULL, content_sha256 TEXT NOT NULL, reason TEXT NOT NULL, PRIMARY KEY(repository,path,commit_sha,content_sha256))')
    db.execute('INSERT INTO observer_translation_exclusions VALUES (?,?,?,?,?) ON CONFLICT(repository,path,commit_sha,content_sha256) DO NOTHING', (evidence.repository,evidence.path,evidence.commit_sha,evidence.content_sha256,evidence.finding))
    return True


def is_credential_source_excluded(db, evidence: ArtifactEvidence) -> bool:
    if not isinstance(evidence, ArtifactEvidence) or not evidence.valid():
        raise ValueError('valid source identity required')
    table = db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='observer_translation_exclusions'").fetchone()
    if not table:
        return False
    return bool(db.execute('SELECT 1 FROM observer_translation_exclusions WHERE repository=? AND path=? AND commit_sha=? AND content_sha256=?', (evidence.repository,evidence.path,evidence.commit_sha,evidence.content_sha256)).fetchone())


def assess_source_exclusion(db, evidence: ArtifactEvidence) -> bool:
    """Allow only a catalogue-authorized, independently verified source rule."""
    actions = {'source_too_large': 'exclude_oversized_source',
               'source_invalid_utf8': 'exclude_invalid_utf8_source',
               'source_target_ineligible': 'exclude_ineligible_target',
               'source_empty': 'exclude_empty_source'}
    if not isinstance(evidence, ArtifactEvidence) or not evidence.valid() or evidence.finding not in actions:
        raise ValueError('unsupported source finding')
    import provider_catalog
    decision = provider_catalog.resolve(db, evidence.finding)
    if not decision['known'] or decision['action'] != actions[evidence.finding]:
        raise ValueError('catalog does not authorize source exclusion')
    return True

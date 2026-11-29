import sqlite3
import unittest
from decision_policy import ArtifactEvidence, exclude_credential_source, is_credential_source_excluded

class CredentialExclusionTest(unittest.TestCase):
 def test_only_exact_verified_source_is_recorded_and_idempotent(self):
  db=sqlite3.connect(':memory:')
  evidence=ArtifactEvidence('KikiKari/Projects','src/example.py','a'*40,'b'*64,'source_contains_credentials')
  self.assertFalse(is_credential_source_excluded(db,evidence))
  self.assertTrue(exclude_credential_source(db,evidence))
  self.assertTrue(is_credential_source_excluded(db,evidence))
  changed=ArtifactEvidence(evidence.repository,evidence.path,'c'*40,evidence.content_sha256,evidence.finding)
  self.assertFalse(is_credential_source_excluded(db,changed))
  exclude_credential_source(db,evidence)
  self.assertEqual(db.execute('select repository,path,commit_sha,content_sha256,reason from observer_translation_exclusions').fetchall(),[(evidence.repository,evidence.path,evidence.commit_sha,evidence.content_sha256,evidence.finding)])
 def test_unverified_or_different_finding_is_rejected(self):
  db=sqlite3.connect(':memory:')
  with self.assertRaises(ValueError):exclude_credential_source(db,ArtifactEvidence('KikiKari/Projects','../bad','a'*40,'b'*64,'source_contains_credentials'))
  with self.assertRaises(ValueError):exclude_credential_source(db,ArtifactEvidence('KikiKari/Projects','src/example.py','a'*40,'b'*64,'provider_invalid_response'))
 def test_fetch_persists_decision_without_content(self):
  import base64,hashlib,tempfile
  from pathlib import Path
  from unittest.mock import patch
  import batch_preparer, observation_queue
  data=b'credential fixture not a real secret'
  item={'source_repository':'KikiKari/Projects','source_path':'src/demo.py','source_commit':'a'*40,'source_sha256':hashlib.sha256(data).hexdigest(),'source_language':'python','target_language':'javascript'}
  class Manager:
   MAX_BYTES=1000
   QUELLSPRACHEN={'.py':'python'}
   @staticmethod
   def enthaelt_zugangsdaten(raw):return True
  response={'type':'file','encoding':'base64','content':base64.b64encode(data).decode()}
  with tempfile.TemporaryDirectory() as td, patch.object(observation_queue,'DB_PATH',Path(td)/'db'), patch.object(batch_preparer,'api_json',return_value=response):
   with self.assertRaisesRegex(ValueError,'excluded credentials'):batch_preparer.fetch_source(item,'token',Manager())
   with observation_queue.connect() as db:
    rows=db.execute('select repository,path,commit_sha,content_sha256,reason from observer_translation_exclusions').fetchall()
    self.assertEqual(len(rows),1)
    self.assertNotIn(data.decode(),str(rows))
 def test_catalog_can_withhold_automatic_exclusion(self):
  import provider_catalog
  db=sqlite3.connect(':memory:');provider_catalog.initialise(db)
  db.execute("update observer_error_catalog set action='investigate_unknown' where code='source_contains_credentials'")
  evidence=ArtifactEvidence('KikiKari/Projects','src/demo.py','a'*40,'b'*64,'source_contains_credentials')
  with self.assertRaisesRegex(ValueError,'catalog does not authorize'):exclude_credential_source(db,evidence)
 def test_verified_oversize_and_invalid_utf8_are_distinct(self):
  import base64,hashlib,tempfile
  from pathlib import Path
  from unittest.mock import patch
  import batch_preparer, observation_queue
  class Manager:
   MAX_BYTES=5
   QUELLSPRACHEN={'.py':'python'}
   @staticmethod
   def enthaelt_zugangsdaten(raw):return False
  with tempfile.TemporaryDirectory() as td, patch.object(observation_queue,'DB_PATH',Path(td)/'db'):
   for raw,reason in [(b'012345','source_too_large'),(b'\xff','source_invalid_utf8')]:
    item={'source_repository':'KikiKari/Projects','source_path':'src/demo.py','source_commit':'a'*40,'source_sha256':hashlib.sha256(raw).hexdigest(),'source_language':'python','target_language':'javascript'}
    response={'type':'file','encoding':'base64','content':base64.b64encode(raw).decode()}
    with patch.object(batch_preparer,'api_json',return_value=response), self.assertRaises(batch_preparer.SourceExcluded) as caught:
     batch_preparer.fetch_source(item,'token',Manager())
    self.assertEqual(caught.exception.reason,reason)
   # The size and encoding exclusions are re-evaluated instead of retained forever.
   with observation_queue.connect() as db:
    self.assertIsNone(db.execute("select name from sqlite_master where name='observer_translation_exclusions'").fetchone())

 def test_empty_source_is_excluded_only_after_identity_verification(self):
  import base64,hashlib,tempfile
  from pathlib import Path
  from unittest.mock import patch
  import batch_preparer, observation_queue
  class Manager:
   MAX_BYTES=100
   QUELLSPRACHEN={'.py':'python'}
   @staticmethod
   def enthaelt_zugangsdaten(raw):return False
  with tempfile.TemporaryDirectory() as td, patch.object(observation_queue,'DB_PATH',Path(td)/'db'):
   for raw in (b'', b' \n\t'):
    item={'source_repository':'KikiKari/Projects','source_path':'src/demo.py','source_commit':'a'*40,'source_sha256':hashlib.sha256(raw).hexdigest(),'source_language':'python'}
    response={'type':'file','encoding':'base64','content':base64.b64encode(raw).decode()}
    with patch.object(batch_preparer,'api_json',return_value=response), self.assertRaises(batch_preparer.SourceExcluded) as caught:
     batch_preparer.fetch_source(item,'token',Manager())
    self.assertEqual(caught.exception.reason,'source_empty')
    item['source_sha256']='b'*64
    with patch.object(batch_preparer,'api_json',return_value=response), self.assertRaisesRegex(ValueError,'source identity mismatch'):
     batch_preparer.fetch_source(item,'token',Manager())

import base64
import collections
import hashlib
import types
import unittest
from unittest.mock import patch
import batch_preparer
import github_actions_inbox as inbox
from test_batch_jobs import source_job

class BatchDistributionTests(unittest.TestCase):
    def test_new_source_targets_spread_over_available_nodes(self):
        raw = b'<style>body { color: red; }</style>'
        jobs = [source_job(lang) for lang in sorted(inbox.LANGUAGES)]
        for item in jobs: item['source_sha256'] = hashlib.sha256(raw).hexdigest()
        ids = {f'node{i}': f'device-{i}' for i in range(1, 7)}
        manager = types.SimpleNamespace(MAX_BYTES=200000, QUELLSPRACHEN={'.html':'html'},
            enthaelt_zugangsdaten=lambda _: False, zielsprachen_fuer=lambda *_: list(inbox.LANGUAGES),
            node_speicherstatus=lambda: {}, node_hat_reserve=lambda *_: True,
            ZIELSPRACHEN={lang:{'bezeichnung':lang} for lang in inbox.LANGUAGES},
            system_anweisung=lambda _: 'prompt', markup_hinweis=lambda *_: '',
            MODELLE=['model'], VERSUCHE=3, ZEITLIMIT=240)
        transport=types.SimpleNamespace(available=lambda: {**{k:True for k in ids}, 'node_ids':ids})
        response={'type':'file','encoding':'base64','content':base64.b64encode(raw).decode()}
        with patch.object(batch_preparer,'load_manager',return_value=manager), patch.object(batch_preparer,'api_json',return_value=response):
            result=batch_preparer.prepare({'run_id':42,'run_attempt':1,'count':1,'jobs':jobs},'token',transport)
        counts=collections.Counter(item['selected_node'] for item in result)
        self.assertEqual(set(counts),set(ids))
        self.assertLessEqual(max(counts.values())-min(counts.values()),1)
        self.assertTrue(all(item['selected_device_id']==ids[item['selected_node']] for item in result))

if __name__=='__main__': unittest.main()

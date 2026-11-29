import datetime,tempfile,unittest
from pathlib import Path
import manager_validation_monitor as m
class TestManagerValidation(unittest.TestCase):
 def test_only_recent_explicit_validation_diagnostics_are_reported(self):
  now=datetime.datetime.now().astimezone().replace(microsecond=0);ts=now.strftime('%Y-%m-%d %H:%M:%S');old=(now-datetime.timedelta(hours=4)).strftime('%Y-%m-%d %H:%M:%S')
  with tempfile.TemporaryDirectory() as d:
   p=Path(d)/'manager.log';p.write_text(f'{ts} | WARNING | uebersetzen:1015 |   java: verworfen — Syntaxpruefer oder Grammatik nicht verfuegbar\n{ts} | WARNING | uebersetzen:1015 |   c: verworfen — Syntaxfehler im Syntaxbaum\n{ts} | WARNING | uebersetzen:1007 |   php: Transport fehlgeschlagen (TransportUnresolved)\n{old} | WARNING | uebersetzen:1015 |   cpp: verworfen — Syntaxfehler im Syntaxbaum\n')
   self.assertEqual({(v['language'],v['rule']) for v in m.scan(p,now=now)}, {('java','validation_tool_unavailable'),('c','language_syntax_validation_failed')})
 def test_missing_dependency_is_not_reported_as_missing_checker(self):
  now=datetime.datetime.now().astimezone().replace(microsecond=0);ts=now.strftime('%Y-%m-%d %H:%M:%S')
  with tempfile.TemporaryDirectory() as d:
   p=Path(d)/'manager.log';p.write_text(f'{ts} | WARNING | uebersetzen:1015 |   perl5: verworfen — Fremdmodul fehlt hier — Syntax nicht abschliessend geprueft\n')
   self.assertEqual(m.scan(p,now=now),[{'language':'perl5','rule':'syntax_checker_missing_dependency'}])
 def test_distinct_safe_modules_are_preserved(self):
  now=datetime.datetime.now().astimezone().replace(microsecond=0);ts=now.strftime('%Y-%m-%d %H:%M:%S')
  with tempfile.TemporaryDirectory() as d:
   p=Path(d)/'manager.log';p.write_text(''.join(f'{ts} | WARNING | x | perl5: verworfen — Fremdmodul fehlt hier — Syntax nicht abschliessend geprueft (Perl-Modul {name})\n' for name in ('Foo::Bar','Other::Module','/private/path')))
   got=m.scan(p,now=now)
   self.assertEqual({v.get('module') for v in got},{'Foo::Bar','Other::Module',None})
 def test_missing_file_is_not_reported_as_success(self):
  with self.assertRaises(FileNotFoundError):m.scan('/nonexistent/manager.log')

"""Regression checks for the six added languages in the manager runtime."""
import unittest
from unittest.mock import patch
import ABSTRACTIONS_MANAGER as manager

CASES = {
 'java': ('class A {\n int x;\n void f() {\n x = 1;\n }\n}', 'class A {\n int x;\n void f( {\n x = 1;\n }\n}'),
 'c': ('int main(void) {\n int x = 1;\n x++;\n return x;\n}', 'int main(void) {\n int x = ;\n x++;\n return x;\n}'),
 'cpp': ('int main() {\n int x = 1;\n x++;\n return x;\n}', 'int main() {\n int x = ;\n x++;\n return x;\n}'),
 'php': ('<?php\n$x = 1;\n$x++;\necho $x;\n?>', '<?php\n$x = ;\n$x++;\necho $x;\n?>'),
 'fsharp': ('let x = 1\nlet y = 2\nlet z = x + y\nprintfn "%d" z\nlet t = z + 1', 'let x =\nlet y = 2\nlet z = x + y\nprintfn "%d" z\nlet t = z + 1'),
 'css': ('a {\n color: red;\n background: white;\n margin: 1px;\n padding: 2px;\n}', 'a {\n color: red;\n background: white;\n margin: 1px;\n padding: 2px;\n'),
}

class ExtraLanguageTests(unittest.TestCase):
 def test_valid_and_invalid_parser_results(self):
  for lang,(valid,invalid) in CASES.items():
   with self.subTest(language=lang):
    self.assertTrue(manager.erzeugnis_pruefen(valid,lang)[0])
    self.assertFalse(manager.erzeugnis_pruefen(invalid,lang)[0])
 def test_css_target_requires_html_with_style(self):
  self.assertIn('css',manager.zielsprachen_fuer('html','<style>a {color:red}</style>'))
  self.assertNotIn('css',manager.zielsprachen_fuer('html','<div>without style</div>'))
  self.assertNotIn('css',manager.zielsprachen_fuer('python','print(1)'))
 def test_missing_validator_is_not_accepted(self):
  with patch.object(manager.subprocess,'run',side_effect=OSError('validator unavailable')):
   self.assertFalse(manager.erzeugnis_pruefen(CASES['java'][0],'java')[0])

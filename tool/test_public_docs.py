"""Public docs describe people by role: no household names and no personal home paths."""
import hashlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# SHA-256 of the lowercase words, so this file does not name anyone either.
NAMES = {
    '1508b697895abf03d55c3841f59236ab92c9ba6ba89795c8337fcf392fdee8b4',
    'f131d724ea76232e703450f2cb7824a237463ee80379bef4447f4f3962459533',
}
HOME = re.compile(r'(?:/home|/Users)/(?!runner\b)[A-Za-z]')


def docs():
    yield from sorted((ROOT / 'design').rglob('*.md'))
    yield from (ROOT / 'AGENTS.md', ROOT / 'README.md', ROOT / 'packaging' / 'README.md')


def problems(text):
    for number, line in enumerate(text.splitlines(), 1):
        if any(hashlib.sha256(word.lower().encode()).hexdigest() in NAMES for word in re.findall(r'[A-Za-z]+', line)):
            yield number, 'names a person; write "a household member", "the household" or "(request, <date>)"'
        if HOME.search(line):
            yield number, 'personal home path; write ~ or a placeholder'


class PublicDocsTest(unittest.TestCase):
    def test_docs_name_no_household_member(self):
        found = [f'{path.relative_to(ROOT)}:{number}: {why}'
                 for path in docs() for number, why in problems(path.read_text(encoding='utf-8'))]
        self.assertEqual(found, [])

    def test_check_sees_a_name_and_a_home_path(self):
        name = 'alex'
        NAMES.add(hashlib.sha256(name.encode()).hexdigest())
        self.addCleanup(NAMES.discard, hashlib.sha256(name.encode()).hexdigest())
        self.assertEqual([n for n, _ in problems("ok\nAlex's rule\n--for alex\n/home/someone/x\n~/x")], [2, 3, 4])


if __name__ == '__main__':
    unittest.main()

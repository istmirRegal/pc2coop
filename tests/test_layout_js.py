"""Layout rules of the multiplayer layer that only show in the game (2.4.0, P7).

Found in the test copy on 2026-12-03 and fixed; these checks keep them from coming back:
- "…" only shows on the element that holds the text itself. Around a <span> (keep()) a long
  board title was cut off hard.
- Name tags in the park stay on one line (a long name took two).
- No name tags over the mark's menu.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe'
LAYER = (ROOT / 'ui/UIGameface/js/pc2coop/CoopLayer.js').read_text(encoding='utf-8')
LABELS = (ROOT / 'ui/UIGameface/js/common/debug/DebugToolImports.js').read_text(encoding='utf-8')
MANAGER = (ROOT / 'Main/managers/pc2coopqa.lua').read_text(encoding='utf-8')


class LayoutTest(unittest.TestCase):
    def test_ellipsis_is_never_set_around_a_kept_span(self):
        # An element with textOverflow whose only text child is keep(...) shows no "…".
        for match in re.finditer(r"textOverflow: 'ellipsis'[^)]*\}\s*\}?\s*,\s*([^\n]+)", LAYER):
            self.assertNotIn('keep(', match.group(1), match.group(0)[:160])
        self.assertIn("keepLine((item.done ? '✓ ' : '') + item.title, oneLine)", LAYER)

    def test_name_tags_stay_on_one_line(self):
        quiet = re.search(r'const QUIET = \{(.*?)\};', LABELS, re.S).group(1)
        self.assertIn("whiteSpace: 'nowrap'", quiet)
        self.assertIn("textOverflow: 'ellipsis'", quiet)
        self.assertIn('item.style.fontSize = sizeFor(tag[2]);', LABELS)

    def test_no_name_tags_while_the_mark_menu_is_open(self):
        self.assertIn('self.labels.Show(menuOpen and {} or tags,delta)', MANAGER)
        self.assertIn('self.session.Context()~=nil', MANAGER)


if __name__ == '__main__':
    unittest.main()

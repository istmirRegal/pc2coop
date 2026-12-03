"""S2 cell hash (sync.lua `hashText`/`wrap`) in the game's number type.

The game's Lua counts in 32-bit floats (24-bit mantissa): in the test copy (2026-12-03) the sums
of a 32-bit hash had their low 4-15 bits always zero. The hash therefore keeps every step below
2^24 and puts a remainder from the float division right. This test computes it the way the game
does (each operation rounded to float32) and checks it against exact integers.
"""
import math
from pathlib import Path
import random
import re
import struct
import unittest

SOURCE = (Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop/sync.lua').read_text(encoding='utf8')


def f32(value):
    return struct.unpack('f', struct.pack('f', value))[0]


def wrap32(v, m):
    q = f32(math.floor(f32(v / m)))
    v = f32(v - f32(q * m))
    if v < 0:
        v = f32(v + m)
    elif v >= m:
        v = f32(v - m)
    return v


def hash32(text, m1, m2):
    a, b = 7.0, 11.0
    for c in text.encode('utf8'):
        a = wrap32(f32(f32(a * 31) + c), m1)
        b = wrap32(f32(f32(b * 29) + c), m2)
    return int(a), int(b)


def hash_exact(text, m1, m2):
    a, b = 7, 11
    for c in text.encode('utf8'):
        a, b = (a * 31 + c) % m1, (b * 29 + c) % m2
    return a, b


class CellHashFloat32Test(unittest.TestCase):
    def setUp(self):
        moduli = re.search(r'local M1, M2 = (\d+), (\d+)', SOURCE)
        self.m1, self.m2 = int(moduli.group(1)), int(moduli.group(2))

    def test_every_step_stays_exact_in_float32(self):
        self.assertLess((self.m1 - 1) * 31 + 255, 2 ** 24)
        self.assertLess((self.m2 - 1) * 29 + 255, 2 ** 24)
        rng = random.Random(3)
        for _ in range(3000):
            gid = rng.choice(['P', 'g', 'w200-']) + str(rng.randrange(1, 10 ** 6))
            key = '%s,%s,%d,%d,%d,%d,%d,%d,%d' % (gid, rng.choice(['AQ_Rock_04', 'Pipe', 'Tree_Oak_03']),
                                                  *[rng.randrange(-8000, 8000) for _ in range(3)],
                                                  *[rng.randrange(-50, 51) for _ in range(4)])
            self.assertEqual(hash32(key, self.m1, self.m2), hash_exact(key, self.m1, self.m2), key)

    def test_cell_sums_stay_exact(self):
        rng = random.Random(4)
        exact, game = 0, 0.0
        for _ in range(5000):
            h = rng.randrange(self.m1)
            exact = (exact + h) % self.m1
            game = wrap32(f32(game + h), self.m1)
        self.assertEqual(int(game), exact)


if __name__ == '__main__':
    unittest.main()

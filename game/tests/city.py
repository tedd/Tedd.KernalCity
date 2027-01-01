"""Checks the city that the game made and the traffic. game/check.sh runs it after game/tests/play.txt, which
writes game/tests/out/map.bin (the map, 78 rows of 256 bytes) and ent.bin (the entity arrays, 32 bytes each:
type, x low, x high, y low, y high, ...). Exit code 0: correct."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
d = open(os.path.join(here, "out", "map.bin"), "rb").read()
e = open(os.path.join(here, "out", "ent.bin"), "rb").read()
W, H, START = 96, 78, (4, 4)
free = lambda x, y: d[y * 256 + x] < 128          # bit 7: a wall
bad = []
seen = {START}; todo = [START]
while todo:
    x, y = todo.pop()
    for a, b in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
        if 0 <= a < W and 0 <= b < H and free(a, b) and (a, b) not in seen:
            seen.add((a, b)); todo.append((a, b))
cells = [(x, y) for y in range(H) for x in range(W) if free(x, y)]
lost = [c for c in cells if c not in seen]
if lost: bad.append("cells that cannot be reached: %s" % lost[:10])
if any(free(x, y) for x, y in cells if x in (0, W - 1) or y in (0, H - 1)): bad.append("the map is open at its edge")
roads = sum(1 for x, y in cells if d[y * 256 + x] < 2)
if len(cells) < 4000 or roads < 1500: bad.append("too few streets: %d free cells, %d road cells" % (len(cells), roads))
cars = 0
for i in range(32):
    t, x, y = e[i], e[64 + i], e[128 + i]
    if t and not free(x, y) and t != 9: bad.append("entity %d (type %d) is in a wall at (%d, %d)" % (i, t, x, y))
    if t == 5:
        cars += 1
        if d[y * 256 + x] > 1: bad.append("car %d is not on the road: (%d, %d)" % (i, x, y))
if cars == 0: bad.append("no car with a driver")
print("city: %d free cells, all reached: %s; %d road cells; %d cars with a driver on the road" %
      (len(cells), not lost, roads, cars))
for b in bad: print("FAIL  " + b)
sys.exit(1 if bad else 0)

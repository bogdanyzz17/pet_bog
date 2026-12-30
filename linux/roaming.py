"""Plan walks in Qt's global logical coordinates, including negative origins."""
from collections import deque
from math import hypot
import random

from PyQt6.QtCore import QPoint, QRect


def clamp(point, rect):
    return QPoint(max(rect.left(), min(point.x(), rect.right())),
                  max(rect.top(), min(point.y(), rect.bottom())))


def portal(a, b):
    """Closest legal top-left positions on two screens along their shared axis."""
    def axis(lo, hi, other_lo, other_hi):
        if hi < other_lo:
            return hi, other_lo
        if other_hi < lo:
            return lo, other_hi
        middle = (max(lo, other_lo) + min(hi, other_hi)) // 2
        return middle, middle

    x, u = axis(a.left(), a.right(), b.left(), b.right())
    y, v = axis(a.top(), a.bottom(), b.top(), b.bottom())
    return QPoint(x, y), QPoint(u, v)


class Roaming:
    def __init__(self, areas, size):
        self.areas = []
        self.limits = []
        for area in areas:
            # Legal coordinates of the window origin when the whole pet fits.
            limit = area.adjusted(0, 0, 1-size.width(), 1-size.height())
            if limit.isValid() and area not in self.areas:
                self.areas.append(QRect(area))
                self.limits.append(limit)
        if not self.areas:
            raise ValueError("No screen fits the pet")
        self.route = deque()
        self.tour = deque()

    def nearest(self, pos):
        return min(range(len(self.limits)),
                   key=lambda i: (clamp(pos, self.limits[i])-pos).manhattanLength())

    def reset(self):
        self.route.clear()
        self.tour.clear()

    def _plan_tour(self, root):
        # A spanning tree avoids jumping over intervening monitors. Traverse
        # each link both ways so a T-shaped layout cannot starve one branch.
        def cost(i, j):
            a, b = portal(self.limits[i], self.limits[j])
            gap = (a-b).manhattanLength()
            return (not self.connected(i, j, a, b), gap)

        tree = [[] for _ in self.areas]
        seen = {root}
        pending = set(range(len(tree))) - seen
        while pending:
            _, i, j = min((cost(i, j), i, j) for i in seen for j in pending)
            tree[i].append(j)
            seen.add(j)
            pending.remove(j)

        def visit(i):
            for j in tree[i]:
                self.tour.append(j)
                visit(j)
                self.tour.append(i)
        visit(root)

    def connected(self, i, j, a, b):
        # Only interpolate across a seam wide enough for the entire sprite.
        left, right = self.areas[i], self.areas[j]
        return ((a.y() == b.y() and max(left.left(), right.left()) <= min(left.right(), right.right())+1)
                or (a.x() == b.x() and max(left.top(), right.top()) <= min(left.bottom(), right.bottom())+1))

    def plan(self, pos):
        i = self.nearest(pos)
        if len(self.areas) > 1:
            if not self.tour:
                self._plan_tour(i)
            j = self.tour.popleft()
            a, b = portal(self.limits[i], self.limits[j])
            self.route.append((a, False))
            self.route.append((b, not self.connected(i, j, a, b)))
            i = j
        rect = self.limits[i]
        # Pick an interior point away from the seam before pausing.
        x = rect.left() + random.randint(rect.width()//5, 4*(rect.width()-1)//5)
        y = random.randint(rect.top(), rect.bottom())
        self.route.append((QPoint(x, y), False))

    def advance(self, pos, speed):
        if not self.route:
            self.plan(pos)
        goal, skip_gap = self.route[0]
        delta = goal-pos
        distance = hypot(delta.x(), delta.y())
        if skip_gap or distance <= speed:
            self.route.popleft()
            return goal
        return pos + delta*(speed/distance)

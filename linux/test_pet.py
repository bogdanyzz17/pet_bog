import os
import json
import tempfile
import unittest
from unittest.mock import patch
from datetime import datetime
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
if os.getenv("DESKPET_TEST_SCREENS"):
    os.environ["QT_QPA_PLATFORM"] += ":configfile=" + os.environ["DESKPET_TEST_SCREENS"]
from deskpet import QApplication, Pet, DATA, QPoint, FPS
from activity import Codex, signal
from PyQt6.QtCore import QRect, QSize
from PyQt6.QtGui import QRegion
from roaming import Roaming


class DesktopTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QApplication.instance() or QApplication([])

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        os.environ.update(CODEX_HOME=tmp.name, XDG_CONFIG_HOME=tmp.name)
        self.pet = Pet()
        self.pet.timer.stop()
        self.pet.sensors.poll = lambda: None
        self.addCleanup(self.pet.shutdown)

    def test_sprites(self):
        pet = self.pet
        self.assertEqual(len(DATA["names"]), 6)
        for i in range(6):
            pet.change(i)
            for pose, (start, count) in DATA["frames"].items():
                self.assertGreater(count, 0)
                self.assertLessEqual(start+count, pet.sheet.height()//38*32)
                pix = pet.sheet.copy(start%32*48, start//32*38, 48, 38).toImage()
                self.assertTrue(any(pix.pixelColor(x, y).alpha() for x in range(48) for y in range(38)))
            for key, _, _ in DATA["effects"]:
                pet.play(key)
                pet.step()
                self.assertFalse(pet.picture.isNull())
        self.assertEqual(len(DATA["effects"]), 14)

    def test_pose(self):
        pet = self.pet
        pet.typed(6)
        self.assertEqual(pet.pose, "coding")
        for _ in range(9):
            pet.step()
        self.assertEqual(pet.pose, "thinking")
        for _ in range(36):
            pet.step()
        self.assertEqual(pet.pose, "sit")
        pet.sleep()
        pet.typed()
        self.assertEqual(pet.pose, "nap")
        pet.sleep()
        pet.fly("jump", QPoint(300, 240))
        for _ in range(18):
            pet.step()
        self.assertEqual(pet.pos(), QPoint(300, 240))
        pet.work = 59
        pet.minutes = 4
        pet.typed()
        pet.poll()
        self.assertEqual(pet.level, 1)
        pet.change(4)
        self.assertEqual(pet.minutes, 5)

    def test_menu(self):
        menu = self.pet.menu()
        menu.actions()[1].menu().actions()[2].trigger()
        self.assertEqual(self.pet.friend, 2)
        self.pet.choose_size(5)
        self.assertEqual(self.pet.width(), 240)
        self.pet.shutdown()
        other = Pet()
        self.assertEqual((other.friend, other.scale), (2, 5))
        other.timer.stop()
        other.shutdown()

    def test_routes_stay_on_desktop(self):
        main = QRect(0, 0, 1920, 1080)
        left = QRect(-1280, -200, 1280, 1024)
        top = QRect(200, -1080, 1920, 1080)
        right = QRect(1920, 450, 1080, 1920)
        below = QRect(-600, 1080, 1920, 1080)
        for areas in [[main], [main, left], [main, top], [main, right],
                      [main, below], [left, main, right, top, below]]:
            for scale in (2, 3, 5):
                with self.subTest(screens=areas, scale=scale):
                    size = QSize(48*scale, 38*scale)
                    layout = Roaming(areas, size)
                    desktop = QRegion()
                    for area in areas:
                        desktop |= QRegion(area)
                    pos = areas[0].topLeft()
                    visited = {0}
                    for _ in range(12000):
                        old = pos
                        pos = layout.advance(pos, 3*scale)
                        self.assertLessEqual((pos-old).manhattanLength(), 5*scale)
                        self.assertTrue(QRegion(QRect(pos, size)).subtracted(desktop).isEmpty())
                        if not layout.route:
                            visited.add(layout.nearest(pos))
                            if not layout.tour:
                                break
                    self.assertEqual(visited, set(range(len(areas))))
                    self.assertFalse(layout.tour)

    def test_gap_and_narrow_seam(self):
        for other in (QRect(840, 0, 800, 600), QRect(800, 560, 800, 600)):
            layout = Roaming([QRect(0, 0, 800, 600), other], self.pet.size())
            pos = QPoint(0, 0)
            for _ in range(500):
                pos = layout.advance(pos, 9)
                self.assertTrue(any(limit.contains(pos) for limit in layout.limits))
                if not layout.route:
                    break
            self.assertTrue(layout.limits[1].contains(pos))

    def test_unplug_while_walking(self):
        pet = self.pet
        main = QRect(0, 0, 1024, 768)
        other = QRect(-1280, 0, 1280, 720)
        pet.set_areas([main, other])
        pet.move(-900, 200)
        pet.start("walk", 400)
        pet.step()
        self.assertTrue(pet.roaming.route)
        pet.set_areas([main])
        self.assertEqual(pet.area, main)
        self.assertTrue(main.contains(pet.geometry()))
        self.assertFalse(pet.roaming.route)
        pet.set_areas([main, other])
        pet.toggle("pinned")
        pos = pet.pos()
        for _ in range(100):
            pet.step()
        self.assertEqual(pet.pos(), pos)

    def test_two_axis_walk_and_ledge(self):
        pet = self.pet
        area = QRect(0, 0, 1200, 800)
        pet.set_areas([area])
        pet.move(0, 0)
        pet.start("walk", 100)
        with patch("roaming.random.randint", side_effect=[450, 300]):
            pet.step()
        self.assertGreater(pet.x(), 0)
        self.assertGreater(pet.y(), 0)
        pet.platform = ("win", 0, 600, pet.y())
        y = pet.y()
        pet.step()
        self.assertEqual(pet.y(), y)

    def test_qt_virtual_desktop(self):
        if len(self.app.screens()) < 2:
            self.skipTest("Pass -platform offscreen:configfile=... for multiple screens")
        pet = self.pet
        pet.show()
        self.addCleanup(pet.hide)
        pet.codex = None
        seen = set()
        with patch("deskpet.random.randrange", return_value=7):
            for _ in range(5000):
                pet.step()
                self.app.processEvents()
                seen.add(pet.screen().name())
                if len(seen) == len(self.app.screens()):
                    break
        self.assertEqual(seen, {s.name() for s in self.app.screens()})

    def test_codex(self):
        def event(name, **kwargs):
            return json.dumps({"type":"event_msg","payload":{"type":name,**kwargs}})
        folder = self.root/datetime.now().strftime("%Y/%m/%d")
        folder.mkdir(parents=True)
        path = folder/"test.jsonl"
        path.write_text(event("task_complete")+"\n")
        watcher = Codex(self.root)
        self.assertEqual(watcher.poll(), [])
        with path.open("a") as out:
            out.write(event("task_started")+"\n"+event("task_complete"))
        self.assertEqual(watcher.poll(), ["start"])
        self.assertTrue(watcher.active)
        with path.open("a") as out:
            out.write("\n")
        self.assertEqual(watcher.poll(), ["done"])
        self.assertFalse(watcher.active)
        failed = event("item_completed", item={"type":"CommandExecution","exit_code":1,"command":["make"]})
        self.assertEqual(signal(failed.encode()), "failed")
        self.assertIsNone(signal(b"{}"))


if __name__ == "__main__":
    unittest.main()

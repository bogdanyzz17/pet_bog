import os
import json
import tempfile
import unittest
from datetime import datetime
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
from deskpet import QApplication, Pet, DATA, QPoint, FPS
from activity import Codex, signal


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

#!/usr/bin/python3
import json
import os
import random
import sys
import time
from pathlib import Path

from PyQt6.QtCore import QPoint, QRect, QSettings, Qt, QTimer
from PyQt6.QtGui import QCursor, QIcon, QPainter, QPixmap
from PyQt6.QtWidgets import QApplication, QMenu, QSystemTrayIcon, QToolTip, QWidget

from activity import Codex, Keyboard, Sensors, active_window
from roaming import Roaming, clamp

ASSETS = Path(__file__).resolve().parent/"assets"
DATA = json.loads((ASSETS/"index.json").read_text())
LABELS = {key: phrase for key, _, phrase in DATA["effects"]}
RANKS = ["Стажёр", "Junior", "Middle", "Senior", "Lead", "Архитектор", "Легенда продакшена"]
LIMITS = [0, 5, 20, 60, 150, 360, 720]
FPS = 15


class Pet(QWidget):
    def __init__(self):
        super().__init__()
        config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home()/".config"))/"DeskPet"/"DeskPet.ini"
        self.settings = s = QSettings(str(config), QSettings.Format.IniFormat)
        self.friend = s.value("friend", 0, int) % len(DATA["names"])
        self.scale = max(2, min(5, s.value("scale", 3, int)))
        self.minutes = max(0, s.value("minutes", 0, int))
        self.pinned = s.value("pinned", False, bool)
        self.talking = s.value("talking", True, bool)
        self.x11 = QApplication.platformName() == "xcb"
        self.overlay = self.x11 or QApplication.platformName() == "offscreen"
        self.ledges = self.x11 and s.value("ledges", False, bool)
        self.keyboard = None
        self.codex = Codex() if s.value("codex", True, bool) else None
        self.sensors = Sensors()
        self.asleep = False
        self.pressed = self.drag = None
        self.flight = self.platform = None
        self.direction = -1
        self.frame = self.work = self.burst = 0
        self.last_error = self.last_key = -1000
        self.frame_key = None
        self.picture = QPixmap()
        self.setWindowIcon(QIcon(str(ASSETS/"deskpet.png")))
        if self.overlay:
            flags = Qt.WindowType
            self.setWindowFlags(flags.FramelessWindowHint | flags.WindowStaysOnTopHint |
                                flags.Tool | flags.WindowDoesNotAcceptFocus)
            self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
            self.setAttribute(Qt.WidgetAttribute.WA_ShowWithoutActivating)
        else:
            self.setStyleSheet("background: #29263f")
        self.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.customContextMenuRequested.connect(self.context_menu)
        self.tray = None
        if QSystemTrayIcon.isSystemTrayAvailable():
            self.tray = QSystemTrayIcon(self.windowIcon(), self)
            self.tray.setToolTip("DeskPet")
            self.tray_menu = QMenu(self)
            self.tray_menu.aboutToShow.connect(lambda: self.menu(self.tray_menu))
            self.tray.setContextMenu(self.tray_menu)
            self.tray.activated.connect(self.tray_click)
            self.tray.show()
        self.layout_timer = QTimer(self)
        self.layout_timer.setSingleShot(True)
        self.layout_timer.timeout.connect(self.refresh_layout)
        app = QApplication.instance()
        app.screenAdded.connect(self.watch_screen)
        app.screenRemoved.connect(self.layout_changed)
        for screen in app.screens():
            self.watch_screen(screen)
        self.change(self.friend)
        self.home()
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.step)
        self.timer.start(round(1000/FPS))
        if self.x11 and s.value("typing", False, bool):
            self.toggle("typing")

    @property
    def level(self):
        return max(i for i, t in enumerate(LIMITS) if self.minutes >= t)

    def watch_screen(self, screen):
        screen.geometryChanged.connect(self.layout_changed)
        screen.availableGeometryChanged.connect(self.layout_changed)
        self.layout_changed()

    def layout_changed(self, *_):
        # During hotplug Qt may emit several changes before the layout settles.
        self.layout_timer.start(100)

    def refresh_layout(self):
        areas = [screen.availableGeometry().intersected(screen.geometry())
                 for screen in QApplication.screens()]
        self.set_areas(areas)

    def set_areas(self, areas):
        if not any(a.width() >= self.width() and a.height() >= self.height() for a in areas):
            # A headless display can report an empty area during startup.
            areas = [QRect(0, 0, self.width(), self.height())]
        self.roaming = Roaming(areas, self.size())
        self.flight = self.platform = None
        self.pressed = self.drag = None
        i = self.roaming.nearest(self.pos())
        self.area = self.roaming.areas[i]
        if self.overlay:
            self.move(clamp(self.pos(), self.roaming.limits[i]))
        if self.pose in ("jump", "chute", "carry"):
            self.start("sit", 36)

    def home(self):
        self.layout_timer.stop()
        self.setFixedSize(48*self.scale, 38*self.scale)
        self.refresh_layout()
        cursor = QCursor.pos()
        self.area = next((a for a in self.roaming.areas if a.contains(cursor)), self.area)
        if self.overlay:
            self.move(self.area.left()+int(0.7*(self.area.width()-self.width())), self.floor)
        if self.overlay and len(self.roaming.areas) > 1 and not self.pinned and not self.asleep:
            self.roaming.plan(self.pos())
        self.start("nap" if self.asleep else "sit", 36)

    def walk(self):
        if self.underMouse():
            self.start("sit", 40)
            return
        if self.platform:
            lo, hi = self.platform[1:3]
            x = self.x()+self.direction*self.scale
            if not lo <= x <= hi:
                self.direction *= -1
                self.start("sit", 40)
            self.move(max(lo, min(x, hi)), self.y())
            return
        dest = self.roaming.advance(self.pos(), 3*self.scale)
        if dest.x() != self.x():
            self.direction = 1 if dest.x() > self.x() else -1
        self.move(dest)
        self.area = self.roaming.areas[self.roaming.nearest(dest)]
        if not self.roaming.route:
            self.start("sit", 40)

    @property
    def floor(self):
        return max(self.area.top(), self.area.bottom()-self.height()-2)

    def shutdown(self):
        self.layout_timer.stop()
        if self.keyboard:
            self.keyboard.close()
            self.keyboard = None
        self.settings.sync()

    def change(self, idx):
        self.flight = None
        self.sheet = QPixmap(str(ASSETS/f"{idx}.png"))
        if self.sheet.isNull():
            raise RuntimeError("DeskPet: отсутствуют кадры питомца")
        self.friend = idx
        self.settings.setValue("friend", idx)
        self.setWindowTitle("DeskPet · "+DATA["names"][idx])
        self.frame_key = None
        self.asleep = False
        self.start("love", 20)

    def start(self, pose, duration):
        self.pose, self.tick, self.until = pose, 0, duration

    def say(self, text):
        if self.talking and self.isVisible():
            QToolTip.showText(self.mapToGlobal(QPoint(0, -35)), text, self, QRect(), 2500)

    def effect(self, key):
        if self.asleep or self.drag is not None or self.flight:
            return
        self.start(key, 36)
        self.say(LABELS[key])

    def animate(self):
        name = self.pose
        if name == "coding":
            name += str(self.level)
            if time.localtime().tm_hour in (23, 0, 1, 2, 3, 4, 5):
                name += "n"
        start, count = DATA["frames"][name]
        n = start + (self.tick * (2 if self.burst >= 5 and self.pose == "coding" else 1)) % count
        key = (n, self.direction, self.scale)
        if key == self.frame_key:
            return
        self.frame_key = key
        pix = self.sheet.copy(n % 32*48, n//32*38, 48, 38)
        if self.direction == -1:
            pix = QPixmap.fromImage(pix.toImage().mirrored(True, False))
        self.picture = pix.scaled(self.size())
        if self.x11:
            self.setMask(self.picture.mask())
        self.update()

    def paintEvent(self, _):
        painter = QPainter(self)
        painter.drawPixmap(0, 0, self.picture)
        painter.end()

    def typed(self, count=1):
        if self.asleep or self.pose in ("eat", "carry") or self.flight:
            return
        self.burst = self.burst+count if self.frame-self.last_key < 4 else count
        self.last_key = self.frame
        if self.pose != "coding":
            self.start("coding", 9)
        self.until = self.tick+9

    def poll(self):
        active = False
        if self.codex:
            for event in self.codex.poll():
                if event == "failed":
                    self.last_error = self.frame
                    self.effect("fail")
                elif event == "done" and self.frame-self.last_error > 60:
                    self.effect("ok")
                elif event == "start" and not self.asleep:
                    self.say("Codex за работой…")
            active = bool(self.codex.active)
        if self.asleep or self.flight:
            return
        if active and self.pose not in ("fail", "ok", "eat"):
            if self.pose != "coding":
                self.start("coding", 19)
            self.until = self.tick+19
        event = self.sensors.poll()
        if event and self.pose in ("walk", "sit", "nap"):
            self.effect(event)
        if active or self.frame-self.last_key < 60*FPS:
            self.work += 1
            if self.work == 60:
                self.work = 0
                old = self.level
                self.minutes += 1
                self.settings.setValue("minutes", self.minutes)
                if old != self.level:
                    self.say("Повышение! "+RANKS[self.level])
        if self.ledges and not self.pinned:
            self.follow_window()

    def follow_window(self):
        result = active_window()
        target = None
        if result:
            wid, x, y, w = result
            ratio = self.devicePixelRatioF()
            x, y, w = round(x/ratio), round(y/ratio), round(w/ratio)
            low = max(x, self.area.left())
            high = min(self.area.right()+1, x+w)-self.width()
            top = y-self.height()
            if high > low and self.area.top() <= top < self.floor:
                target = (wid, low, high, top)
        if self.platform and (not target or target[0] != self.platform[0]):
            self.platform = None
            self.fly("chute", QPoint(self.x(), self.floor))
        elif self.platform:
            self.platform = target
            self.move(max(target[1], min(target[2], self.x())), target[3])
        elif target and self.pose in ("sit", "walk"):
            self.roaming.reset()
            self.platform = target
            self.fly("jump", QPoint(random.randint(target[1], target[2]), target[3]))

    def fly(self, pose, dest):
        self.flight = self.pos(), dest
        self.start(pose, 18 if pose == "jump" else 30)

    def step(self):
        self.frame += 1
        keys = self.keyboard.poll() if self.keyboard else 0
        if self.pressed is not None:
            return
        if self.frame % FPS == 0:
            self.poll()
        if keys:
            self.typed(keys)
        self.tick += 1
        if self.flight:
            origin, target = self.flight
            u = min(1, self.tick/self.until)
            arc = round(220*u*(1-u)) if self.pose == "jump" else 0
            pos = origin + (target-origin)*u - QPoint(0, arc)
            self.move(clamp(pos, self.roaming.limits[self.roaming.areas.index(self.area)]))
            if u >= 1:
                self.flight = None
                self.start("sit", 45)
        elif self.pose == "walk" and self.overlay and not self.pinned:
            self.walk()
        if self.tick >= self.until:
            if self.asleep:
                self.start("nap", 180)
            elif self.pose == "coding":
                self.start("thinking", 36)
            elif self.pose == "sit":
                choice = 9 if self.roaming.route else random.randrange(10)
                if choice < 2:
                    self.start("nap", 160)
                elif choice == 2:
                    self.effect(random.choice(("coffee", "rack", "yawn")))
                elif self.pinned or not self.overlay:
                    self.start("sit", 90)
                else:
                    self.start("walk", random.randint(64, 176) if self.platform else 60*FPS)
            else:
                self.start("sit", random.randint(36, 90))
        self.animate()

    def mousePressEvent(self, event):
        if event.button() == Qt.MouseButton.LeftButton:
            self.pressed = event.globalPosition().toPoint()
            self.origin = self.pos()

    def mouseMoveEvent(self, event):
        if self.pressed is None or not self.overlay:
            return
        delta = event.globalPosition().toPoint()-self.pressed
        if delta.manhattanLength() < 4 and self.drag is None:
            return
        self.drag = True
        self.platform = self.flight = None
        self.roaming.reset()
        dest = self.origin+delta
        cursor = event.globalPosition().toPoint()
        i = next((i for i, area in enumerate(self.roaming.areas) if area.contains(cursor)),
                 self.roaming.nearest(dest))
        self.area = self.roaming.areas[i]
        self.move(clamp(dest, self.roaming.limits[i]))
        self.start("carry", 1)
        self.animate()

    def mouseReleaseEvent(self, event):
        if event.button() == Qt.MouseButton.LeftButton:
            self.asleep = False
            self.flight = None
            self.start("sit" if self.drag else "love", 20)
            self.drag = self.pressed = None

    def toggle(self, key):
        if key == "typing":
            if self.keyboard:
                self.keyboard.close()
                self.keyboard = None
            else:
                try:
                    self.keyboard = Keyboard()
                except (OSError, AttributeError):
                    self.say("XInput 2 недоступен")
            value = bool(self.keyboard)
        elif key == "codex":
            self.codex = None if self.codex else Codex()
            value = bool(self.codex)
        else:
            value = not getattr(self, key)
            setattr(self, key, value)
            if key == "ledges" and not value:
                self.home()
            if key == "pinned":
                self.roaming.reset()
                self.platform = self.flight = None
                self.start("sit", 40)
        self.settings.setValue(key, value)

    def choose_size(self, size):
        self.scale = size
        self.settings.setValue("scale", size)
        self.home()
        self.animate()

    def play(self, key):
        self.asleep = False
        self.flight = None
        if key == "eat":
            self.start(key, 38)
        elif key in ("jump", "chute") and self.overlay:
            self.fly(key, self.pos() if key == "jump" else QPoint(self.x(), self.floor))
        else:
            self.effect(key)

    def sleep(self):
        self.flight = None
        self.asleep = self.pose != "nap"
        self.start("nap" if self.asleep else "sit", 90)

    def tray_click(self, reason):
        if reason == QSystemTrayIcon.ActivationReason.Trigger:
            self.visibility()

    def visibility(self):
        if self.isVisible():
            self.hide()
            self.timer.stop()
            if self.keyboard:
                self.keyboard.close()
                self.keyboard = None
        else:
            self.show()
            if self.x11 and self.settings.value("typing", False, bool) and not self.keyboard:
                self.toggle("typing")
            if self.codex:
                self.codex = Codex()
            self.timer.start()

    def context_menu(self, point):
        menu = self.menu()
        menu.exec(self.mapToGlobal(point))

    def menu(self, menu=None):
        if menu is None:
            menu = QMenu()
        menu.clear()

        def add(parent, text, callback, checked=None):
            action = parent.addAction(text)
            action.triggered.connect(lambda _=False: callback())
            if checked is not None:
                action.setCheckable(True)
                action.setChecked(checked)
            return action

        menu.addAction(f"{DATA['names'][self.friend]} · {RANKS[self.level]} · {self.minutes} мин").setEnabled(False)
        friends = menu.addMenu("Выбрать питомца")
        for idx, name in enumerate(DATA["names"]):
            add(friends, name, lambda i=idx: self.change(i), idx == self.friend)
        demo = menu.addMenu("Показать реакцию")
        for key, label, _ in DATA["effects"]:
            add(demo, label, lambda k=key: self.play(k))
        prefs = menu.addMenu("Поведение")
        for label, key, checked in [
                ("Печатать со мной · X11", "typing", self.keyboard),
                ("События Codex", "codex", self.codex),
                ("Реплики", "talking", self.talking),
                ("Гулять по окнам · X11", "ledges", self.ledges)]:
            a = add(prefs, label, lambda k=key: self.toggle(k), bool(checked))
            a.setEnabled((self.x11 or key not in ("typing", "ledges")) and (self.isVisible() or key != "typing"))
        sizes = menu.addMenu("Размер")
        for i, name in enumerate(("Маленький", "Обычный", "Большой", "Огромный"), 2):
            add(sizes, name, lambda n=i: self.choose_size(n), self.scale == i)
        menu.addSeparator()
        add(menu, DATA["food"][self.friend], lambda: self.play("eat"))
        add(menu, "Разбудить" if self.pose == "nap" else "Уложить спать", self.sleep)
        if self.overlay:
            add(menu, "Оставить на месте", lambda: self.toggle("pinned"), self.pinned)
            add(menu, "Вернуть вниз", self.home)
        if self.tray:
            add(menu, "Скрыть" if self.isVisible() else "Показать", self.visibility)
        add(menu, "Завершить DeskPet", QApplication.quit)
        return menu


if __name__ == "__main__":
    if os.environ.get("DISPLAY"):
        os.environ.setdefault("QT_QPA_PLATFORM", "xcb")
    app = QApplication(sys.argv)
    app.setApplicationName("DeskPet")
    pet = Pet()
    app.aboutToQuit.connect(pet.shutdown)
    pet.animate()
    pet.show()
    sys.exit(app.exec())

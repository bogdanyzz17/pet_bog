import AppKit

final class PetView: NSView {
    weak var owner: Pet?
    var picture = Cat.frame(.sit,tick:5)
    var mirrored = false
    var press = CGPoint.zero
    var anchor = CGPoint.zero
    var dragging = false
    var pressed = false
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.interpolationQuality = .none
        if mirrored {
            ctx.translateBy(x:bounds.width,y:0)
            ctx.scaleBy(x:-1,y:1)
        }
        ctx.draw(picture.image(),in:bounds)
    }
    func covers(_ point: CGPoint) -> Bool {
        guard bounds.contains(point) else { return false }
        let col = Int(point.x*48/bounds.width)
        let x = mirrored ? 47-col : col
        let y = 37-Int(point.y*38/bounds.height)
        for j in max(0,y-1)...min(37,y+1) {
            for i in max(0,x-1)...min(47,x+1) where picture.data[j*48+i] != 0 { return true }
        }
        return false
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with:event); return }
        press = NSEvent.mouseLocation
        anchor = window?.frame.origin ?? .zero
        pressed = true
    }
    override func mouseDragged(with event: NSEvent) {
        guard pressed else { return }
        let cursor = NSEvent.mouseLocation
        let dx = cursor.x-press.x, dy = cursor.y-press.y
        guard dragging || hypot(dx,dy)>3 else { return }
        dragging = true
        owner?.drag(to:CGPoint(x:anchor.x+dx,y:anchor.y+dy),cursor:cursor)
    }
    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        owner?.action(dragging ? .sit : .love)
        dragging = false
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let owner else { return }
        NSMenu.popUpContextMenu(owner.menu(),with:event,for:self)
    }
}

final class PetPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class Pet: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let panel = PetPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private let view = PetView()
    private var status: NSStatusItem!
    private var life = Life()
    private var activity = KeyActivity()
    private var typing = !UserDefaults.standard.bool(forKey:"typingDisabled")
    private var scale: CGFloat = 3
    private var area = CGRect.zero
    private var roaming = Roaming(areas:[],size:.zero)
    private var y: CGFloat = 0
    private var hidden = false
    private var timer: Timer?
    private let prefs = UserDefaults.standard
    private var style = Style()
    private var progress = Progress(minutes:UserDefaults.standard.integer(forKey:"minutes"))
    private let bubble = Bubble()
    private let sensors = Sensors()
    private var rhythm = TypingRhythm()
    private var codex = CodexEvents()
    private var ledge: Ledge?
    private var flight: Flight?
    private var clock = 0, worked = 0, silence = 0, speechEnd = 0, fxEnd = 0
    private var walkingWindows = UserDefaults.standard.bool(forKey:"windowWalk")
    private var talking = !UserDefaults.standard.bool(forKey:"quiet")
    private var watching = !UserDefaults.standard.bool(forKey:"skipCodex")
    private var keys = UserDefaults.standard.bool(forKey:"specialKeys")
    private var wasBusy = false
    private var nextJump = 200
    private var lastError = -1000
    private var night: Bool { let h = Calendar.current.component(.hour,from:Date()); return h < 6 || h >= 23 }
    private func say(_ text:String) {
        guard talking && !hidden else { return }
        bubble.say(text,near:panel.frame,area:area)
        speechEnd = clock + 44
    }
    private func performFX(_ effect:Effect,_ text:String? = nil) {
        guard !life.asleep && !view.pressed else { return }
        style.effect = effect
        style.age = 0
        fxEnd = clock + (effect == .enter ? 10 : 42)
        if effect == .enter { life.start(.coding,for:11) }
        else {
            life.start(effect == .chute ? .carry : .sit,for:43)
        }
        if effect != .enter || clock >= speechEnd { say(text ?? effect.line) }
    }
    private func followWindows() {
        guard walkingWindows, !life.pinned, !life.asleep, flight == nil, !view.pressed else { return }
        let edges = Ledge.windows(area:area,scale:scale)
        if let old = ledge {
            if let current = edges.first(where: { $0.id == old.id }) {
                life.x += current.x.lowerBound-old.x.lowerBound
                ledge = current
                y = current.y
                place()
            } else { descend(); return }
        }
        guard !roaming.travelling, clock >= nextJump, life.pose == .walk || life.pose == .sit, style.effect == nil else { return }
        nextJump = clock + Int.random(in:450...800)
        if ledge != nil && roaming.areas.count > 1 { descend(); return }
        if let target = edges.filter({ $0.id != ledge?.id }).randomElement() {
            flight = Flight(from:panel.frame.origin,to:CGPoint(x:CGFloat.random(in:target.x),y:target.y),target:target.id)
            ledge = target
            life.start(.sit,for:30)
            bubble.orderOut(nil)
        } else if ledge != nil { descend() }
    }
    private func descend() {
        ledge = nil
        flight = Flight(from:panel.frame.origin,to:CGPoint(x:life.x,y:area.minY+3),target:nil)
        performFX(.chute)
    }
    private func fly() {
        guard var f = flight else { return }
        f.tick += 1
        flight = f
        life.x = f.point.x
        y = f.point.y
        if f.tick == f.duration {
            flight = nil
            style.effect = nil
            life.react(.sit)
            nextJump = clock+450
        }
        place()
        paint()
    }
    private func sense() {
        style.night = night
        if let fx = sensors.sample(), style.effect == nil, life.pose != .eat { performFX(fx) }
        if watching {
            for event in codex.poll() {
                switch event {
                case .start: if !life.asleep { say("Codex за работой…") }
                case .done: if clock-lastError > 60 { performFX(.ok,"Codex завершил задачу ✓") }
                case .failed: lastError = clock; performFX(.fail,"ERROR · сборка упала")
                case .stop: if !life.asleep { say("Задача остановлена") }
                }
            }
        }
        wasBusy = watching && !codex.active.isEmpty
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.mouseMoved)
        if !life.asleep && (wasBusy || (idle > 0 && idle < 60) || silence < 60) {
            worked += 1
            if worked == 60 {
                worked = 0
                let before = progress.level
                progress.minutes += 1
                prefs.set(progress.minutes,forKey:"minutes")
                style.level = progress.level
                if before != style.level { performFX(.ok,"Повышение! "+progress.title) }
            }
        }
        if !life.asleep && !wasBusy && silence > 180 && (life.pose == .sit || life.pose == .walk) && style.effect == nil {
            if clock%450 == 1 { performFX([Effect.rack,.coffee,.yawn].randomElement()!) }
            else if clock%675 == 1 {
                var lines = ["А на проде проверял?","Сделай бэкап, брат…","У меня локально работает","Опять NAT?","А SIP ALG выключил?","Богдан, может кофе?","Заебоньчик!"]
                if Calendar.current.component(.weekday,from:Date()) == 6 { lines.append("Пятница. Не деплой.") }
                if style.night { lines.append("Ночной деплой?") }
                say(lines.randomElement()!)
            }
        }
    }
    private func behaviour(_ mouse:CGPoint,over:Bool) {
        if clock%15 == 1 { sense() }
        if clock%15 == 0 { followWindows() }
        if flight != nil { return }
        let dx = mouse.x - view.bounds.midX
        style.look = abs(dx)<9 ? 0 : (dx < 0 ? -1 : 1)*(life.facing < 0 ? -1:1)
        if over && life.pose == .walk { life.start(.sit,for:45) }
        if over && life.pose == .sit && style.effect == nil && clock%45 == 0 && !life.asleep { performFX(.chase) }
        silence += 1
        var key = false
        if typing {
            let count = CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
            let age = CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown)
            key = activity.sample(count:count,age:age)
            let enter = keys && (CGEventSource.keyState(.combinedSessionState,key:36) || CGEventSource.keyState(.combinedSessionState,key:76))
            let del = keys && CGEventSource.keyState(.combinedSessionState,key:51)
            if let fx = rhythm.update(clock,key:key,enter:enter,delete:del) {
                performFX(fx,fx == .fail ? "Ой, всё стираем?" : "Enter!")
            }
            if key { silence = 0 }
            style.fast = rhythm.strokes.count >= 6
        }
        if key && [.coffee,.rack,.dance,.chase,.yawn].contains(style.effect) { style.effect = nil }
        if (key || wasBusy) && (style.effect == nil || style.effect == .enter) { life.typeKey() }
    }
    private func options(_ menu:NSMenu) {
        func submenu(_ title:String) -> NSMenu {
            let sub = NSMenu()
            menu.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = sub
            return sub
        }
        let friends = submenu("Выбрать питомца")
        for (i,f) in Friend.allCases.enumerated() {
            let item = friends.addItem(withTitle:f.rawValue,action:#selector(choose(_:)),keyEquivalent:"")
            item.tag = i; item.target = self
            item.state = f == style.friend ? .on : .off
            let icon = NSImage(cgImage:Cat.frame(.sit,tick:4,style:Style(friend:f)).image(),size:NSSize(width:38,height:30))
            item.image = icon
        }
        let demo = submenu("Показать реакцию")
        for (i,fx) in Effect.allCases.enumerated() {
            let item = demo.addItem(withTitle:fx.rawValue,action:#selector(demo(_:)),keyEquivalent:"")
            item.target = self; item.tag = i
        }
        let settings = submenu("Поведение")
        for (i,option) in [("Реплики",talking),("События Codex",watching),("Гулять по окнам",walkingWindows),("Реакции на Enter и Backspace",keys)].enumerated() {
            let item = settings.addItem(withTitle:option.0,action:#selector(setting(_:)),keyEquivalent:"")
            item.target = self; item.tag = i; item.state = option.1 ? .on : .off
        }
    }
    @objc func choose(_ item:NSMenuItem) {
        style.friend = Friend.allCases[item.tag]
        prefs.set(style.friend.rawValue,forKey:"friend")
        action(.love)
        say("Привет! Я "+style.friend.name)
    }
    @objc func demo(_ item:NSMenuItem) {
        life.asleep = false
        let fx = Effect.allCases[item.tag]
        performFX(fx)
        if fx == .jump || fx == .chute {
            let start = panel.frame.origin
            flight = Flight(from:fx == .jump ? start:CGPoint(x:start.x,y:min(area.maxY-38*scale,start.y+200)),to:start,target:fx == .jump ? 0:nil)
        }
        paint()
    }
    @objc func setting(_ item:NSMenuItem) {
        switch item.tag {
        case 0: talking.toggle(); prefs.set(!talking,forKey:"quiet"); bubble.orderOut(nil)
        case 1:
            watching.toggle(); prefs.set(!watching,forKey:"skipCodex")
            codex = CodexEvents(); wasBusy = false
        case 2:
            walkingWindows.toggle(); prefs.set(walkingWindows,forKey:"windowWalk")
            if !walkingWindows { home() }
            else { life.pinned = false; nextJump = clock; action(.sit) }
        default: keys.toggle(); prefs.set(keys,forKey:"specialKeys")
        }
    }
    private var bounds: ClosedRange<CGFloat> { if flight == nil, let ledge { return ledge.x }; return area.minX...max(area.minX,area.maxX-48*scale) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        style.friend = Friend(rawValue:prefs.string(forKey:"friend") ?? "") ?? .cat
        style.level = progress.level
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"DeskPet")
        status.button?.toolTip = "DeskPet"
        let list = NSMenu()
        list.delegate = self
        status.menu = list
        view.owner = self
        panel.contentView = view
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.ignoresCycle,.stationary]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        scale = [2,3,4,5].contains(UserDefaults.standard.integer(forKey:"scale")) ? CGFloat(UserDefaults.standard.integer(forKey:"scale")) : 3
        home()
        action(.love)
        say("На связи "+style.friend.name+"!")
        NotificationCenter.default.addObserver(self,selector:#selector(screensChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(screensChanged),name:NSWorkspace.didWakeNotification,object:nil)
        run()
    }
    private func run() {
        timer?.invalidate()
        activity = KeyActivity()
        guard !hidden else { return }
        timer = Timer.scheduledTimer(withTimeInterval:1.0/15,repeats:true) { [weak self] _ in self?.step() }
    }
    private func updateAreas() {
        roaming = Roaming(areas:NSScreen.screens.map(\.visibleFrame),size:CGSize(width:48*scale,height:38*scale))
        ledge = nil
        flight = nil
        style.effect = nil
        bubble.orderOut(nil)
        nextJump = clock+200
        if life.pose == .carry { life.react(.sit) }
    }
    @objc private func screensChanged() {
        updateAreas()
        guard let i = roaming.nearest(panel.frame.origin) else { panel.orderOut(nil); return }
        area = roaming.areas[i]
        place()
        if !hidden { panel.orderFrontRegardless() }
    }
    @objc func home() {
        updateAreas()
        guard let first = roaming.areas.first else { panel.orderOut(nil); return }
        land(on:roaming.areas.first(where:{ $0.contains(NSEvent.mouseLocation) }) ?? first)
    }
    @objc func nextScreen() {
        updateAreas()
        guard let i = roaming.nearest(panel.frame.origin) else { return }
        land(on:roaming.areas[(i+1)%roaming.areas.count])
    }
    private func land(on screen:CGRect) {
        area = screen
        life.x = area.minX+area.width*0.72-24*scale
        y = area.minY+3
        life.facing = -1
        place()
        if !hidden { panel.orderFrontRegardless() }
    }
    private func walk() {
        let from = CGPoint(x:life.x,y:y)
        let dest = roaming.advance(from:from,speed:3*scale)
        if let i = roaming.nearest(dest) { area = roaming.areas[i] }
        if dest.x != from.x { life.facing = dest.x > from.x ? 1 : -1 }
        life.x = dest.x
        y = dest.y
        if !roaming.travelling { life.start(.sit,for:40) }
        place(crossing:true)
    }
    private func place(crossing:Bool = false) {
        if !crossing {
            life.x = min(bounds.upperBound,max(bounds.lowerBound,life.x))
            y = max(area.minY,min(area.maxY-38*scale,y))
        }
        let frame = CGRect(x:life.x.rounded(),y:y.rounded(),width:48*scale,height:38*scale)
        if panel.frame != frame { panel.setFrame(frame,display:false) }
        view.frame = CGRect(origin:.zero,size:frame.size)
    }
    func drag(to origin: CGPoint,cursor: CGPoint) {
        roaming.reset()
        if let screen = roaming.areas.first(where:{ $0.contains(cursor) }) { area = screen }
        flight = nil; ledge = nil; style.effect = nil; bubble.orderOut(nil); nextJump = clock+450
        life.start(.carry,for:1)
        life.x = origin.x
        y = origin.y
        place()
        paint()
    }
    func action(_ pose: Pose) {
        style.effect = nil; flight = nil
        life.react(pose)
        paint()
    }
    private func paint() {
        let frame = Cat.frame(life.pose,tick:life.tick,style:style)
        if frame.data != view.picture.data || view.mirrored != (life.facing < 0) {
            view.mirrored = life.facing < 0
            view.picture = frame
            view.needsDisplay = true
        }
    }
    private func step() {
        let mouse = panel.convertPoint(fromScreen:NSEvent.mouseLocation)
        let over = view.covers(mouse)
        let ignore = !over && !view.pressed
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
        clock += 1
        if clock == speechEnd { bubble.orderOut(nil) }
        if view.pressed { return }
        if flight != nil { fly(); return }
        if style.effect != nil {
            style.age += 1
            if clock >= fxEnd { style.effect = nil }
        }
        behaviour(mouse,over:over)
        if flight != nil { fly(); return }
        let was = life.x
        life.advance(bounds:bounds,scale:scale,roaming:ledge == nil)
        if life.pose == .walk && ledge == nil && !life.pinned && flight == nil { walk() }
        else if life.x != was { place() }
        if style.effect == .yawn && style.age == 40 { life.start(.nap,for:150) }
        paint()
    }
    func menu() -> NSMenu {
        let result = NSMenu()
        menuNeedsUpdate(result)
        return result
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        func add(_ title:String,_ action:Selector) {
            menu.addItem(withTitle:title,action:action,keyEquivalent:"").target = self
        }
        menu.addItem(withTitle:style.friend.name+" · "+progress.summary,action:nil,keyEquivalent:"")
        if hidden { add("Показать питомца",#selector(toggle)) }
        else {
            options(menu)
            menu.addItem(.separator())
            add("Погладить",#selector(pet))
            add("Печатать со мной",#selector(toggleTyping))
            menu.items.last?.state = typing ? .on : .off
            add(style.friend.food,#selector(feed))
            add(life.pose == .nap ? "Разбудить" : "Уложить спать",#selector(rest))
            add(life.pinned ? "Разрешить гулять" : "Оставить на месте",#selector(pin))
            menu.addItem(.separator())
            let sizes = NSMenu()
            for n in 2...5 {
                let item = sizes.addItem(withTitle:["Маленький","Обычный","Большой","Огромный"][n-2],action:#selector(resize(_:)),keyEquivalent:"")
                item.tag = n
                item.target = self
                item.state = Int(scale) == n ? .on : .off
            }
            menu.addItem(withTitle:"Размер",action:nil,keyEquivalent:"").submenu = sizes
            if roaming.areas.count > 1 { add("На следующий экран",#selector(nextScreen)) }
            add("Вернуть к Dock",#selector(home))
            add("Скрыть питомца",#selector(toggle))
        }
        menu.addItem(.separator())
        add("Завершить DeskPet",#selector(quit))
    }
    @objc func toggleTyping() {
        typing.toggle()
        UserDefaults.standard.set(!typing,forKey:"typingDisabled")
        activity = KeyActivity()
        if life.pose == .coding || life.pose == .thinking { action(.sit) }
    }
    @objc func pet() { action(.love) }
    @objc func feed() { action(.eat) }
    @objc func rest() {
        flight = nil; style.effect = nil
        if life.pose == .nap { action(.sit) }
        else { life.asleep = true; life.start(.nap,for:1200); paint() }
    }
    @objc func pin() { life.pinned.toggle(); if life.pinned { ledge = nil; roaming.reset(); place() }; action(.sit) }
    @objc func resize(_ item:NSMenuItem) {
        life.x += 24*(scale-CGFloat(item.tag))
        scale = CGFloat(item.tag)
        UserDefaults.standard.set(item.tag,forKey:"scale")
        screensChanged()
        view.needsDisplay = true
    }
    @objc func toggle() {
        hidden.toggle()
        if hidden { bubble.orderOut(nil); panel.orderOut(nil); codex = CodexEvents(); wasBusy = false } else { panel.orderFrontRegardless() }
        run()
    }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let pet = Pet()
app.setActivationPolicy(.accessory)
app.delegate = pet
app.run()

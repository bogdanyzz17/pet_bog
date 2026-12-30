import Foundation

enum Friend: String, CaseIterable {
    case cat = "Рыжик · кот"
    case corgi = "Байт · корги"
    case mouse = "Пиксель · мышонок"
    case bunny = "Баг · кролик"
    case frog = "Кэш · лягушонок"
    case raccoon = "Сокет · енот"
    var name: String { String(rawValue.prefix { $0 != " " }) }
    var colors: [UInt32] {
        switch self {
        case .cat: return [0xff9b43ff,0xd65b2bff,0xfff0ccff]
        case .corgi: return [0xe98939ff,0xb64d2aff,0xfff8e9ff]
        case .mouse: return [0xb2b0daff,0x73709bff,0xf6eaffff]
        case .bunny: return [0xfff7faff,0xe3b3d2ff,0xffebefff]
        case .frog: return [0x93d952ff,0x42ae6fff,0xeaf796ff]
        case .raccoon: return [0x9ca6baff,0x4e516bff,0xe8f2faff]
        }
    }
    var food: String {
        switch self {
        case .cat,.raccoon: return "Дать рыбку"
        case .corgi: return "Дать косточку"
        case .mouse: return "Дать сыра"
        case .bunny: return "Дать морковку"
        case .frog: return "Угостить мухой"
        }
    }
    var snack: [String] {
        switch self {
        case .cat,.raccoon: return ["..#####..#",".#titt###t","#t#tttttt#",".#dddd###d","..#####..#"]
        case .corgi: return [".##....##.","#ii####ii#",".#iiiiii#.","#ii####ii#",".##....##."]
        case .mouse: return ["....###...",".###yyy#..","#yysyyyy#.","#yyyyssy#.","#########."]
        case .bunny: return [".....##kk#","...##rr#k.",".##ryrr#k.","#rrrr##...","#####....."]
        case .frog: return ["..ii..ii..","..it##ti..","...#gg#...","...#nn#...","..#....#.."]
        }
    }
}

enum Effect: String, CaseIterable {
    case ok = "Готово", fail = "Ошибка", enter = "Enter", dance = "Музыка", coffee = "Кофе", heat = "Перегрев"
    case low = "Зарядка", plug = "Питание", cable = "Нет сети", rack = "Серверная", jump = "Прыжок", chute = "Парашют", chase = "Лови курсор", yawn = "Сон"
    var line: String {
        switch self {
        case .ok: return "Заебоньчик! ✓"
        case .fail: return "ERROR! Где бэкап?"
        case .enter: return "Поехали!"
        case .dance: return "Качает!"
        case .coffee: return "Богдан, может кофе?"
        case .heat: return "CPU за 80%!"
        case .low: return "Ищу зарядку…"
        case .plug: return "Есть питание!"
        case .cable: return "Где сеть?"
        case .rack: return "Опять NAT?"
        case .jump: return "Оп!"
        case .chute: return "Держусь!"
        case .chase: return "Поймаю!"
        case .yawn: return "Пять минуточек…"
        }
    }
}

struct Style {
    var friend = Friend.cat
    var effect: Effect?
    var age = 0
    var level = 0
    var look = 0
    var night = false
    var fast = false
}

extension Pixels {
    mutating func ears(_ friend:Friend,_ x:Int,_ y:Int) {
        switch friend {
        case .cat: break
        case .corgi:
            stamp(x-1,y-4,[".##...............##..","#oo#.............#oo#.","#opo#...........#opo#.","#oppo#.........#oppo#.","#opppo#.......#opppo#.",".#opoo#.......#oopo#..","..#ooo.........ooo#..."])
        case .bunny:
            for i in [3,12] { stamp(x+i,max(1,y-8),[".###.","#ooo#","#opo#","#opo#","#opo#","#opo#","#opo#","#opo#","#ooo#",".ooo."]) }
        case .mouse,.raccoon:
            for i in [2,17] {
                let r = friend == .mouse ? 5 : 4
                oval(x+i,y+1,r,r,"#")
                oval(x+i,y+1,r-1,r-1,"o")
                oval(x+i,y+1,r-2,r-2,friend == .mouse ? "p":"s")
            }
        case .frog:
            for i in [5,14] {
                oval(x+i,y+2,4,4,"#")
                oval(x+i,y+2,3,3,"o")
                stamp(x+i-1,y,["www","w##","wi#","w##"])
            }
        }
    }
    mutating func decorate(_ style:Style) {
        let t = style.age
        guard let fx = style.effect else { return }
        let bob = (t/4)%2
        switch fx {
        case .ok: stamp(35,3+bob,[".......kk","......kk.",".....kk..","kk..kk...",".kkkk....","..kk....."])
        case .fail:
            stamp(34,3,["rr....rr",".rr..rr.","..rrrr..","...rr...","..rrrr..",".rr..rr.","rr....rr"])
            for x in [14,33] { stamp(x,16+bob,[".###.","#www#","#wsw#","#ooo#",".###."]) }
        case .dance:
            for x in [6,38] { stamp(x,5+(t/3+x)%4,["..bbbb","..b..b","..b..b","bbb..b","bb.bbb","...bb."]) }
        case .coffee:
            let y = 24+bob
            stamp(34,y,["#######..","#iiiii###","#iirri#i#","#iiiri###","#wwwww#..",".#####..."])
            stamp(36+bob,y-5,["i.i",".i.i","i.i"])
        case .heat:
            box(38,28,2,7,"g"); box(35,34,8,2,"n")
            oval(39,26,6,6,"n"); oval(39,26,5,5,"g")
            for n in 0..<4 {
                let a = Double(t)*0.45+Double(n)*Double.pi/2
                oval(39+Int(3*cos(a)),26+Int(3*sin(a)),1,1,"t")
            }
        case .low,.cable:
            for i in 0...13 { box(31+i,32+Int(sin(Double(i+t)/3)*2),1,2,"n") }
            stamp(39,24+bob,fx == .low ? [".i.i.","#www#","#wyw#",".###.","..#..","..#.."] : [".ggg.","#yyy#","#bbb#","#ddd#",".###.","..#.."])
        case .plug: stamp(36,5+bob,["...yy.","..yy..",".yy...","yyyyyy","...yy.","..yy..",".yy..."])
        case .rack:
            for i in 0...3 {
                stamp(34,16+i*5,["############","#gggggggggg#","#nnnnnnnnnn#","#nnnnnnnnnn#","############"])
                box(36,18+i*5,4,1,"g"); dot(43,18+i*5,(t/3+i)%3 == 0 ? "y":"k")
            }
        case .chute:
            for i in 0...12 { dot(9+i,6+i,"i"); dot(39-i,6+i,"i") }
            for i in 0...6 { let w = 5+min(11,i*2); box(24-w,i,w*2,1,"r"); box(22-i/2,i,4+i,1,"w") }
        case .enter: stamp(33,6+bob,["##########","#vvvvvvvi#","#vvivvviv#","#viiiiiiv#","#vvivvvvv#","##########"])
        case .chase: stamp(34+bob,20-bob,[".###.","#wpw#","#wpw#","#www#","#ooo#",".###."])
        case .yawn: oval(26,22,2,2,"#"); box(25,23,3,1,"p")
        case .jump: break
        }
    }
}

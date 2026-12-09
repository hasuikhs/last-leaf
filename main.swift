// LastLeaf — 황토색 토분에 잎 세 장, 화면 아래에 사는 데스크톱 펫
// 시키지 않으면 가만히 있고, 회의·집중·휴식 때만 알려 준다. 물을 잘 주면 자라고, 오래 두면 시든다.
import AppKit
import SwiftUI
import QuartzCore
import EventKit
import Carbon.HIToolbox
import IOKit.ps
import ServiceManagement

// MARK: - 설정

enum Config {
    static let windowSize = CGSize(width: 280, height: 320)   // 위쪽은 여러 줄 말풍선 자리
    static let groundInView: CGFloat = 12          // 창 안에서 발이 닿는 높이
    static let bodySize = CGSize(width: 74, height: 58)  // 토분(테두리 포함)
    static let plantHeight: CGFloat = 120                // 줄기 끝 근처까지의 높이
    static let eyeY: CGFloat = 26                         // 토분 위 눈 높이
    static let gravity: CGFloat = 1900
    static let hungerPerSecond: CGFloat = 0.75 / (20 * 3600) // 목마름: 새싹은 물 주고 약 20시간 뒤 목마르다 (하루 한 번)
    static let lookRadius: CGFloat = 220            // 이 거리 안으로 마우스가 오면 쳐다봄
    static let focusUnit: TimeInterval = 25 * 60    // 집중 이만큼마다 햇빛 하나 (집중 길이는 look.focusMinutes)
    static let stretchAfter: TimeInterval = 60 * 60 // 이만큼 계속 쓰면 스트레칭 알림
    static let breakIdle: TimeInterval = 5 * 60     // 입력이 이만큼 없으면 쉰 것으로 본다
    static let waterBreakIdle: TimeInterval = 20 * 60   // 이만큼 자리를 비우면 물 마시기 알림을 처음부터 다시 센다
    static let neglectPerLeaf: TimeInterval = 6 * 3600  // 목마름이 꽉 찬 채 켜져 있으면 이 시간마다 잎이 진다
    static let offWorkDefault = 17 * 60             // 퇴근 시각 기본값 (분, 17:00). 메뉴에서 바꾼다
    static let reviveDuration: CGFloat = 2.8        // 마지막 잎새가 되살아나는 연출 길이
    static let nightStart = 22, nightEnd = 7        // 밤에는 알아서 존다
    static let napAfterIdle: TimeInterval = 120     // 밤에 이만큼 아무도 안 건드리면 존다
    static let sunDuration: CGFloat = 4             // 집중을 마치고 햇빛 쬐는 연출 길이

    static let potColor = NSColor(calibratedRed: 0.80, green: 0.58, blue: 0.32, alpha: 1)   // 황토색 토분
    static let rimColor = NSColor(calibratedRed: 0.86, green: 0.64, blue: 0.37, alpha: 1)
    static let potLine = NSColor(calibratedRed: 0.45, green: 0.28, blue: 0.13, alpha: 1)
    static let soilColor = NSColor(calibratedRed: 0.33, green: 0.22, blue: 0.14, alpha: 1)
    static let stemColor = NSColor(calibratedRed: 0.40, green: 0.62, blue: 0.28, alpha: 1)
    static let leafColor = NSColor(calibratedRed: 0.45, green: 0.72, blue: 0.34, alpha: 1)
    static let dryLeafColor = NSColor(calibratedRed: 0.74, green: 0.66, blue: 0.30, alpha: 1)
    static let witheredColor = NSColor(calibratedRed: 0.56, green: 0.38, blue: 0.20, alpha: 1)   // 바싹 마른 갈색
    static let drySoilColor = NSColor(calibratedRed: 0.58, green: 0.45, blue: 0.32, alpha: 1)
    static let leafLine = NSColor(calibratedRed: 0.22, green: 0.40, blue: 0.18, alpha: 1)
    static let canColor = NSColor(calibratedRed: 0.55, green: 0.70, blue: 0.84, alpha: 1)
    static let lineColor = NSColor(calibratedRed: 0.47, green: 0.30, blue: 0.16, alpha: 1)
    static let cheekColor = NSColor(calibratedRed: 1.0, green: 0.52, blue: 0.58, alpha: 0.55)
    static let alertColor = NSColor(calibratedRed: 0.93, green: 0.45, blue: 0.18, alpha: 1)  // 회의 말풍선 테두리
    static let heartColor = NSColor(calibratedRed: 1.0, green: 0.38, blue: 0.52, alpha: 1)
    static let autumnColor = NSColor(calibratedRed: 0.93, green: 0.45, blue: 0.16, alpha: 1)    // 가을 단풍
}

enum Lines {
    static let pet = ["안녕!", "헤헤", "간지러워~", "잎사귀는 살살~", "좋아요♥", "광합성 중…", "햇빛 좋다"]
    static let hungry = ["목말라요…", "물… 물 주세요…", "잎이 처져요…"]
    static let fed = ["시원하다!", "살 것 같아~", "쑥쑥 자랄게!"]
    static let wake = ["잘 잤다~", "으음… 깼어", "하암~"]
    static let grabbed = ["으앗!", "흙 쏟아져요!", "높다!"]
    static let landed = ["휴…", "착지 성공!", "어질어질"]
    static let birthday = ["🎂 생일 축하해요!", "🎉 오늘의 주인공!", "🎁 선물은… 저예요!", "🥳 태어나 줘서 고마워요"]
    static let payday = ["💰 월급 들어왔어요!", "🪙 오늘은 부자예요!", "🍗 퇴근하고 맛있는 거 먹어요!", "💸 스쳐 지나가기 전에 맛있는 거!"]
}

enum PetState { case idle, walking, sleeping, airborne, dragging, drinking, happy }

/// 가만히 있다가 가끔 하는 혼자 놀기 (자리는 옮기지 않는다)
enum Antic: CaseIterable {
    case yawn, stretch, hum, doze
    var length: CGFloat {
        switch self { case .yawn: return 2.4; case .stretch: return 2.6; case .hum: return 4.5; case .doze: return 5 }
    }
}

// MARK: - 꾸미기 (소품)

enum Prop: String, CaseIterable {
    case ribbon, nameTag, tinyHat, butterfly, crown

    var title: String {
        switch self {
        case .ribbon: return "🎀 리본"
        case .nameTag: return "🪧 이름표"
        case .tinyHat: return "🎩 꼬마 모자"
        case .butterfly: return "🦋 나비 친구"
        case .crown: return "👑 왕관"
        }
    }
    /// 연속으로 물 준 날이 이만큼 되면 열린다 (nil 이면 처음부터 쓸 수 있다)
    var unlockStreak: Int? {
        switch self {
        case .tinyHat: return 7
        case .butterfly: return 14
        case .crown: return 30
        default: return nil
        }
    }
    /// 머리(토분 테두리)에 쓰는 것은 하나만
    var isHeadwear: Bool { self == .tinyHat || self == .crown }
}

/// 꾸미기 설정 (재시작해도 이어진다)
struct Look: Codable {
    var equipped: Set<String> = []
    var bestStreak = 0              // 지금까지 가장 길게 이어 간 연속 물 주기
    var birthday: String?           // "MM-dd"
    var payday: Int?                // 월급날 (1~31, 0이면 말일). 주말이면 앞 금요일로 당긴다
    var city: String?
    var lat: Double?
    var lon: Double?
    var decorOn = true              // 계절·시간·날씨·기념일 모습
    var skyOn = true                // 그중 날씨·배경 그림 (비·눈·꽃잎·반짝임, 별·노을·구름, 날씨에 따른 몸짓·표정).
                                    // 꺼도 날씨 알림과 비로 물 주기는 그대로, 계절·기념일 꾸밈도 그대로
    var anticsOn = true             // 가끔 혼자 놀기
    var autoHideOn = true           // 화면 공유·미러링·전체화면이면 숨기
    var loginSetUp = false          // 처음 켰을 때 로그인 시 켜기를 정했는지 (DMG 로 깐 경우 한 번 켜 준다)
    var slackOn = true              // 슬랙 새 메시지 표시
    var workOn = true               // 출근 모드: 스트레칭·물·시각·회의·퇴근·야근·슬랙을 한 번에 켜고 끈다
    var chimeEvery = 30             // 시각 알림 간격(분): 10, 15, 30, 60
    var waterEvery = 60             // 물 마시기 알림 간격(분): 60, 90, 120
    var focusMinutes = 25           // 집중 길이(분): 25, 50, 75
    var greetedDay: String?         // 기념일 인사를 한 날
    var vacationStart: String?      // 휴가 첫날 "yyyy-MM-dd"
    var vacationEnd: String?        // 휴가 마지막 날 "yyyy-MM-dd"
    var vacationNote: String?       // 휴가 인사를 한 기록 ("bye:끝날", "back:끝날")
    var offWork = Config.offWorkDefault   // 퇴근 시각 (자정부터 분)
    var weekendOff = true           // 토·일은 쉬는 날 (휴가처럼)
    var opacity: Double = 1         // 잎새 창 불투명도 (0.3 ~ 1)
    var dodgeOn = false             // 마우스가 다가오면 흐려지고 클릭을 뒤 창으로 넘긴다 (⌥ 누르면 만질 수 있다)
    var size: Double = 1            // 크기 배율
    var home: Home = .floor         // 사는 곳
    var screenID: UInt32?           // 지내는 모니터 (다시 연결되면 그리로 돌아간다)
    var screenFrac: Double?         // 그 모니터에서의 가로 자리 (0 ~ 1)
    var meetingLead = 5             // 회의 몇 분 전에 알릴지 (meetingLeadChoices 중 하나)
    var calendarsOff: Set<String> = []   // 회의 알림에서 뺀 캘린더 (calendarIdentifier). 새 캘린더는 기본으로 켜진다

    static let meetingLeadChoices = [1, 3, 5, 10, 15]
    static func clampLead(_ v: Int) -> Int { meetingLeadChoices.contains(v) ? v : 5 }
    static let opacitySteps: [Double] = [1, 0.85, 0.7, 0.55, 0.4]
    static func clampOpacity(_ v: Double) -> Double { min(1, max(0.3, v)) }
    static let sizeSteps: [(label: String, value: Double)] = [("작게", 0.75), ("보통", 1), ("크게", 1.25)]
    static func clampSize(_ v: Double) -> Double { min(1.5, max(0.6, v)) }
    static func sizeLabel(_ v: Double) -> String {
        sizeSteps.first { abs($0.value - v) < 0.01 }?.label ?? "\(Int((v * 100).rounded()))%"
    }

    /// 잎새가 서 있는 곳
    enum Home: String, Codable, CaseIterable {
        case floor, shelf
        var label: String { self == .floor ? "화면 아래 바닥" : "화면 위 선반 (오른쪽 위)" }
    }

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        equipped = try c.decodeIfPresent(Set<String>.self, forKey: .equipped) ?? []
        bestStreak = try c.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        birthday = try c.decodeIfPresent(String.self, forKey: .birthday)
        payday = (try? c.decodeIfPresent(Int.self, forKey: .payday)).flatMap { $0 }.flatMap { (0...31).contains($0) ? $0 : nil }
        city = try c.decodeIfPresent(String.self, forKey: .city)
        lat = try c.decodeIfPresent(Double.self, forKey: .lat)
        lon = try c.decodeIfPresent(Double.self, forKey: .lon)
        decorOn = try c.decodeIfPresent(Bool.self, forKey: .decorOn) ?? true
        skyOn = try c.decodeIfPresent(Bool.self, forKey: .skyOn) ?? true
        anticsOn = try c.decodeIfPresent(Bool.self, forKey: .anticsOn) ?? true
        autoHideOn = try c.decodeIfPresent(Bool.self, forKey: .autoHideOn) ?? true
        loginSetUp = (try? c.decodeIfPresent(Bool.self, forKey: .loginSetUp)).flatMap { $0 } ?? false
        slackOn = try c.decodeIfPresent(Bool.self, forKey: .slackOn) ?? true
        workOn = try c.decodeIfPresent(Bool.self, forKey: .workOn) ?? true
        chimeEvery = try c.decodeIfPresent(Int.self, forKey: .chimeEvery) ?? 30
        waterEvery = try c.decodeIfPresent(Int.self, forKey: .waterEvery) ?? 60
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? 25
        greetedDay = try c.decodeIfPresent(String.self, forKey: .greetedDay)
        vacationStart = try c.decodeIfPresent(String.self, forKey: .vacationStart)
        vacationEnd = try c.decodeIfPresent(String.self, forKey: .vacationEnd)
        vacationNote = try c.decodeIfPresent(String.self, forKey: .vacationNote)
        weekendOff = try c.decodeIfPresent(Bool.self, forKey: .weekendOff) ?? true
        opacity = Look.clampOpacity(try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1)
        dodgeOn = try c.decodeIfPresent(Bool.self, forKey: .dodgeOn) ?? false
        size = Look.clampSize(try c.decodeIfPresent(Double.self, forKey: .size) ?? 1)
        home = (try? c.decodeIfPresent(String.self, forKey: .home)).flatMap { $0.flatMap(Home.init(rawValue:)) } ?? .floor
        screenID = try? c.decodeIfPresent(UInt32.self, forKey: .screenID)
        screenFrac = (try? c.decodeIfPresent(Double.self, forKey: .screenFrac)).flatMap { $0.map { min(1, max(0, $0)) } }
        meetingLead = Look.clampLead((try? c.decodeIfPresent(Int.self, forKey: .meetingLead)).flatMap { $0 } ?? 5)
        calendarsOff = (try? c.decodeIfPresent(Set<String>.self, forKey: .calendarsOff)).flatMap { $0 } ?? []
        offWork = try c.decodeIfPresent(Int.self, forKey: .offWork).flatMap { (0..<1440).contains($0) ? $0 : nil } ?? Config.offWorkDefault
    }

    // MARK: 월급날

    /// 그달의 월급 받는 날: 정한 날(그달에 없으면 말일)이 주말이면 앞 금요일로 당긴다
    static func payDate(year: Int, month: Int, payday: Int, cal: Calendar = .current) -> Date? {
        guard let first = cal.date(from: DateComponents(year: year, month: month, day: 1)),
              let days = cal.range(of: .day, in: .month, for: first)?.count else { return nil }
        let day = payday == 0 ? days : min(payday, days)
        guard var d = cal.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        while cal.isDateInWeekend(d) { d = cal.date(byAdding: .day, value: -1, to: d) ?? d }
        return d
    }

    /// 오늘이거나 오늘 뒤로 가장 가까운 월급 받는 날 (월급날을 안 정했으면 nil).
    /// 월초 월급날은 주말이면 지난달 말 금요일로 당겨져 다음 달 것도 이미 지났을 수 있으니 다다음 달 것까지 본다
    func nextPayDate(from now: Date, cal: Calendar = .current) -> Date? {
        guard let payday else { return nil }
        let today = cal.startOfDay(for: now)
        for ahead in 0...2 {
            guard let m = cal.date(byAdding: .month, value: ahead, to: today) else { continue }
            let c = cal.dateComponents([.year, .month], from: m)
            if let d = Look.payDate(year: c.year!, month: c.month!, payday: payday, cal: cal), d >= today { return d }
        }
        return nil
    }

    /// 월급 받는 날까지 남은 날 (오늘이면 0)
    func daysToPayday(from now: Date, cal: Calendar = .current) -> Int? {
        // 두 날 모두 정오로 맞춰 센다 (자정에 서머타임이 시작되는 곳에서 그날 0시가 없어도 하루가 빠지지 않게)
        let noon = { (x: Date) in cal.date(bySettingHour: 12, minute: 0, second: 0, of: x) ?? x }
        guard let d = nextPayDate(from: now, cal: cal) else { return nil }
        return cal.dateComponents([.day], from: noon(now), to: noon(d)).day
    }

    func isPayday(_ now: Date, cal: Calendar = .current) -> Bool { daysToPayday(from: now, cal: cal) == 0 }

    // MARK: 휴가

    /// 그날("yyyy-MM-dd")이 휴가 기간 안인지. 같은 형식이라 문자열 비교로 충분하다
    func onVacation(_ day: String) -> Bool {
        guard let s = vacationStart, let e = vacationEnd else { return false }
        return s <= day && day <= e
    }

    /// 토·일인지 ("yyyy-MM-dd")
    func isWeekend(_ day: String, cal: Calendar = .current) -> Bool {
        guard let d = Pet.dayFormat.date(from: day) else { return false }
        return cal.isDateInWeekend(d)
    }

    /// 쉬는 날: 휴가이거나, 주말을 쉬기로 했을 때의 토·일
    func isRest(_ day: String) -> Bool { onVacation(day) || (weekendOff && isWeekend(day)) }

    /// 연속 물 주기에서 '어제'로 볼 날: 쉬는 날 중 물을 안 준 날은 건너뛰고 그 앞날로 간다
    func streakYesterday(today: Date, lastWater: String?, cal: Calendar = .current) -> String {
        var d = cal.date(byAdding: .day, value: -1, to: today) ?? today
        for _ in 0..<400 {
            let key = Pet.dayFormat.string(from: d)
            guard isRest(key), key != lastWater else { return key }
            d = cal.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return Pet.dayFormat.string(from: d)
    }

    /// from~to 사이에서 쉬는 날에 걸친 시간(초)
    func restSeconds(from: Date, to: Date, cal: Calendar = .current) -> TimeInterval {
        guard from < to else { return 0 }
        var total: TimeInterval = 0
        var day = cal.startOfDay(for: from)
        for _ in 0..<1000 where day < to {
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            if isRest(Pet.dayFormat.string(from: day)) {
                total += max(0, min(to, next).timeIntervalSince(max(from, day)))
            }
            day = next
        }
        return total
    }

    /// 화면에 보여 줄 휴가: 아직 끝나지 않은 것만 (끝난 휴가는 돌아와 첫 물을 줄 때까지 남아 있다)
    func activeVacation(today: String) -> (start: String, end: String)? {
        guard let s = vacationStart, let e = vacationEnd, e >= today else { return nil }
        return (s, e)
    }

    /// 휴가가 이미 끝났으면 지운다. 돌아와 첫 물을 준 뒤에 부른다: 그 전에 지우면 연속 기록이 휴가를 건너뛰지 못한다
    mutating func dropPastVacation(today: String) -> Bool {
        guard let e = vacationEnd, e < today else { return false }
        vacationStart = nil; vacationEnd = nil
        return true
    }

    func isUnlocked(_ p: Prop) -> Bool { p.unlockStreak.map { bestStreak >= $0 } ?? true }
    func has(_ p: Prop) -> Bool { equipped.contains(p.rawValue) && isUnlocked(p) }

    mutating func set(_ p: Prop, on: Bool) {
        if on {
            if p.isHeadwear { for h in Prop.allCases where h.isHeadwear { equipped.remove(h.rawValue) } }
            equipped.insert(p.rawValue)
        } else {
            equipped.remove(p.rawValue)
        }
    }

    /// 연속 기록이 늘었을 때 새로 열린 소품 (있으면 바로 씌워 준다)
    mutating func recordStreak(_ streak: Int) -> Prop? {
        let before = bestStreak
        bestStreak = max(bestStreak, streak)
        let opened = Prop.allCases.filter { p in p.unlockStreak.map { before < $0 && bestStreak >= $0 } ?? false }
        guard let gift = opened.last else { return nil }
        set(gift, on: true)
        return gift
    }

    static let key = "leaf.look"
    static func load() -> Look {
        guard let data = UserDefaults.standard.data(forKey: key),
              let look = try? JSONDecoder().decode(Look.self, from: data) else { return Look() }
        return look
    }
    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Look.key) }
    }
}

// MARK: - 계절·시간·날씨·기념일

enum Season: String, CaseIterable {
    case spring, summer, autumn, winter

    var label: String {
        switch self {
        case .spring: return "🌸 봄"
        case .summer: return "☀️ 여름"
        case .autumn: return "🍂 가을"
        case .winter: return "❄️ 겨울"
        }
    }
    /// 고정한 계절의 모습을 그릴 때 쓰는 대표 달 (봄은 벚꽃 만개인 4월)
    var month: Int {
        switch self {
        case .spring: return 4
        case .summer: return 7
        case .autumn: return 10
        case .winter: return 1
        }
    }
}

/// 식물이 지금 어느 철 모습으로 보일지. 고정했으면 그 철, 아니면 시계와 날씨를 따른다
struct PlantSeason: Equatable {
    var season: Season
    var month: Int
    var on: Bool        // 철 모습을 그릴지 (따라가기면 계절 꾸밈 켬/끔, 고정이면 늘 켬)
    var pinned: Bool

    static func resolve(pinned: Season?, season: Season, month: Int, decorOn: Bool) -> PlantSeason {
        if let p = pinned { return PlantSeason(season: p, month: p.month, on: true, pinned: true) }
        return PlantSeason(season: season, month: month, on: decorOn, pinned: false)
    }
}
enum DayPart { case morning, day, evening, night }
enum Sky { case clear, cloudy, rain, snow }   // 비·눈은 세기 없이 한 가지 모습 (뇌우는 비로 본다)
enum Holiday { case christmas, seollal, birthday, payday }

struct WeatherNow {
    var sky: Sky
    var temp: Double
    var at: Date
}

/// 지금 잎새가 어떤 모습이어야 하는지 (1초마다 다시 계산)
struct Scene: Equatable {
    var season: Season = .spring
    var part: DayPart = .day
    var sky: Sky?
    var hot = false
    var cold = false            // 날씨로 안 영하이거나 눈 오는 날 (덜덜)
    var snowCover = false       // 테두리에 눈이 쌓여 있는지
    var holiday: Holiday?
    var duskProgress: CGFloat = 0   // 해 질 녘이 얼마나 지났는지 (0~1, 해가 그만큼 가라앉는다)

    var rainy: Bool { sky == .rain }
    /// 생일·명절 같은 기념일 (월급날은 따로 챙긴다: 장미·카네이션은 기념일 꽃)
    var celebrating: Bool { holiday != nil && holiday != .payday }
    /// 해가 보이는 하늘 (날씨를 모르면 맑다고 본다): 별·노을·햇살은 이때만
    var sunny: Bool { sky == nil || sky == .clear }


    static func at(_ now: Date, weather: WeatherNow?, birthday: String?, payday: Bool = false) -> Scene {
        let cal = Calendar.current
        let month = cal.component(.month, from: now), day = cal.component(.day, from: now)
        let hour = cal.component(.hour, from: now)
        var s = Scene()
        switch month {
        case 3...5: s.season = .spring
        case 6...8: s.season = .summer
        case 9...11: s.season = .autumn
        default: s.season = .winter
        }
        // 해 질 녘은 계절마다 다르다: 여름 18~20시, 봄·가을 17~19시, 겨울 16~18시
        let dusk = s.season == .summer ? 18 : s.season == .winter ? 16 : 17
        switch hour {
        case 6..<9: s.part = .morning
        case 9..<dusk: s.part = .day
        case dusk..<(dusk + 2):
            s.part = .evening
            s.duskProgress = CGFloat((hour - dusk) * 60 + cal.component(.minute, from: now)) / 120
        default: s.part = .night
        }
        // 날씨는 3시간 안에 받은 것만 믿는다
        if let w = weather, now.timeIntervalSince(w.at) < 3 * 3600 {
            s.sky = w.sky
            s.hot = w.temp >= 28
            s.cold = w.temp <= 0 || w.sky == .snow
            // 눈이 오거나, 겨울에 비 없이 3도 이하로 추우면 쌓여 있다 (비가 오거나 포근하면 녹는다)
            s.snowCover = w.sky == .snow || (s.season == .winter && !s.rainy && w.temp <= 3)
        } else {
            s.hot = s.season == .summer && (12..<17).contains(hour)
            s.snowCover = s.season == .winter
        }
        if month == 12, day == 24 || day == 25 {
            s.holiday = .christmas
        } else if isSeollal(now) {
            s.holiday = .seollal
        } else if let b = birthday, b == String(format: "%02d-%02d", month, day) {
            s.holiday = .birthday
        } else if payday {
            s.holiday = .payday
        }
        return s
    }

    /// 설 연휴(전날·당일·다음날). 한국 음력은 서울 시각으로 계산한다
    static func isSeollal(_ now: Date) -> Bool {
        let key = Pet.dayFormat.string(from: now)
        if let hit = seollalCache[key] { return hit }
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let cal = Calendar.current
        var hit = false
        for offset in -1...1 {
            guard let d = cal.date(byAdding: .day, value: offset, to: now) else { continue }
            let y = cal.component(.year, from: d)
            if let fixed = koreanNewYearOverride[y] {
                // 중국 음력과 하루 어긋나는 해는 우주항공청 월력요항 날짜를 쓴다
                hit = hit || Pet.dayFormat.string(from: d) == fixed
            } else {
                let c = lunar.dateComponents(in: lunar.timeZone, from: d)   // 윤달 여부까지 (macOS 13 에서도 되게)
                hit = hit || (c.month == 1 && c.day == 1 && c.isLeapMonth != true)
            }
        }
        seollalCache[key] = hit
        return hit
    }
    static let koreanNewYearOverride = [2027: "2027-02-07"]
    static var seollalCache: [String: Bool] = [:]
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Open-Meteo 에서 정한 도시의 현재 날씨를 15분마다 받아 온다 (대략의 좌표만 보낸다).
/// 모델 하나의 '지금'만 보면 오다 그친 비·약한 비를 흐림으로 놓치기 쉬워서, 두 모델의 지난 1시간 강수도 함께 본다
final class WeatherService {
    var lat: Double?
    var lon: Double?
    var onUpdate: ((WeatherNow) -> Void)?
    private var timer: Timer?

    func start() {
        let t = Timer(timeInterval: 15 * 60, repeats: true) { [weak self] _ in self?.fetch() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        fetch()
    }

    func fetch() {
        guard let lat, let lon, var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else { return }
        c.queryItems = [URLQueryItem(name: "latitude", value: String(format: "%.2f", lat)),
                        URLQueryItem(name: "longitude", value: String(format: "%.2f", lon)),
                        URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
                        URLQueryItem(name: "hourly", value: "precipitation,weather_code"),
                        URLQueryItem(name: "past_hours", value: "1"), URLQueryItem(name: "forecast_hours", value: "1"),
                        URLQueryItem(name: "models", value: "best_match,ecmwf_ifs025")]
        guard let url = c.url else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let w = WeatherService.parse(data) else { return }
            DispatchQueue.main.async { self?.onUpdate?(w) }
        }.resume()
    }

    static func parse(_ data: Data, at: Date = Date()) -> WeatherNow? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = json["current"] as? [String: Any],
              let code = (cur["weather_code"] as? NSNumber)?.intValue else { return nil }
        let temp = (cur["temperature_2m"] as? NSNumber)?.doubleValue ?? 15
        var now = sky(code)
        // '지금'이 맑음·흐림이어도 지난 1시간~이번 시간에 어느 모델이든 비·눈이 왔으면 내리는 중으로 본다
        if now == .clear || now == .cloudy, let wet = recentPrecip(json["hourly"] as? [String: Any]) {
            now = wet.code.map(sky) ?? .cloudy
            if now == .clear || now == .cloudy { now = temp <= 1 ? .snow : .rain }   // 코드가 없거나 맑음·흐림이면 기온으로
        }
        return WeatherNow(sky: now, temp: temp, at: at)
    }

    static let wetThreshold = 0.1   // mm/h. 이보다 적으면 비로 치지 않는다

    /// hourly 의 모델별 precipitation(_모델) 에서 가장 많이 온 칸 (wetThreshold 이상만). 같은 칸의 날씨 코드도 준다
    static func recentPrecip(_ hourly: [String: Any]?) -> (mm: Double, code: Int?)? {
        guard let hourly else { return nil }
        var best: (mm: Double, code: Int?)?
        for (key, value) in hourly where key.hasPrefix("precipitation") {
            guard let list = value as? [Any] else { continue }
            let codes = hourly[key.replacingOccurrences(of: "precipitation", with: "weather_code")] as? [Any]
            for (i, v) in list.enumerated() {
                guard let mm = (v as? NSNumber)?.doubleValue, mm >= wetThreshold, mm > (best?.mm ?? 0) else { continue }
                best = (mm, (codes?[safe: i] as? NSNumber)?.intValue)
            }
        }
        return best
    }

    /// WMO 날씨 코드 → 하늘
    static func sky(_ code: Int) -> Sky {
        switch code {
        case 0, 1: return .clear
        case 2, 3: return .cloudy
        case 45, 48: return .cloudy          // 안개는 흐림으로 본다
        case 71...77, 85, 86: return .snow
        case 95...99: return .rain           // 뇌우도 비로 본다
        case 51...67, 80...82: return .rain
        default: return .cloudy
        }
    }

    typealias Place = (name: String, lat: Double, lon: Double)

    /// 메뉴에서 바로 고르는 지역 (검색 없이 좌표로 정한다)
    static let presets: [Place] = [
        ("서울 강남", 37.5172, 127.0473), ("인천", 37.4563, 126.7052), ("수원", 37.2636, 127.0286),
        ("성남·판교", 37.3948, 127.1112), ("고양·일산", 37.6584, 126.8320), ("용인", 37.2411, 127.1776),
        ("춘천", 37.8813, 127.7298), ("강릉", 37.7519, 128.8761), ("청주", 36.6424, 127.4890),
        ("세종", 36.4800, 127.2890), ("대전", 36.3504, 127.3845), ("전주", 35.8242, 127.1480),
        ("광주", 35.1595, 126.8526), ("대구", 35.8714, 128.6014), ("포항", 36.0190, 129.3435),
        ("울산", 35.5384, 129.3114), ("부산", 35.1796, 129.0756), ("창원", 35.2280, 128.6811),
        ("여수", 34.7604, 127.6622), ("제주", 33.4996, 126.5312), ("서귀포", 33.2541, 126.5600),
    ]

    /// 검색어 후보. open-meteo 는 "서울"·"제주"는 못 찾고 "서울특별시"·"제주시"는 찾는다.
    /// 한글 지명이 시·도·군·구로 끝나지 않으면 행정구역 꼬리를 붙여 모두 찾아본다
    static func queries(for name: String) -> [String] {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return [] }
        let hangul = n.unicodeScalars.allSatisfy { (0xAC00...0xD7A3).contains($0.value) || $0 == " " }
        guard hangul, let last = n.last, !"시도군구".contains(last) else { return [n] }   // "안동"·"강동"처럼 동으로 끝나는 도시가 있어 동·읍·면은 보지 않는다
        return [n, n + "특별시", n + "광역시", n + "시", n + "특별자치시", n + "군", n + "동"]
    }

    /// 결과 가운데 고를 곳: 원하는 나라(한글이면 한국) 지명 가운데 인구가 가장 많은 곳, 없으면 맨 앞
    /// (같은 이름의 작은 마을보다 시를 고르려고: "안동" → 안동리 말고 안동시)
    static func pick(_ results: [[String: Any]], prefer country: String) -> (place: Place, preferred: Bool, population: Int)? {
        func place(_ r: [String: Any]) -> Place? {
            guard let lat = (r["latitude"] as? NSNumber)?.doubleValue,
                  let lon = (r["longitude"] as? NSNumber)?.doubleValue else { return nil }
            return ((r["name"] as? String) ?? "", lat, lon)
        }
        let pop = { (r: [String: Any]) in (r["population"] as? NSNumber)?.intValue ?? 0 }
        let mine = results.filter { ($0["country_code"] as? String) == country }
        if let r = mine.max(by: { pop($0) < pop($1) }), let p = place(r) { return (p, true, pop(r)) }
        if let r = results.first, let p = place(r) { return (p, false, pop(r)) }
        return nil
    }

    /// 후보 검색어를 모두 물어 원하는 나라 결과 중 인구가 가장 많은 곳을 쓴다. 끝까지 없으면 처음 찾은 다른 나라 결과
    static func geocode(_ name: String, done: @escaping (Place?) -> Void) {
        let hangul = name.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }
        let country = hangul ? "KR" : (Locale.current.region?.identifier ?? "KR")
        var rest = queries(for: name)
        var best: (place: Place, population: Int)?
        var fallback: Place?
        func next() {
            guard !rest.isEmpty, var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") else {
                return DispatchQueue.main.async { done(best?.place ?? fallback) }
            }
            let q = rest.removeFirst()
            c.queryItems = [URLQueryItem(name: "name", value: q), URLQueryItem(name: "count", value: "10"),
                            URLQueryItem(name: "language", value: "ko"), URLQueryItem(name: "format", value: "json")]
            guard let url = c.url else { return next() }
            URLSession.shared.dataTask(with: url) { data, _, _ in
                let results = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["results"] as? [[String: Any]] ?? []
                if let hit = pick(results, prefer: country) {
                    if hit.preferred {
                        if best == nil || hit.population > best!.population { best = (hit.place, hit.population) }
                    } else if fallback == nil {
                        fallback = hit.place
                    }
                }
                next()
            }.resume()
        }
        next()
    }
}

// MARK: - 저장 (UserDefaults)

/// 재시작해도 이어지는 잎새 상태
struct SavedState {
    var x: CGFloat
    var y: CGFloat          // 서 있던 화면의 바닥 높이
    var hunger: CGFloat
    var followMouse: Bool
    var sleeping: Bool
    var savedAt: Date
    var growth = Growth()
    var stretchOn = false
    var waterOn = false
    var lastGreetDay: String?
    var chimeOn = true

    private enum Key {
        static let x = "leaf.x", y = "leaf.y", hunger = "leaf.hunger", follow = "leaf.follow"
        static let sleeping = "leaf.sleeping", savedAt = "leaf.savedAt"
        static let leaves = "leaf.leaves", flower = "leaf.flower", streak = "leaf.streak"
        static let lastWaterDay = "leaf.lastWaterDay", neglect = "leaf.neglect", sun = "leaf.sun"
        static let stretchOn = "leaf.stretchOn", waterOn = "leaf.waterOn", lastGreetDay = "leaf.lastGreetDay"
        static let chimeOn = "leaf.chimeOn"
        static let growth = "leaf.growth", garden = "leaf.garden"
        static let kept = "leaf.kept"
    }

    /// 지금 키우지 않는 식물들의 기록 (종류별)
    static func loadGarden() -> [String: Growth] {
        guard let data = UserDefaults.standard.data(forKey: Key.garden),
              let g = try? JSONDecoder().decode([String: Growth].self, from: data) else { return [:] }
        // 없어진 종의 화분은 버린다 (이름과 속 종이 어긋난 칸)
        return g.filter { $0.key == $0.value.species.rawValue }
    }

    static func saveGarden(_ garden: [String: Growth]) {
        if let data = try? JSONEncoder().encode(garden) { UserDefaults.standard.set(data, forKey: Key.garden) }
    }

    /// 도감 꽃을 화분에 꺼내 둔 동안 보관하는 원래 식물
    static func loadKept() -> Growth? {
        UserDefaults.standard.data(forKey: Key.kept).flatMap { try? JSONDecoder().decode(Growth.self, from: $0) }
    }
    static func saveKept(_ g: Growth?) {
        if let g, let data = try? JSONEncoder().encode(g) { UserDefaults.standard.set(data, forKey: Key.kept) }
        else { UserDefaults.standard.removeObject(forKey: Key.kept) }
    }

    static func load() -> SavedState? {
        let d = UserDefaults.standard
        guard let savedAt = d.object(forKey: Key.savedAt) as? Date else { return nil }
        var growth = Growth()
        if let data = d.data(forKey: Key.growth), let g = try? JSONDecoder().decode(Growth.self, from: data) {
            growth = g
        } else {
        // 예전 저장 방식: 항목마다 따로
        growth.leaves = d.object(forKey: Key.leaves) as? Int ?? 3
        growth.flower = d.bool(forKey: Key.flower)
        growth.streak = d.integer(forKey: Key.streak)
        growth.lastWaterDay = d.string(forKey: Key.lastWaterDay)
        growth.neglect = d.double(forKey: Key.neglect)
        growth.sun = d.integer(forKey: Key.sun)
        }
        return SavedState(x: d.double(forKey: Key.x), y: d.double(forKey: Key.y), hunger: d.double(forKey: Key.hunger),
                          followMouse: d.bool(forKey: Key.follow), sleeping: d.bool(forKey: Key.sleeping),
                          savedAt: savedAt, growth: growth, stretchOn: d.bool(forKey: Key.stretchOn),
                          waterOn: d.bool(forKey: Key.waterOn), lastGreetDay: d.string(forKey: Key.lastGreetDay),
                          chimeOn: d.object(forKey: Key.chimeOn) as? Bool ?? true)
    }

    func save() {
        let d = UserDefaults.standard
        d.set(Double(x), forKey: Key.x)
        d.set(Double(y), forKey: Key.y)
        d.set(Double(hunger), forKey: Key.hunger)
        d.set(followMouse, forKey: Key.follow)
        d.set(sleeping, forKey: Key.sleeping)
        d.set(savedAt, forKey: Key.savedAt)
        d.set(growth.leaves, forKey: Key.leaves)
        d.set(growth.flower, forKey: Key.flower)
        d.set(growth.streak, forKey: Key.streak)
        d.set(growth.lastWaterDay, forKey: Key.lastWaterDay)
        d.set(growth.neglect, forKey: Key.neglect)
        d.set(growth.sun, forKey: Key.sun)
        if let data = try? JSONEncoder().encode(growth) { d.set(data, forKey: Key.growth) }
        d.set(stretchOn, forKey: Key.stretchOn)
        d.set(waterOn, forKey: Key.waterOn)
        d.set(lastGreetDay, forKey: Key.lastGreetDay)
        d.set(chimeOn, forKey: Key.chimeOn)
    }
}

// MARK: - 키우기

/// 키울 수 있는 식물. 종류마다 목마른 속도, 꽃 피는 때, 열매 수, 좋아하는 날씨가 다르다
enum Species: String, CaseIterable, Codable {
    case sprout, cactus, sunflower, cherry

    var title: String {
        switch self {
        case .sprout: return "새싹"
        case .cactus: return "선인장"
        case .sunflower: return "해바라기"
        case .cherry: return "벚나무 분재"
        }
    }
    var emoji: String {
        switch self {
        case .sprout: return "🌱"
        case .cactus: return "🌵"
        case .sunflower: return "🌻"
        case .cherry: return "🌸"
        }
    }
    /// 한 줄 소개 (새 화분을 고를 때)
    var intro: String {
        switch self {
        case .sprout: return "다 자라면 무슨 꽃이 필지 몰라요"
        case .cactus: return "물은 가끔이면 돼요. 비는 별로예요"
        case .sunflower: return "햇빛(집중)을 좋아해요"
        case .cherry: return "4월에 분홍 꽃이 흐드러져요"
        }
    }
    /// 목마름이 차오르는 빠르기 (새싹 = 1)
    var thirstRate: CGFloat {
        switch self {
        case .sprout: return 1
        case .cactus: return 0.25
        case .sunflower: return 1.1
        case .cherry: return 0.8
        }
    }
    /// 목마르지 않은데 또 물을 주면 쌓이는 과습
    var soggyStep: Double {
        switch self {
        case .sprout: return 0.4
        case .cactus: return 0.75
        case .sunflower: return 0.35
        case .cherry: return 0.4
        }
    }
    var bloomLeaves: Int { 5 }
    /// 꽃이 피는 연속 물 주기
    var bloomStreak: Int {
        switch self {
        case .sprout: return 10     // 진화한 꽃이 시들었다가 다시 필 때만 (꽃봉오리는 sproutGrow, 진화하면 바로 핀다)
        case .cactus: return 14
        case .sunflower: return 8
        case .cherry: return 10
        }
    }
    var maxFruit: Int {
        switch self {
        case .cherry: return 3
        case .cactus: return 2
        case .sprout, .sunflower: return 1
        }
    }
    /// 분재: 굵은 줄기에 구름 모양 잎뭉치가 붙는다
    var isBonsai: Bool { self == .cherry }
    var fruitName: String {
        switch self {
        case .sprout: return "꼬투리"
        case .cactus: return "선인장 열매"
        case .sunflower: return "해바라기씨"
        case .cherry: return "버찌"
        }
    }
    var likesRain: Bool { self != .cactus }
    /// "새싹을", "해바라기를"
    var withObject: String { title + (Korean.hasBatchim(title) ? "을" : "를") }
    /// "새싹이에요", "해바라기예요"
    var isWord: String { title + (Korean.hasBatchim(title) ? "이에요" : "예요") }
}

// MARK: - 새싹 완성체 (도감)

/// 새싹이 다 자라 꽃봉오리가 맺히면 '진화하기'로 무엇이 필지 정해진다. 도감에 이미 있는 꽃은 나오지 않는다 (다 모으면 모든 꽃이 다시 나온다)
enum Bloom: String, CaseIterable, Codable {
    case daisy, tulip, cosmos, clover, dandelion, pansy
    case forsythia, azalea, mossRose, babysBreath
    case rose, lavender, hydrangea, morningGlory, lilyOfValley
    case chrysanthemum, daffodil, balsam, forgetMeNot
    case mugunghwa, camellia, strawberry
    case lotus, peony, carnation, bleedingHeart, trumpetCreeper
    case luckyClover, eveningPrimrose, rainbow
    case edelweiss
    // 히든: 뽑기에는 나오지 않고, 진화하는 순간 조건이 맞으면 핀다
    case ghost, bud, poinsettia, ivy, golden

    enum Rarity: Int, CaseIterable {
        case common, uncommon, rare, legend, hidden
        var label: String { ["흔함", "드묾", "희귀", "전설", "히든"][rawValue] }
        /// 등급 안 한 종의 뽑기 무게 (히든은 뽑기에 없다)
        var weight: Double { [8, 6.4, 5, 5.0 / 3, 0][rawValue] }
    }

    /// 진화 연출에 쓰는 꽃의 대표 빛깔 (희귀 꽃은 꽃잎이 이 빛깔로 터진다)
    var tint: NSColor {
        func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(calibratedRed: r, green: g, blue: b, alpha: 1) }
        switch self {
        case .mugunghwa: return c(0.86, 0.46, 0.78)
        case .camellia: return c(0.9, 0.2, 0.24)
        case .strawberry: return c(0.94, 0.28, 0.32)
        case .lotus: return c(0.98, 0.6, 0.76)
        case .peony: return c(0.96, 0.42, 0.62)
        case .carnation: return c(0.96, 0.38, 0.48)
        case .bleedingHeart: return c(0.96, 0.38, 0.6)
        case .trumpetCreeper: return c(0.98, 0.5, 0.2)
        default: return c(1, 0.82, 0.3)
        }
    }

    /// 뽑기로 나오는 꽃 (도감 n/31)
    static let normal = allCases.filter { $0.rarity != .hidden }
    /// 조건으로만 피는 히든 꽃
    static let hiddenCases = allCases.filter { $0.rarity == .hidden }

    var title: String {
        switch self {
        case .daisy: return "데이지"
        case .tulip: return "튤립"
        case .cosmos: return "코스모스"
        case .clover: return "클로버"
        case .dandelion: return "민들레"
        case .pansy: return "팬지"
        case .forsythia: return "개나리"
        case .azalea: return "진달래"
        case .mossRose: return "채송화"
        case .babysBreath: return "안개꽃"
        case .rose: return "장미"
        case .lavender: return "라벤더"
        case .hydrangea: return "수국"
        case .morningGlory: return "나팔꽃"
        case .lilyOfValley: return "은방울꽃"
        case .chrysanthemum: return "국화"
        case .daffodil: return "수선화"
        case .balsam: return "봉숭아"
        case .forgetMeNot: return "물망초"
        case .mugunghwa: return "무궁화"
        case .camellia: return "동백"
        case .strawberry: return "딸기"
        case .lotus: return "연꽃"
        case .peony: return "모란"
        case .carnation: return "카네이션"
        case .bleedingHeart: return "금낭화"
        case .trumpetCreeper: return "능소화"
        case .luckyClover: return "네잎클로버"
        case .eveningPrimrose: return "달맞이꽃"
        case .rainbow: return "무지개꽃"
        case .edelweiss: return "에델바이스"
        case .ghost: return "유령꽃"
        case .bud: return "꽃봉오리"
        case .poinsettia: return "포인세티아"
        case .ivy: return "담쟁이 잎새"
        case .golden: return "황금꽃"
        }
    }
    /// 메뉴 글자에 붙이는 이모지 (도감 칸에는 진짜 그림을 쓴다)
    var emoji: String {
        switch self {
        case .daisy, .dandelion, .forsythia, .daffodil, .eveningPrimrose: return "🌼"
        case .tulip: return "🌷"
        case .cosmos, .azalea, .peony, .bleedingHeart: return "🌸"
        case .clover: return "☘️"
        case .pansy, .chrysanthemum: return "🏵️"
        case .mossRose, .balsam, .morningGlory, .mugunghwa, .camellia, .trumpetCreeper: return "🌺"
        case .babysBreath, .lilyOfValley, .edelweiss: return "💮"
        case .rose: return "🌹"
        case .lavender, .forgetMeNot: return "🪻"
        case .hydrangea, .carnation: return "💐"
        case .strawberry: return "🍓"
        case .lotus: return "🪷"
        case .luckyClover: return "🍀"
        case .rainbow: return "🌈"
        case .ghost: return "👻"
        case .bud: return "✨"
        case .poinsettia: return "🎄"
        case .ivy: return "🍃"
        case .golden: return "🌟"
        }
    }
    var rarity: Rarity {
        switch self {
        case .daisy, .tulip, .cosmos, .clover, .dandelion, .pansy, .forsythia, .azalea, .mossRose, .babysBreath: return .common
        case .rose, .lavender, .hydrangea, .morningGlory, .lilyOfValley, .chrysanthemum, .daffodil, .balsam, .forgetMeNot: return .uncommon
        case .mugunghwa, .camellia, .strawberry, .lotus, .peony, .carnation, .bleedingHeart, .trumpetCreeper: return .rare
        case .luckyClover, .eveningPrimrose, .rainbow, .edelweiss: return .legend
        case .ghost, .bud, .poinsettia, .ivy, .golden: return .hidden
        }
    }
    /// 도감에 적는 특별한 점
    var intro: String {
        switch self {
        case .daisy: return "맑은 날엔 꽃잎을 활짝 펴요"
        case .tulip: return "빨강·노랑·분홍 중 한 빛깔로 펴요"
        case .cosmos: return "가을엔 꽃이 하나 더 펴요"
        case .clover: return "세 갈래 잎에 하얀 공 꽃"
        case .dandelion: return "열매 대신 홀씨가 되고, 따면 후 날아가요"
        case .pansy: return "꽃잎 무늬가 웃는 얼굴 같아요"
        case .forsythia: return "가지마다 노란 꽃이 다닥다닥"
        case .azalea: return "분홍 꽃잎 위로 꽃술이 길게 휘어요"
        case .mossRose: return "해가 나면 열리고 흐리면 닫혀요"
        case .babysBreath: return "작은 하얀 꽃이 구름처럼 모여요"
        case .rose: return "생일·기념일엔 꽃이 하나 더 펴요"
        case .lavender: return "집중하는 동안 향기가 피어올라요"
        case .hydrangea: return "비 오는 날 빛깔이 짙어져요"
        case .morningGlory: return "아침에 피고 오후엔 오므려요"
        case .lilyOfValley: return "시각 알림 때 종이 흔들려요"
        case .chrysanthemum: return "가는 꽃잎이 겹겹이 동그래요"
        case .daffodil: return "고개를 살짝 숙인 나팔 꽃"
        case .balsam: return "열매를 따면 씨앗이 톡 터져요"
        case .forgetMeNot: return "아주 작은 파란 꽃이 모여 펴요"
        case .mugunghwa: return "날마다 새 꽃으로 바뀌어요"
        case .camellia: return "겨울에도, 눈 오는 날에도 펴요"
        case .strawberry: return "하얀 꽃 뒤에 빨간 딸기가 열려요"
        case .lotus: return "둥근 잎 위에 피고, 비 오면 물방울이 굴러요"
        case .peony: return "꽃 중의 왕, 꽃잎이 겹겹이 커요"
        case .carnation: return "주름진 꽃잎이 소복해요"
        case .bleedingHeart: return "휘어진 꽃대에 주머니 꽃이 줄줄이, 하얀 속꽃잎이 이슬처럼"
        case .trumpetCreeper: return "늘어진 덩굴에 주황 나팔꽃, 가끔 꽃이 통째로 툭 떨어져요"
        case .luckyClover: return "잎이 네 장, 가끔 반짝여요"
        case .eveningPrimrose: return "밤에만 피고 은은하게 빛나요"
        case .rainbow: return "꽃잎마다 빛깔이 천천히 돌아요"
        case .edelweiss: return "별 모양 솜털 꽃, 눈 오면 반짝여요"
        case .ghost: return "새벽 2~5시에 진화하면 피어요. 투명하게 빛나요"
        case .bud: return "진화를 미루고 사흘 지켜보면 도감에 들어와요. 반짝이는 봉오리 그대로"
        case .poinsettia: return "12월에 진화하면 피어요"
        case .ivy: return "벽돌담에 남은 마지막 잎새. 비바람에 흔들려도 떨어지지 않아요"
        case .golden: return "도감 \(Bloom.normal.count)종을 다 모으면 피어요"
        }
    }
    /// 아직 못 만난 꽃의 힌트 (진화하는 때가 맞으면 잘 나오는 꽃은 그 때를 알려 준다. 히든은 수수께끼)
    var hint: String {
        switch self {
        case .daisy: return "하얀 꽃잎이 해처럼 둘러요"
        case .tulip: return "컵 모양 꽃"
        case .cosmos: return "가을에 진화하면 만날지도"
        case .clover: return "꽃보다 잎이 유명해요"
        case .dandelion: return "바람에 날아가는 꽃"
        case .pansy: return "얼굴이 있는 꽃"
        case .forsythia: return "봄에 진화하면 만날지도"
        case .azalea: return "봄 산을 물들이는 꽃"
        case .mossRose: return "여름에 진화하면 만날지도"
        case .babysBreath: return "꽃다발의 단골 손님"
        case .rose: return "생일·기념일에 진화하면 만날지도"
        case .lavender: return "집중을 마치고 진화하면 만날지도"
        case .hydrangea: return "비 오는 날 진화하면 만날지도"
        case .morningGlory: return "아침에 진화하면 만날지도"
        case .lilyOfValley: return "작은 종이 줄지어 달려요"
        case .chrysanthemum: return "가을에 진화하면 만날지도"
        case .daffodil: return "아침에 진화하면 만날지도"
        case .balsam: return "여름에 진화하면 만날지도"
        case .forgetMeNot: return "월요일에 진화하면 만날지도"
        case .mugunghwa: return "날마다 새로 피는 꽃"
        case .camellia: return "겨울이나 눈 오는 날 진화하면 만날지도"
        case .strawberry: return "꽃 다음이 더 맛있어요"
        case .lotus: return "비 오는 날 진화하면 만날지도"
        case .peony: return "5월에 진화하면 만날지도"
        case .carnation: return "생일·기념일에 진화하면 만날지도"
        case .bleedingHeart: return "월급날에 진화하면 만날지도"
        case .trumpetCreeper: return "여름에 진화하면 만날지도"
        case .luckyClover: return "행운을 찾으면 만날지도"
        case .eveningPrimrose: return "밤에 진화하면 만날지도"
        case .rainbow: return "모든 빛깔을 가진 꽃"
        case .edelweiss: return "눈 오는 날 진화하면 만날지도"
        case .ghost: return "모두가 잠든 시간"
        case .bud: return "서두르지 않고 기다리면"
        case .poinsettia: return "빨간 옷 손님이 오는 달"
        case .ivy: return "마지막 잎새가 버텨 낸 뒤"
        case .golden: return "도감을 가득 채우면"
        }
    }
    var fruitName: String {
        switch self {
        case .strawberry: return "딸기"
        case .dandelion: return "민들레 홀씨"
        case .rose: return "장미 열매"
        case .lotus: return "연밥"
        case .golden: return "황금 열매"
        default: return "꼬투리"
        }
    }
    var maxFruit: Int { self == .strawberry ? 3 : self == .bud ? 0 : 1 }
    /// 잎 빛깔 (nil 이면 새싹과 같다)
    var leafColor: NSColor? {
        switch self {
        case .camellia, .poinsettia: return NSColor(calibratedRed: 0.2, green: 0.45, blue: 0.27, alpha: 1)
        case .lavender: return NSColor(calibratedRed: 0.52, green: 0.66, blue: 0.5, alpha: 1)
        case .clover, .luckyClover: return NSColor(calibratedRed: 0.36, green: 0.7, blue: 0.34, alpha: 1)
        case .edelweiss: return NSColor(calibratedRed: 0.66, green: 0.74, blue: 0.62, alpha: 1)
        case .ghost: return NSColor(calibratedRed: 0.9, green: 0.92, blue: 0.95, alpha: 1)
        case .golden: return NSColor(calibratedRed: 0.6, green: 0.72, blue: 0.3, alpha: 1)
        default: return nil
        }
    }
    /// 꽃이 위로 길게 올라가는지 (말풍선을 더 위에 띄운다)
    var tall: Bool { [.lavender, .lilyOfValley, .forsythia, .babysBreath, .ghost].contains(self) }
    /// "튤립이", "장미가"
    var subject: String { title + (Korean.hasBatchim(title) ? "이" : "가") }

    /// 진화하는 때에 맞는 꽃인지 (맞으면 3배 잘 나온다)
    func favored(_ sc: Scene, focusJustDone: Bool, now: Date = Date()) -> Bool {
        let cal = Calendar.current
        switch self {
        case .eveningPrimrose: return sc.part == .night
        case .morningGlory, .daffodil: return sc.part == .morning
        case .hydrangea, .lotus: return sc.sky == .rain
        case .camellia: return sc.season == .winter || sc.sky == .snow
        case .edelweiss: return sc.sky == .snow
        case .cosmos, .chrysanthemum: return sc.season == .autumn
        case .forsythia, .azalea: return sc.season == .spring
        case .mossRose, .balsam, .trumpetCreeper: return sc.season == .summer
        case .rose, .carnation: return sc.celebrating
        case .bleedingHeart: return sc.holiday == .payday   // 금낭화: 비단 주머니가 줄줄이
        case .peony: return cal.component(.month, from: now) == 5
        case .forgetMeNot: return cal.component(.weekday, from: now) == 2   // 월요일
        case .lavender: return focusJustDone
        default: return false
        }
    }

    /// 진화하는 순간 조건이 맞는 히든 꽃 (아직 못 만난 것만, 앞에 있는 것이 먼저). 꽃봉오리는 진화가 아니라 지켜본 날로 들어온다
    static func hidden(now: Date, found: Set<String>, survived: Bool) -> Bloom? {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: now)
        let month = cal.component(.month, from: now)
        let checks: [(Bloom, Bool)] = [
            (.golden, normal.allSatisfy { found.contains($0.rawValue) }),
            (.ivy, survived),
            (.poinsettia, month == 12),
            (.ghost, (2..<5).contains(hour)),
        ]
        return checks.first { $0.1 && !found.contains($0.0.rawValue) }?.0
    }

    /// 도감에 없는 꽃 가운데 무게대로 하나 (다 모았으면 모두 가운데). 히든은 뽑지 않는다. roll 은 0..<1
    static func pick(found: Set<String>, favored: (Bloom) -> Bool, roll: Double = .random(in: 0..<1)) -> Bloom {
        var pool = normal.filter { !found.contains($0.rawValue) }
        if pool.isEmpty { pool = normal }
        let weights = pool.map { $0.rarity.weight * (favored($0) ? 3 : 1) }
        var left = roll * weights.reduce(0, +)
        for (b, w) in zip(pool, weights) {
            if left < w { return b }
            left -= w
        }
        return pool[pool.count - 1]
    }
}

/// 도감: 만난 꽃과 처음 만난 날 ("yyyy-MM-dd")
enum Dex {
    static let key = "leaf.dex"
    static func load() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }
    /// "12/31 · 히든 1/5"
    static func countLine(_ found: [String: String]) -> String {
        let n = Bloom.normal.filter { found[$0.rawValue] != nil }.count
        let h = Bloom.hiddenCases.filter { found[$0.rawValue] != nil }.count
        return "\(n)/\(Bloom.normal.count) · 히든 \(h)/\(Bloom.hiddenCases.count)"
    }
    static func add(_ b: Bloom, day: String) -> Bool {
        var d = load()
        guard d[b.rawValue] == nil else { return false }
        d[b.rawValue] = day
        UserDefaults.standard.set(d, forKey: key)
        return true
    }
}

enum Korean {
    /// 마지막 글자에 받침이 있는지
    static func hasBatchim(_ word: String) -> Bool {
        guard let v = word.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(v) else { return false }
        return (v - 0xAC00) % 28 != 0
    }
}

/// 날마다 물을 주면 잎이 늘고 꽃이 피며, 목마른 채로 오래 두면 잎이 하나씩 진다
struct Growth: Codable {
    var species: Species = .sprout
    var leaves = 3              // 1…5장 (선인장은 가지)
    var flower = false
    var streak = 0              // 연속으로 물 준 날 수
    var lastWaterDay: String?   // "yyyy-MM-dd"
    var neglect: TimeInterval = 0
    var sun = 0                 // 집중을 마치고 받은 햇빛 (4번마다 자란다)
    var fruit = 0               // 달린 열매 수 (클릭하면 딴다)
    var harvests = 0            // 지금까지 딴 열매
    var fruitDays = 0           // 꽃이 핀 뒤 물 준 날 (사흘 차면 열매가 하나 열린다)
    var soggy: Double = 0       // 과습 (0~1). 하루쯤 지나면 마른다
    var born: String?           // 심은 날
    var generation = 1          // 새로 심은 횟수 + 1 (몇 대째인지 보여 준다)
    var waterDay: String?       // 손으로 물 준 횟수를 세는 날
    var waterCount = 0
    var springYear = 0          // 봄 새순을 본 해
    var winterYear = 0          // 겨울잠 인사를 한 겨울 (12월이 속한 해)
    var name: String?           // 이름표에 적힌 이름 (식물마다 따로, 없으면 "잎새")
    var lockedSeason: String?   // 모습을 고정한 철 (Season.rawValue). 없으면 시계를 따라간다
    var potDesign: String?      // 고른 화분 디자인 (PotDesign.rawValue). 없으면 토분
    var bloomKind: String?      // 새싹이 진화한 꽃 (Bloom.rawValue). 없으면 아직 새싹
    var budDay: String?         // 꽃봉오리가 진화를 조른 날 (하루 한 번)
    var budSince: String?       // 꽃봉오리가 맺힌 날 (진화하지 않고 사흘 지나면 히든 꽃봉오리)
    var survived = false        // 새싹: 마지막 잎새까지 버텼다 (진화하면 히든 담쟁이 잎새)
    var budDays = 0             // 새싹: 꽃봉오리까지 찬 칸 (5칸이면 꽃봉오리). 물 준 날 + 햇빛 4개. 날짜가 이어지지 않아도 쌓인다
    var sunBoostDay: String?    // 새싹: 햇빛 4개로 꽃봉오리를 하루 앞당긴 날 (하루 한 번)

    var bloom: Bloom? { bloomKind.flatMap(Bloom.init(rawValue:)) }
    /// 새싹이 다 자라 진화를 기다리는 꽃봉오리
    var isBud: Bool { species == .sprout && flower && bloom == nil }
    /// 화면에 쓰는 이름: 진화한 새싹은 그 꽃 이름
    var title: String { bloom?.title ?? species.title }
    var emoji: String { bloom?.emoji ?? species.emoji }
    var fruitName: String { bloom?.fruitName ?? species.fruitName }
    var maxFruit: Int { bloom?.maxFruit ?? species.maxFruit }

    var pot: PotDesign {
        get { potDesign.flatMap(PotDesign.init(rawValue:)) ?? .clay }
        set { potDesign = newValue == .clay ? nil : newValue.rawValue }
    }

    var pinnedSeason: Season? {
        get { lockedSeason.flatMap(Season.init(rawValue:)) }
        set { lockedSeason = newValue?.rawValue }
    }

    static let defaultName = "잎새"
    static let nameLimit = 8
    var tagName: String { name ?? Growth.defaultName }
    /// 입력한 이름을 다듬는다: 앞뒤 공백·줄바꿈을 걷고 8자까지. 비우면 nil(기본 이름)
    static func cleanName(_ text: String) -> String? {
        let one = text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return one.isEmpty ? nil : String(one.prefix(nameLimit))
    }

    enum Change: Equatable {
        case newLeaf, bloomed, lostFlower, lostLeaf, lastLeaf
        case fruited, lostFruit, soggy, overwatered, spring, winterRest, budSun
    }

    init(species: Species = .sprout, born: String? = nil) {
        self.species = species
        self.born = born
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // 없어진 종(단풍·매화·소나무 분재, 방울토마토 등)으로 저장된 기록은 새싹으로 읽어 나머지 기록을 살린다
        species = (try? c.decodeIfPresent(String.self, forKey: .species)).flatMap { $0.flatMap(Species.init(rawValue:)) } ?? .sprout
        leaves = try c.decodeIfPresent(Int.self, forKey: .leaves) ?? 3
        flower = try c.decodeIfPresent(Bool.self, forKey: .flower) ?? false
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        lastWaterDay = try c.decodeIfPresent(String.self, forKey: .lastWaterDay)
        neglect = try c.decodeIfPresent(TimeInterval.self, forKey: .neglect) ?? 0
        sun = try c.decodeIfPresent(Int.self, forKey: .sun) ?? 0
        fruit = try c.decodeIfPresent(Int.self, forKey: .fruit) ?? 0
        harvests = try c.decodeIfPresent(Int.self, forKey: .harvests) ?? 0
        soggy = try c.decodeIfPresent(Double.self, forKey: .soggy) ?? 0
        born = try c.decodeIfPresent(String.self, forKey: .born)
        generation = try c.decodeIfPresent(Int.self, forKey: .generation) ?? 1
        fruitDays = try c.decodeIfPresent(Int.self, forKey: .fruitDays) ?? 0
        waterDay = try c.decodeIfPresent(String.self, forKey: .waterDay)
        waterCount = try c.decodeIfPresent(Int.self, forKey: .waterCount) ?? 0
        springYear = try c.decodeIfPresent(Int.self, forKey: .springYear) ?? 0
        winterYear = try c.decodeIfPresent(Int.self, forKey: .winterYear) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name)
        lockedSeason = try c.decodeIfPresent(String.self, forKey: .lockedSeason)
        potDesign = try c.decodeIfPresent(String.self, forKey: .potDesign)
        bloomKind = try c.decodeIfPresent(String.self, forKey: .bloomKind)
        budDay = try c.decodeIfPresent(String.self, forKey: .budDay)
        budSince = try c.decodeIfPresent(String.self, forKey: .budSince)
        budDays = try c.decodeIfPresent(Int.self, forKey: .budDays) ?? 0
        survived = try c.decodeIfPresent(Bool.self, forKey: .survived) ?? false
        sunBoostDay = try c.decodeIfPresent(String.self, forKey: .sunBoostDay)
        if let raw = try? c.decodeIfPresent(String.self, forKey: .species), Species(rawValue: raw) == nil {
            // 없어진 종(방울토마토·소나무 분재 등)이던 화분은 새 새싹으로 다시 시작한다. 이름·화분·연속 기록은 그대로
            leaves = 3; flower = false; fruit = 0; sun = 0; harvests = 0; soggy = 0
            bloomKind = nil; budDay = nil; budSince = nil; budDays = 0; survived = false; sunBoostDay = nil; lockedSeason = nil
        }
    }

    /// "yyyy-MM-dd" → (해, 달)
    static func yearMonth(_ day: String) -> (Int, Int) {
        let p = day.split(separator: "-").compactMap { Int($0) }
        return p.count >= 2 ? (p[0], p[1]) : (0, 0)
    }

    /// 물을 줬을 때 (손으로든 비로든). 하루에 한 번만 자란다
    mutating func watered(today: String, yesterday: String) -> Change? {
        neglect = 0
        guard lastWaterDay != today else { return nil }
        streak = lastWaterDay == yesterday ? streak + 1 : 1
        lastWaterDay = today
        if born == nil { born = today }
        if species == .sprout, bloom == nil { return sproutGrow(today: today) }
        let (year, month) = Growth.yearMonth(today)
        // 봄: 해마다 3~5월 첫 물에 새순이 돋는다
        if (3...5).contains(month), springYear < year {
            springYear = year
            if leaves < 5 { leaves += 1 }
            if ripen() { return .fruited }   // 봄 첫날도 열매 날로 센다
            return .spring
        }
        let winter = month == 12 || month == 1 || month == 2
        let change = grow(winter: winter)
        // 겨울: 천천히 자란다고 한 번 알린다 (그날 다른 변화가 없을 때)
        let winterOf = month == 12 ? year : year - 1
        if winter, winterYear < winterOf, change == nil {
            winterYear = winterOf
            return .winterRest
        }
        return change
    }

    /// 새 잎이 나는 연속 물 주기 간격: 보통 3일, 겨울 5일
    func leafEvery(winter: Bool) -> Int { winter ? 5 : 3 }
    /// 꽃이 피는 연속 물 주기
    var bloomAt: Int { species.bloomStreak }
    /// 꽃이 핀 뒤 물을 이만큼 준 날마다 열매가 하나 열린다 (모든 식물 같다)
    static let fruitEvery = 3

    private mutating func grow(winter: Bool) -> Change? {
        if soggy >= 1 { return nil }                                       // 과습: 뿌리가 숨 막혀 자라지 않는다
        if leaves < 3 { leaves += 1; return .newLeaf }                     // 진 잎은 물 준 날마다 하나씩 회복
        if streak % leafEvery(winter: winter) == 0, leaves < 5 { leaves += 1; return .newLeaf }   // 사흘(겨울엔 닷새) 연속마다 새 잎
        if leaves >= species.bloomLeaves, streak >= bloomAt, !flower { flower = true; fruitDays = 0; return .bloomed }
        if ripen() { return .fruited }
        return nil
    }

    /// 꽃이 핀 뒤 물 준 날을 센다. 사흘 차면 열매 하나 (새싹은 진화한 뒤에 열린다)
    private mutating func ripen() -> Bool {
        guard flower, !isBud, soggy < 1, fruit < maxFruit else { return false }
        fruitDays += 1
        guard fruitDays >= Growth.fruitEvery else { return false }
        fruitDays = 0; fruit += 1
        return true
    }

    /// 새로 심을 수 있나: 새싹은 진화한 뒤, 다른 식물은 언제든
    var canReplant: Bool { species != .sprout || bloom != nil }

    /// 새싹: 물 준 날로 자란다. 2·4일째 새 잎, 5일째 꽃봉오리 → 진화.
    /// 물 준 날은 거르거나 주가 바뀌어도 이어 센다. 부지런히 주면 그만큼 도감이 빨리 찬다
    private mutating func sproutGrow(today: String) -> Change? {
        budDays = min(budDays + 1, 5)
        if soggy >= 1 { return nil }                                       // 과습이면 그날은 자라지 않는다
        return sproutStep(today: today)
    }

    /// 새싹이 한 칸 찼을 때: 5칸이면 꽃봉오리, 2·4칸째(잎이 모자라면 바로) 새 잎
    private mutating func sproutStep(today: String) -> Change? {
        if budDays >= 5, !flower { leaves = max(leaves, 5); flower = true; budSince = today; return .bloomed }
        if leaves < 3 || (leaves < 5 && budDays % 2 == 0) { leaves += 1; return .newLeaf }
        return nil
    }

    /// 새싹이 오늘 햇빛으로 꽃봉오리를 앞당길 수 있는지 (하루 한 번)
    func canSunBoost(today: String) -> Bool { species == .sprout && bloom == nil && !flower && sunBoostDay != today }

    /// 손으로 물을 줬을 때 (비는 해당 없음). 목마르지 않은데 하루에 또 주면 과습이 쌓인다
    mutating func handWatered(today: String, thirsty: Bool) -> Change? {
        if waterDay != today { waterDay = today; waterCount = 0 }
        waterCount += 1
        guard !thirsty, waterCount >= 2 else { return nil }
        let before = soggy
        soggy = min(1, soggy + species.soggyStep)
        if soggy >= 1, before < 1 { return .overwatered }
        if soggy >= 0.4, before < 0.4 { return .soggy }
        return nil
    }

    /// 과습은 18시간이면 다 마른다
    mutating func dryOut(_ dt: TimeInterval) { soggy = max(0, soggy - dt / (18 * 3600)) }

    /// 집중 25분마다 햇빛을 하나 받는다. 4개마다 새 잎, 잎이 다 자랐으면 꽃.
    /// 진화 전 새싹은 4개마다 꽃봉오리까지 한 칸 (물 하루치). 하루 한 번만 앞당기고, 그 뒤 햇빛은 키만 키운다
    mutating func sunned(today: String) -> Change? {
        sun += 1
        guard sun % 4 == 0 else { return nil }
        if species == .sprout, bloom == nil {
            guard canSunBoost(today: today) else { return nil }
            sunBoostDay = today
            budDays = min(budDays + 1, 5)
            return sproutStep(today: today) ?? .budSun
        }
        if leaves < 5 { leaves += 1; return .newLeaf }
        if !flower, species != .sprout { flower = true; return .bloomed }   // 새싹 꽃봉오리는 물로만
        return nil
    }

    /// 햇빛을 받은 만큼 모양이 달라진다: -0.4 작고 통통 … 0 보통 … 1 키다리.
    /// 하루 평균 햇빛 0.25개(집중 25분 기준)가 보통이고, 0.75개 넘으면 키다리. 심은 지 1주일 동안은 서서히 드러난다
    func stature(today: String) -> CGFloat {
        guard let born, let b = Pet.dayFormat.date(from: born), let t = Pet.dayFormat.date(from: today) else { return 0 }
        let days = max(1, t.timeIntervalSince(b) / 86400 + 1)
        let perDay = Double(sun) / max(3, days)
        let shape = max(-0.4, min(1, (perDay - 0.25) / 0.5))
        return CGFloat(shape * min(1, days / 7))
    }

    /// 열매를 모두 딴다
    mutating func harvest() -> Int {
        let n = fruit
        fruit = 0
        harvests += n
        if n > 0 { fruitDays = 0 }   // 딴 날부터 다시 사흘
        return n
    }

    /// 같은 화분에 처음부터 새로 심는다 (같은 종류). 달린 열매는 따서 센다
    func replanted(today: String) -> Growth {
        var next = Growth(species: species, born: today)
        next.generation = generation + 1
        next.harvests = harvests + fruit
        next.name = name        // 이름·고정한 모습·화분은 다음 대가 물려받는다
        next.lockedSeason = lockedSeason
        next.potDesign = potDesign
        return next
    }

    /// 목마름이 꽉 찬 채로 dt 만큼 지났을 때
    mutating func neglected(for dt: TimeInterval) -> Change? {
        neglect += dt
        guard neglect >= Config.neglectPerLeaf else { return nil }
        neglect = 0
        if fruit > 0 { fruit -= 1; return .lostFruit }
        if flower { flower = false; budSince = nil; fruitDays = 0; return .lostFlower }
        guard leaves > 1 else { return nil }
        leaves -= 1
        if leaves == 1, species == .sprout, bloom == nil { survived = true }
        return leaves == 1 ? .lastLeaf : .lostLeaf
    }
}

/// 식물을 그릴 때 함께 쓰는 자세·상태
/// 화분 디자인 (식물마다 고른다). 모양·재질·무늬가 다르고, 크기와 흙 높이(y 58)·얼굴 자리는 같다.
enum PotDesign: String, CaseIterable {
    case clay, jar, porcelain, bucket, mug, basket, crate, pedestal, rainbow

    var name: String {
        switch self {
        case .clay: return "토분"
        case .jar: return "옥빛 항아리"
        case .porcelain: return "청화 백자"
        case .bucket: return "노란 법랑 양동이"
        case .mug: return "분홍 줄무늬 머그"
        case .basket: return "라탄 바구니"
        case .crate: return "하늘 체크 상자"
        case .pedestal: return "대리석 받침 화분"
        case .rainbow: return "무지개 단지"
        }
    }
    var body: NSColor {
        switch self {
        case .clay: return Config.potColor
        case .jar: return NSColor(calibratedRed: 0.55, green: 0.78, blue: 0.72, alpha: 1)
        case .porcelain: return NSColor(calibratedRed: 0.96, green: 0.96, blue: 0.93, alpha: 1)
        case .bucket: return NSColor(calibratedRed: 0.99, green: 0.84, blue: 0.42, alpha: 1)
        case .mug: return NSColor(calibratedRed: 0.98, green: 0.78, blue: 0.82, alpha: 1)
        case .basket: return NSColor(calibratedRed: 0.86, green: 0.71, blue: 0.48, alpha: 1)
        case .crate: return NSColor(calibratedRed: 0.76, green: 0.86, blue: 0.97, alpha: 1)
        case .pedestal: return NSColor(calibratedRed: 0.95, green: 0.94, blue: 0.95, alpha: 1)
        case .rainbow: return NSColor(calibratedRed: 1, green: 0.95, blue: 0.9, alpha: 1)
        }
    }
    var rim: NSColor {
        switch self {
        case .clay: return Config.rimColor
        case .basket: return NSColor(calibratedRed: 0.78, green: 0.6, blue: 0.36, alpha: 1)
        default: return body.blended(withFraction: 0.3, of: .white) ?? body
        }
    }
    /// 단계 띠·받침 접시 색: 몸통보다 진한 같은 계열
    var accent: NSColor {
        switch self {
        case .clay: return NSColor(calibratedRed: 0.72, green: 0.44, blue: 0.26, alpha: 1)
        case .porcelain, .pedestal: return NSColor(calibratedRed: 0.24, green: 0.4, blue: 0.72, alpha: 1)
        case .rainbow: return NSColor(calibratedRed: 0.62, green: 0.5, blue: 0.86, alpha: 1)
        default: return body.blended(withFraction: 0.35, of: NSColor(calibratedWhite: 0.25, alpha: 1)) ?? body
        }
    }

    /// 몸통 모양 (바닥 y 0 ~ 테두리 밑)
    var bodyPath: CGPath {
        let p = CGMutablePath()
        switch self {
        case .clay:
            p.move(to: CGPoint(x: -26, y: 0)); p.addLine(to: CGPoint(x: 26, y: 0))
            p.addLine(to: CGPoint(x: 32, y: 46)); p.addLine(to: CGPoint(x: -32, y: 46))
        case .jar:
            // 배가 불룩한 항아리
            p.move(to: CGPoint(x: -18, y: 0)); p.addLine(to: CGPoint(x: 18, y: 0))
            p.addCurve(to: CGPoint(x: 36, y: 26), control1: CGPoint(x: 32, y: 2), control2: CGPoint(x: 37, y: 14))
            p.addCurve(to: CGPoint(x: 27, y: 48), control1: CGPoint(x: 35, y: 38), control2: CGPoint(x: 28, y: 42))
            p.addLine(to: CGPoint(x: -27, y: 48))
            p.addCurve(to: CGPoint(x: -36, y: 26), control1: CGPoint(x: -28, y: 42), control2: CGPoint(x: -35, y: 38))
            p.addCurve(to: CGPoint(x: -18, y: 0), control1: CGPoint(x: -37, y: 14), control2: CGPoint(x: -32, y: 2))
        case .porcelain:
            // 둥근 원통
            p.addRoundedRect(in: CGRect(x: -31, y: 0, width: 62, height: 50), cornerWidth: 7, cornerHeight: 7)
            return p
        case .bucket:
            p.move(to: CGPoint(x: -23, y: 0)); p.addLine(to: CGPoint(x: 23, y: 0))
            p.addLine(to: CGPoint(x: 33, y: 48)); p.addLine(to: CGPoint(x: -33, y: 48))
        case .mug:
            // 바닥이 둥근 머그
            p.move(to: CGPoint(x: -31, y: 46)); p.addLine(to: CGPoint(x: -31, y: 16))
            p.addQuadCurve(to: CGPoint(x: -18, y: 0), control: CGPoint(x: -31, y: 1))
            p.addLine(to: CGPoint(x: 18, y: 0))
            p.addQuadCurve(to: CGPoint(x: 31, y: 16), control: CGPoint(x: 31, y: 1))
            p.addLine(to: CGPoint(x: 31, y: 46))
        case .basket:
            p.move(to: CGPoint(x: -29, y: 0)); p.addLine(to: CGPoint(x: 29, y: 0))
            p.addLine(to: CGPoint(x: 34, y: 47)); p.addLine(to: CGPoint(x: -34, y: 47))
        case .crate:
            // 다리 위에 얹힌 네모 상자
            p.addRect(CGRect(x: -33, y: 5, width: 66, height: 43))
            return p
        case .pedestal:
            // 받침다리 위의 넓은 사발
            p.move(to: CGPoint(x: -11, y: 9)); p.addLine(to: CGPoint(x: 11, y: 9))
            p.addCurve(to: CGPoint(x: 33, y: 46), control1: CGPoint(x: 30, y: 10), control2: CGPoint(x: 34, y: 28))
            p.addLine(to: CGPoint(x: -33, y: 46))
            p.addCurve(to: CGPoint(x: -11, y: 9), control1: CGPoint(x: -34, y: 28), control2: CGPoint(x: -30, y: 10))
        case .rainbow:
            // 동글동글한 단지
            p.move(to: CGPoint(x: -16, y: 0)); p.addLine(to: CGPoint(x: 16, y: 0))
            p.addCurve(to: CGPoint(x: 34, y: 24), control1: CGPoint(x: 33, y: 0), control2: CGPoint(x: 35, y: 12))
            p.addCurve(to: CGPoint(x: 28, y: 48), control1: CGPoint(x: 34, y: 38), control2: CGPoint(x: 30, y: 44))
            p.addLine(to: CGPoint(x: -28, y: 48))
            p.addCurve(to: CGPoint(x: -34, y: 24), control1: CGPoint(x: -30, y: 44), control2: CGPoint(x: -34, y: 38))
            p.addCurve(to: CGPoint(x: -16, y: 0), control1: CGPoint(x: -35, y: 12), control2: CGPoint(x: -33, y: 0))
        }
        p.closeSubpath()
        return p
    }

    /// 테두리 (윗면 y 58)
    var rimRect: CGRect {
        switch self {
        case .jar: return CGRect(x: -33, y: 46, width: 66, height: 12)
        case .porcelain: return CGRect(x: -34, y: 48, width: 68, height: 10)
        case .bucket: return CGRect(x: -36, y: 47, width: 72, height: 11)
        case .mug: return CGRect(x: -34, y: 45, width: 68, height: 13)
        case .basket: return CGRect(x: -37, y: 46, width: 74, height: 12)
        case .crate: return CGRect(x: -36, y: 46, width: 72, height: 12)
        case .rainbow: return CGRect(x: -32, y: 46, width: 64, height: 12)
        default: return CGRect(x: -37, y: 44, width: 74, height: 14)
        }
    }
    var rimCorner: CGFloat {
        switch self {
        case .crate: return 1.5
        case .jar, .mug, .rainbow, .bucket: return 6
        default: return 4
        }
    }
}

struct PlantPose {
    var n: Int                  // 잎(가지·잎자루) 수 1…5
    var droop: CGFloat
    var sway: CGFloat
    var bend: CGFloat           // 바람에 휘는 정도
    var wilt: CGFloat
    var thirst: CGFloat
    var soggy: CGFloat
    var autumnTip: NSColor?
    var dew: Bool
    var rainJoy: Bool
    var stature: CGFloat        // -1 작고 통통 … 1 키다리

    /// 종류마다 다른 기본 색에 목마름·과습·시듦을 얹는다
    func tint(_ base: NSColor) -> NSColor {
        let a = base.blended(withFraction: thirst * 0.6, of: Config.dryLeafColor) ?? base
        let b = a.blended(withFraction: soggy * 0.45, of: NSColor(calibratedRed: 0.88, green: 0.84, blue: 0.38, alpha: 1)) ?? a
        return b.blended(withFraction: wilt * 0.55, of: Config.witheredColor) ?? b
    }
}

/// 그린 식물의 생김새: 말풍선·물방울·꼬마전구 자리를 잡는 데 쓴다
struct PlantShape {
    var tip: CGPoint
    var top: CGFloat
    var along: (CGFloat) -> CGPoint
}

struct Particle {
    var pos: CGPoint
    var vel: CGPoint
    var life: CGFloat
    let maxLife: CGFloat
    let text: String
    let color: NSColor
    let size: CGFloat

    /// 글자 대신 떨어지는 방향을 따라 짧은 선으로 그리는 빗줄기
    static let rainStreak = "rain"
    /// 글자 대신 금빛 원판으로 그리는 동전 (빙글빙글 돌며 튄다)
    static let coin = "coin"
    /// 움직인 길이만큼 꼬리를 늘려 그리는 파티클: 빨라도 초당 20번이면 충분하다 (blurTime)
    static let tailed: Set<String> = [rainStreak]
    /// 날씨·계절 파티클: 잎새 뒤 배경에 그리고, 창 가장자리에서는 스르르 흐려진다 (창 네모가 보이지 않게)
    static let weather: Set<String> = tailed.union(["❄", "🌸"])
}

// MARK: - 뷰

/// 같은 글자를 매 프레임 다시 재지 않는다. 글자 크기 재기(조판)가 그리기 시간의 절반 넘게 들었다
final class TextCache {
    private var fonts: [CGFloat: NSFont] = [:]
    private var sizes: [String: CGSize] = [:]
    private var strings: [String: (NSAttributedString, CGSize)] = [:]

    func bold(_ size: CGFloat) -> NSFont {
        if let f = fonts[size] { return f }
        if fonts.count > 128 { fonts.removeAll() }
        let f = NSFont.boldSystemFont(ofSize: size)
        fonts[size] = f
        return f
    }

    /// 굵은 시스템 글꼴로 쓴 글자의 크기 (색은 크기에 영향이 없다)
    func measure(_ s: String, bold size: CGFloat) -> CGSize {
        let key = "\(size)|\(s)"
        if let sz = sizes[key] { return sz }
        if sizes.count > 256 { sizes.removeAll() }
        let sz = NSAttributedString(string: s, attributes: [.font: bold(size)]).size()
        sizes[key] = sz
        return sz
    }

    /// 조판을 끝낸 한 줄. 색은 그릴 때 컨텍스트의 채우기 색을 쓴다 (파티클마다 투명도가 달라도 같은 줄을 쓴다)
    struct Line { let line: CTLine; let size: CGSize; let descent: CGFloat }
    private var lines: [String: Line] = [:]
    private let layout = NSLayoutManager()

    func line(_ s: String, bold size: CGFloat) -> Line {
        let key = "\(size)|\(s)"
        if let hit = lines[key] { return hit }
        if lines.count > 256 { lines.removeAll() }
        let str = NSAttributedString(string: s, attributes: [
            .font: bold(size), NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true])
        let ln = CTLineCreateWithAttributedString(str)
        // NSString 그리기와 같은 자리에 기준선을 둔다 (줄 높이와 기준선 높이를 반올림해서 쓴다)
        let sz = measure(s, bold: size)
        let hit = Line(line: ln, size: sz, descent: sz.height - layout.defaultBaselineOffset(for: bold(size)))
        lines[key] = hit
        return hit
    }

    /// 꾸밈까지 정해진 글자: 한 번 만들고 크기와 함께 둔다
    func laid(_ key: String, make: () -> NSAttributedString) -> (NSAttributedString, CGSize) {
        if let hit = strings[key] { return hit }
        if strings.count > 64 { strings.removeAll() }
        let str = make()
        let hit = (str, str.size())
        strings[key] = hit
        return hit
    }
}

final class PetView: NSView {
    weak var pet: Pet?
    override func draw(_ dirtyRect: NSRect) { pet?.draw() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pet?.mouseDown(event) }
    override func mouseDragged(with event: NSEvent) { pet?.mouseDragged(event) }
    override func mouseUp(with event: NSEvent) { pet?.mouseUp(event) }
    override func rightMouseDown(with event: NSEvent) {
        guard let menu = pet?.menu else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}

// MARK: - 펫

final class Pet: NSObject {
    let window: NSWindow
    let view: PetView
    let texts = TextCache()
    var menu: NSMenu?

    var origin: CGPoint = .zero
    var vel: CGPoint = .zero
    var facing: CGFloat = 1
    var state: PetState = .idle
    var stateTimer: CGFloat = 2
    var time: CGFloat = 0
    var squash: CGFloat = 0
    var blinkTimer: CGFloat = 3
    var blinking: CGFloat = 0
    var hunger: CGFloat = 0.3
    var followMouse = false
    var particles: [Particle] = []
    var zTimer: CGFloat = 0
    var message: String?
    var messageTimer: CGFloat = 0
    /// 확인(클릭)할 때까지 말풍선을 띄워 둘 회의
    var pendingMeeting: (title: String, start: Date)?

    // 키우기·생활 리듬
    var growth = Growth()
    var stretchOn = false            // 스트레칭 알림 (기본 꺼짐)
    var waterOn = false              // 물 마시기 알림 (기본 꺼짐)
    var lastGreetDay: String?        // 퇴근 인사를 한 날
    var chimeOn = true               // 시각 알림 (기본 켜짐, 간격은 look.chimeEvery)
    var lastChime: String?           // 마지막으로 알린 "yyyy-MM-dd HH:mm"
    var focusEnd: Date?              // 집중 모드 끝나는 시각
    var focusStart: Date?            // 집중 모드 시작한 시각 (중간에 끝내도 채운 25분만큼 햇빛을 준다)
    var focusDoneAt: Date?           // 마지막으로 집중을 마친 시각 (30분 안에 진화하면 라벤더가 잘 나온다)
    var chimedAt: Date?              // 마지막 시각 알림 (은방울꽃 종이 흔들린다)
    var activeSince: Date?           // 쉬지 않고 쓰기 시작한 시각
    var waterSince: Date?            // 물 마시기 알림: 화면 앞에 있기 시작한(또는 마지막으로 알린) 시각
    var nightNap = false             // 밤이라 스스로 잠든 상태
    var lastInteraction = Date()
    var isHidden = false
    var routineTimer: CGFloat = 0
    /// 테스트에서 바꿔 끼울 수 있는 시계와 '마지막 입력 후 지난 초'
    var clock: () -> Date = Date.init
    var leaveSoonDay: String?        // 퇴근 10분 전 알림을 한 날
    var overtime: Int?               // 야근 중이면 퇴근 시각에서 지난 분 (퇴근 30분 뒤부터, 화면 앞에 있을 때만)
    var overtimeDay: String?         // 야근 첫 인사를 한 날
    var overtimeHourSaid = 0         // 야근 몇 시간째까지 말했는지
    var paydayEve = false            // 내일이 월급 받는 날 (살짝 지친 얼굴)
    var dizzyTime: CGFloat = 0       // 세게 떨어진 뒤 어질어질한 동안
    var cheer: Eyes?                 // 쓰다듬어 준 뒤 잠깐 짓는 얼굴 (하트 눈·윙크·눈웃음)
    var cheerTime: CGFloat = 0
    var quirk: Quirk?                // 지금 짓고 있는 혼잣 표정
    var quirkLeft: CGFloat = 0
    var quirkCooldown: CGFloat = .random(in: 20...45)
    /// 쏘아 올릴 폭죽: left 초 뒤 top 에서 터진다 (마지막 rocketTime 초 동안 불꽃이 올라간다)
    var fireworks: [(left: CGFloat, launched: Bool, x: CGFloat, top: CGFloat, hue: CGFloat)] = []
    var vacation = false             // 오늘이 휴가인지 (updateScene에서 매초 갱신)
    var restDay = false              // 오늘이 쉬는 날(휴가·주말)인지
    /// 회사 알림을 쉬는지: 쉬는 날이거나 출근 모드를 껐을 때 (목마름·연속 기록은 restDay 만 본다)
    var offDuty: Bool { restDay || !look.workOn }
    /// 키 모양(stature)은 분·심은 날·햇빛 수가 바뀔 때만 다시 계산한다 (매 프레임 날짜 문자열을 쓰고 읽지 않도록)
    var sakuraClusterCache: [String: CGImage] = [:]   // 벚꽃 송이 그림 (sakuraCluster)
    private var statureMemo: (minute: Int, born: String?, sun: Int, value: CGFloat)?
    func currentStature() -> CGFloat {
        let now = clock()
        let minute = Int(now.timeIntervalSinceReferenceDate / 60)
        if let m = statureMemo, m.minute == minute, m.born == growth.born, m.sun == growth.sun { return m.value }
        let v = growth.stature(today: dayString(now))
        statureMemo = (minute, growth.born, growth.sun, v)
        return v
    }
    var idleSeconds: () -> TimeInterval = {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
    /// 오늘 남은 일정 (앱이 캘린더에서 채워 준다). nil 이면 캘린더 권한 없음
    var todaySchedule: () -> [(start: Date, title: String)]? = { nil }
    /// 숨겨진 동안 회의 알림이 오면 메뉴바 아이콘으로 알린다
    var onHiddenAlert: ((Bool) -> Void)?
    var pendingClick: DispatchWorkItem?

    // 마지막 잎새 되살아나기: revive 가 1 → 0 으로 줄며 마른 모습이 천천히 초록으로 돌아온다
    var revive: CGFloat = 0
    var reviveWilt: CGFloat = 0           // 되살아나기 직전의 마른 정도
    var garden = SavedState.loadGarden()          // 지금 키우지 않는 식물들 (종류별 기록)
    var kept = SavedState.loadKept()              // 도감 꽃을 꺼내 둔 동안 쉬고 있는 원래 식물 (nil 이면 꺼내 둔 꽃 없음)
    var plantTop = Config.plantHeight     // 식물 꼭대기 높이 (말풍선을 그 위에 띄운다)
    var lastTickWall: Date?               // 마지막 tick 의 시계 (잠자기 사이 흐른 시간을 재려고)
    var feedThirsty = true                // 물을 줄 때 목말랐는지 (과습 판단)
    var reviveLeaves: Int?                // 연출 중에는 잎 수를 그대로 보여 준다
    var reviveChange: Growth.Change?      // 연출이 끝나면 보여 줄 변화 (새 잎 등)

    // 모습: 꾸미기·계절·날씨·기념일, 혼자 놀기
    var look = Look.load()
    var weatherNow: WeatherNow?
    var scene = Scene()
    var lastSky: Sky?
    var pendingGift: Prop?                // 물 주기 연출이 끝나면 알려 줄 새 소품
    var antic: Antic?
    var anticLeft: CGFloat = 0
    var anticCooldown: CGFloat = .random(in: 40...90)
    var noteTimer: CGFloat = 0
    var ambientTimer: CGFloat = 1

    // 발표·화면 공유 중 자동 숨김
    var presenting: () -> Bool = { false }   // 앱이 창 목록을 보고 채워 준다
    var autoHidden = false                   // 자동으로 숨은 상태
    var autoHideSkip = false                 // 자동으로 숨은 동안 직접 꺼냈으면 이번엔 다시 숨지 않는다
    // 슬랙 새 메시지: nil 없음, "" 점(•), "3" 숫자
    var slackBadge: String?
    // 집중 뒤 햇빛 쬐기 연출, 터미널 실패 알림 뒤 시무룩
    var sunTime: CGFloat = 0
    var evolveTime: CGFloat = 0      // 진화 연출이 남은 시간
    var evolveSpan: CGFloat = 1.6    // 이번 진화 연출의 길이 (등급이 높을수록 길다)
    var evolveBloom: Bloom?          // 이번 진화로 핀 꽃 (등급별 연출을 고른다)
    var failTimer: CGFloat = 0
    // 배터리·CPU
    var battery: (level: Int, onAC: Bool)?
    var lowBatteryNotified = 0               // 마지막으로 알린 단계 (20, 10)
    var cpuBusy = false

    // 드래그
    var grabOffset: CGPoint = .zero
    var dragMoved = false
    var lastDragPos: CGPoint = .zero
    var lastDragTime: TimeInterval = 0
    var dragVel: CGPoint = .zero

    var cx: CGFloat { Config.windowSize.width / 2 }   // 창 안(그림 좌표)에서 화분 가운데
    var gy: CGFloat { Config.groundInView }           // 창 안(그림 좌표)에서 발 높이
    var scale: CGFloat { CGFloat(look.size) }
    var ox: CGFloat { cx * scale }                    // 화면에서 창 왼쪽 → 화분 가운데
    var oy: CGFloat { gy * scale }                    // 화면에서 창 아래 → 발
    /// 선반에 앉을 때 화면 위 끝에서 발까지 (그림 좌표). 식물과 짧은 말풍선이 들어갈 만큼
    static let shelfDrop: CGFloat = 175
    var userMoved = false     // 사용자가 옮겼으면 다음 착지 때 지내는 모니터를 새로 기억한다
    var dodge: CGFloat = 0    // 마우스를 피해 흐려진 정도 (0 ~ 1)
    var dodgeNear = false     // 지금 마우스를 피하는 중인지 (막 피하기 시작한 순간을 알려고)
    var bubbleRect: CGRect?   // 마지막으로 그린 말풍선 자리 (뷰 좌표)
    var backFade: CGFloat = 0     // 마우스가 잎새 창의 빈 자리에 있어 배경 장식(구름·별·노을·햇빛·파티클)이 흐려진 정도
    var backFadeOpen = false
    /// 사용자가 잡고 있거나 던져 날아가는 중이라 배경 장식(비·눈·꽃잎·구름·별·노을)을 걷어 둔 정도 (0 ~ 1).
    /// 배경은 창 좌표라 창째 움직이면 날씨가 화분에 붙어 다니는 것처럼 보인다. 스스로 폴짝 뛸 때는 그대로 둔다
    var heldFade: CGFloat = 0
    var thrown = false   // 사용자가 던지거나 옮겨서 날아가는 중 (공중이 아니게 되면 곧바로 풀린다)
    /// 지난 프레임에 15·20번이면 끊겨 보이는 장식(흩날리는 벚꽃잎, 꽃봉오리 둘레 반짝이, 능소화 떨어짐, 라벤더 향,
    /// 담쟁이 떨어지는 잎과 비·눈 오는 날 세찬 흔들림, 황금꽃 반짝임, 생일 촛불, 어질어질 도는 눈)을 그렸는지.
    /// 식물·생일 케이크·얼굴을 그리는 곳에서 켠다. 켜져 있으면 30번으로 그린다
    var drawnMotion = false
    var bubbleFade: CGFloat = 0   // 마우스가 말풍선 위에 있어 흐려진 정도 (0 ~ 1). 말풍선은 마우스를 뒤 창에 넘긴다
    var dodgeSide: CGFloat = 1   // 피하는 쪽 (+1 오른쪽, -1 왼쪽): 마우스 반대쪽
    var dodgeLastSaid: Date?     // 같은 말을 너무 자주 하지 않게
    var dodgeCount = 0           // 이번 실행에서 피한 횟수 (처음 몇 번은 만지는 방법도 알려 준다)
    var dodgeLine: String?       // 피하면서 한 말 (그 말풍선은 덜 흐리게 해서 읽히게)
    static let dodgeLines = ["이크!", "앗, 비킬게요!", "깜짝이야!", "후다닥~", "지나가세요~"]
    static let dodgeHint = "⌥ 누른 채로 오면 만질 수 있어요"

    override init() {
        let rect = NSRect(origin: .zero, size: Config.windowSize)
        window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        view = PetView(frame: rect)
        super.init()

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.alphaValue = CGFloat(look.opacity)
        applySize()
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = view
        view.pet = self

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        origin = CGPoint(x: screen.midX - ox, y: screen.minY + screen.height * 0.6)
        state = .airborne
        if let saved = SavedState.load() {
            restore(saved)
        } else {
            say("안녕! 나는 잎새야")
        }
        look.bestStreak = max(look.bestStreak, growth.streak)
        scene = Scene.at(clock(), weather: nil, birthday: look.birthday, payday: look.isPayday(clock()))
        if let home = homeScreen, !home.frame.contains(petCenter) { move(to: home, frac: look.screenFrac) }
        window.setFrameOrigin(origin)
        window.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensChanged()
        }

        startFrames(Pet.fastFrame)
    }

    // MARK: 프레임 속도: 움직일 때는 초당 60번, 가만히 있으면 30번, 비·눈만 내리면 20번, 숨만 쉬면 15번, 가려지면 쉰다

    static let fastFrame: CGFloat = 1.0 / 60   // 움직이는 중: 끊겨 보이지 않게
    static let calmFrame: CGFloat = 1.0 / 30   // 가만히 있거나 자는데 15·20번이면 끊겨 보일 때 (isStill 이 아니거나 빠른 파티클)
    /// 숨쉬기·잎 흔들림·느린 반짝임만 있을 때. 잎 끝이 한 프레임에 0.3pt 안팎만 움직여 15번이어도 끊겨 보이지 않는다.
    /// 그리는 데 드는 CPU 는 거의 프레임 수에 비례한다
    static let quietFrame: CGFloat = 1.0 / 15
    /// 비·눈 오는 날 가만히 있을 때. 빗줄기는 그만큼 꼬리를 늘려 이어 그리고(blurTime), 눈송이는 초당 28pt 이하라
    /// 한 프레임에 1.5pt 안쪽으로 움직인다
    static let weatherFrame: CGFloat = 1.0 / 20
    static let offFrame: CGFloat = 0.5         // 숨겼거나 다른 창에 완전히 가려짐: 시간만 흐르게
    /// 15번에서 한 프레임에 1pt 안 넘게 움직이는 파티클 (맑은 날 반짝이 ✦ 는 6pt/s)
    static let quietParticleSpeed: CGFloat = 12
    /// 20번에서 한 프레임에 1.5pt 안 넘게 움직이는 파티클 (눈송이 ❄ 18~28pt/s. 꼬리 달린 빗줄기는 빼고 센다)
    static let weatherParticleSpeed: CGFloat = 30
    /// 조용해진 뒤 이만큼 지나야 15·20번으로 내린다 (자꾸 오르내리지 않게)
    static let quietDelay: CFTimeInterval = 1.0
    /// 한 프레임에 2pt 넘게 움직이는 파티클(물방울·빠른 하트)은 30번이면 끊겨 보인다.
    /// 빗줄기는 꼬리를 늘려 그려서 빼고 센다 (Particle.tailed)
    static let fastParticleSpeed: CGFloat = 60
    /// 빠르게 그릴 까닭이 사라져도 잠깐은 60번을 이어 간다 (30·60번을 자꾸 오가지 않게)
    static let fastHold: CFTimeInterval = 0.6

    var frameTimer: Timer?
    var frameEvery: CGFloat = 0
    var lastFrameAt = CACurrentMediaTime()
    var fastUntil: CFTimeInterval = 0
    var quietFrom: CFTimeInterval = 0     // 이때부터 15·20번으로 그려도 된다
    var lastFrameMouse: CGPoint?

    func startFrames(_ every: CGFloat) {
        frameTimer?.invalidate()
        frameEvery = every
        let t = Timer(timeInterval: TimeInterval(every), repeats: true) { [weak self] _ in self?.frame() }
        t.tolerance = TimeInterval(every) * 0.1
        RunLoop.main.add(t, forMode: .common)
        frameTimer = t
    }

    /// 움직임이 생기면 다음 프레임을 기다리지 않고 곧바로 빠르게
    func wakeFrames() {
        let now = CACurrentMediaTime()
        fastUntil = max(fastUntil, now + Pet.fastHold)
        quietFrom = max(quietFrom, now + Pet.fastHold + Pet.quietDelay)
        guard frameTimer != nil, frameEvery > Pet.fastFrame else { return }
        startFrames(Pet.fastFrame)
    }

    func frame() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(0.5, max(0, now - lastFrameAt)))
        lastFrameAt = now
        tick(dt)
        let next = frameInterval(visible: !isHidden && window.occlusionState.contains(.visible))
        if abs(next - frameEvery) > 0.0001 { startFrames(next) }
    }

    /// 꼬리 달린 파티클이 초당 60번보다 한 프레임에 더 움직이는 시간 (60번이면 0, 30번이면 1/60초, 20번이면 1/30초).
    /// 이만큼 꼬리를 늘리면 느리게 그려도 띄엄띄엄 끊긴 점이 아니라 이어진 줄기로 보인다
    var blurTime: CGFloat { max(0, min(frameEvery, Pet.weatherFrame) - Pet.fastFrame) }

    /// 지금 몇 초마다 다시 그리면 충분한지. 움직이는 게 있으면 60번, 가만히 있으면 30번, 비·눈만 내리면 20번, 숨만 쉬면 15번
    func frameInterval(visible: Bool, mouse: CGPoint = NSEvent.mouseLocation,
                       now: CFTimeInterval = CACurrentMediaTime()) -> CGFloat {
        // 가까이서 마우스를 따라가는 눈동자는 15번이면 툭툭 끊긴다: 쳐다보는 거리 안에서 움직이면 30번으로.
        // 멀리 있는 마우스는 방향이 천천히 바뀌어 눈동자가 한 프레임에 0.3pt 남짓만 움직인다
        let near = mouseOffset(eyeY: Config.eyeY, mouse: mouse).map { hypot($0.x, $0.y) < Config.lookRadius } ?? false
        let mouseMoved = near && (lastFrameMouse.map { hypot(mouse.x - $0.x, mouse.y - $0.y) > 0.5 } ?? true)
        lastFrameMouse = mouse
        guard visible else { return Pet.offFrame }
        if needsFastFrames(mouse: mouse) { fastUntil = now + Pet.fastHold }
        let slow = slowFrame()
        if now < fastUntil || mouseMoved || slow == nil { quietFrom = max(quietFrom, now + Pet.quietDelay) }
        if now < fastUntil { return Pet.fastFrame }
        guard now >= quietFrom, let slow else { return Pet.calmFrame }
        return slow
    }

    /// 30번보다 느리게 그려도 되면 그 간격 (숨만 쉬면 15번, 비·눈만 내리면 20번). 아니면 nil
    func slowFrame() -> CGFloat? {
        if isQuiet() { return Pet.quietFrame }
        if isWeatherCalm() { return Pet.weatherFrame }
        return nil
    }

    /// 가만히 있거나 자면서 빠른 몸짓·장식이 없는지 (15·20번 공통).
    /// 혼자 놀기 몸짓, CPU 바쁠 때 바들바들, 햇빛 쬐기, 진화 반짝이, 나비, 종 흔들림, 빠르게 움직이는 장식(drawnMotion: 식물 장식·생일 촛불·어질어질 눈)이
    /// 있으면 30번으로 그린다
    func isStill() -> Bool {
        guard state == .idle || state == .sleeping else { return false }
        if antic != nil || cpuBusy || sunTime > 0 || evolveTime > 0 || drawnMotion { return false }
        if look.has(.butterfly) { return false }
        if let at = chimedAt, clock().timeIntervalSince(at) < 6 { return false }
        return true
    }

    /// 15번으로 그려도 되는 때: 숨쉬기·잎 흔들림·느린 반짝임만 있을 때
    /// (눈 깜빡임은 감은 눈을 0.13초 보이는 것이라 15번이어도 두 프레임으로 보인다).
    /// 비·눈 오는 날이거나 초당 12pt 넘는 파티클(빗줄기·눈송이·z·음표)이 있으면 아니다
    func isQuiet() -> Bool {
        guard isStill(), scene.sky != .rain, scene.sky != .snow else { return false }
        let limit = pow(Pet.quietParticleSpeed / max(1, scale), 2)   // 크게 키우면 화면에서 그만큼 빨라진다
        return !particles.contains { $0.vel.x * $0.vel.x + $0.vel.y * $0.vel.y > limit }
    }

    /// 20번으로 그려도 되는 때: 가만히 있는데 비·눈만 내릴 때. 빗줄기는 꼬리로 이어 그리니 빠르기를 따지지 않고,
    /// 다른 파티클은 초당 30pt 이하여야 한다 (z 는 31pt/s 라 30번)
    func isWeatherCalm() -> Bool {
        guard isStill() else { return false }
        let limit = pow(Pet.weatherParticleSpeed / max(1, scale), 2)   // 크게(1.25배) 키우면 빠른 눈송이는 30번으로
        return !particles.contains { !Particle.tailed.contains($0.text) && $0.vel.x * $0.vel.x + $0.vel.y * $0.vel.y > limit }
    }

    /// 60번으로 그려야 하는 움직임: 동작 중, 말풍선, 마우스가 가까이 (쳐다보기·흐려지기), 튀어 오른 뒤 출렁임,
    /// 되살아나기, 잡거나 던질 때 배경 걷기·되돌리기(heldFade), 폭죽, 빠른 파티클.
    /// 숨쉬기·흔들림·눈 깜빡임·느린 눈송이·꽃잎·반짝임, 꼬리 달린 빗줄기는 30번으로 충분하다 (더 낮출지는 slowFrame 이 본다)
    func needsFastFrames(mouse: CGPoint = NSEvent.mouseLocation) -> Bool {
        if state != .idle && state != .sleeping { return true }
        if message != nil || revive > 0 || abs(squash) > 0.005 { return true }
        // 창 위에 오면 배경·말풍선이 흐려진다: 들어오기 직전부터 빠르게 (멀리서 쳐다보는 눈동자는 30번으로 충분)
        if window.frame.insetBy(dx: -40, dy: -40).contains(mouse) { return true }
        if dodge > 0.005 || backFade > 0 || bubbleFade > 0 || heldFade > 0 || !fireworks.isEmpty { return true }
        let limit = Pet.fastParticleSpeed * Pet.fastParticleSpeed
        return particles.contains { !Particle.tailed.contains($0.text) && $0.vel.x * $0.vel.x + $0.vel.y * $0.vel.y > limit }
    }

    // MARK: 화면 경계

    /// 화면에서 화분 바로 위 한 점 (어느 모니터에 있는지 볼 때 쓴다)
    var petCenter: CGPoint { CGPoint(x: origin.x + ox, y: origin.y + oy + 30 * scale) }
    var currentScreen: NSRect {
        let center = petCenter
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }
    var groundY: CGFloat { ground(on: currentScreen) }
    func ground(on f: NSRect) -> CGFloat {
        look.home == .shelf ? f.maxY - Pet.shelfDrop * scale - oy : f.minY - oy
    }
    var minX: CGFloat { currentScreen.minX - ox + 40 * scale }
    var maxX: CGFloat { currentScreen.maxX - ox - 40 * scale }

    // MARK: 크기·사는 곳·모니터

    /// 창은 배율만큼 키우고, 그림은 원래 좌표 그대로 그린다 (뷰 bounds 가 배율을 맡는다)
    func applySize() {
        let size = CGSize(width: Config.windowSize.width * scale, height: Config.windowSize.height * scale)
        window.setContentSize(size)
        view.frame = NSRect(origin: .zero, size: size)
        view.bounds = NSRect(origin: .zero, size: Config.windowSize)
        view.needsDisplay = true
    }

    /// 크기를 바꿔도 발 자리는 그대로
    func setSize(_ v: Double) {
        let foot = CGPoint(x: origin.x + ox, y: origin.y + oy)
        look.size = Look.clampSize(v)
        applySize()
        origin = CGPoint(x: foot.x - ox, y: foot.y - oy)
        if state != .airborne, state != .dragging { origin.y = groundY }
        window.setFrameOrigin(origin)
    }

    /// 바닥 ↔ 선반. 선반으로 갈 땐 오른쪽 위 구석으로 둥실 올라가고, 바닥으로 갈 땐 떨어진다
    func setHome(_ h: Look.Home) {
        look.home = h
        if h == .shelf {
            let f = currentScreen
            origin.x = min(maxX, max(minX, f.minX + f.width * 0.92 - ox))
            say("위쪽 선반으로 올라갈게요 🎈")
        } else {
            say("바닥으로 내려갈게요")
        }
        vel = .zero
        state = .airborne
        userMoved = true
        thrown = true
    }

    static func displayID(_ s: NSScreen) -> UInt32? {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
    var homeScreen: NSScreen? {
        guard let id = look.screenID else { return nil }
        return NSScreen.screens.first { Pet.displayID($0) == id }
    }
    var screenNow: NSScreen? { NSScreen.screens.first { $0.frame.contains(petCenter) } }

    /// 지금 있는 모니터와 그 안의 가로 자리를 기억한다
    func rememberScreen() {
        guard let s = screenNow ?? NSScreen.main else { return }
        look.screenID = Pet.displayID(s)
        let f = s.visibleFrame
        look.screenFrac = Double(min(1, max(0, (origin.x + ox - f.minX) / max(1, f.width))))
    }

    /// 그 모니터의 바닥(또는 선반)으로 옮긴다. frac 이 없으면 바닥은 가운데, 선반은 오른쪽 구석
    func move(to s: NSScreen, frac: Double?) {
        let f = s.visibleFrame
        let k = CGFloat(frac ?? (look.home == .shelf ? 0.92 : 0.5))
        origin = CGPoint(x: f.minX + f.width * k - ox, y: f.minY)   // 먼저 그 화면 안으로 넣어야 경계가 그 화면 기준이 된다
        origin.x = min(maxX, max(minX, origin.x))
        origin.y = ground(on: f)
        vel = .zero
        if state == .airborne || state == .dragging || state == .walking { set(.idle, for: 1) }
        window.setFrameOrigin(origin)
    }

    /// 모니터를 꽂거나 빼거나 해상도를 바꾸면: 지내던 모니터가 있으면 그리로, 화면 밖이면 메인 화면으로
    func screensChanged() {
        if let home = homeScreen {
            if !home.frame.contains(petCenter) { move(to: home, frac: look.screenFrac); return }
        } else if screenNow == nil, let main = NSScreen.main {
            move(to: main, frac: nil)
            return
        }
        if state == .idle || state == .sleeping || state == .happy || state == .drinking { origin.y = groundY }
    }

    /// 잡고 있거나 던져서(옮겨서) 날아가는 동안: 배경 장식을 금방 걷고, 내려앉으면 천천히 다시 보인다.
    /// 던진 뒤 날아가는 중은 thrown 으로 가린다. userMoved 는 공중에서 물 주기·화면 옮기기로 착지 없이 끝나면 남아 있어
    /// 다음에 스스로 폴짝 뛸 때 배경이 사라지므로 쓰지 않는다 (기뻐서 폴짝 뛸 때는 걷지 않는다)
    var isHeld: Bool { state == .dragging || (state == .airborne && thrown) }
    func heldStep(_ dt: CGFloat) {
        if state != .airborne { thrown = false }
        let held = isHeld
        heldFade += ((held ? 1 : 0) - heldFade) * min(1, dt * (held ? 14 : 4))
        if held, heldFade > 0.99 { heldFade = 1 }
        if !held, heldFade < 0.01 { heldFade = 0 }
    }

    /// 마우스가 잎새 위로 오면 흐려지고 클릭은 뒤 창으로 넘어간다. ⌥ 를 누르고 있으면 평소처럼 만질 수 있다
    func dodgeStep(_ dt: CGFloat, mouse: CGPoint = NSEvent.mouseLocation,
                   option: Bool = NSEvent.modifierFlags.contains(.option)) {
        let s = scale
        let body = CGRect(x: origin.x + (cx - 62) * s, y: origin.y + (gy - 8) * s,
                          width: 124 * s, height: (plantTop + 28) * s).insetBy(dx: -14, dy: -14)
        let near = look.dodgeOn && !isHidden && state != .dragging && !option && body.contains(mouse)
        // 화분·식물 위가 아니면 (말풍선 포함) 마우스를 뒤 창(전체 화면 슬랙 등)에 그대로 넘긴다
        let solid = state == .dragging || hitsPet(mouse)
        let overBubble = !solid && message != nil && bubbleScreenRect.map { $0.contains(mouse) } == true
        bubbleFade += ((overBubble ? 1 : 0) - bubbleFade) * min(1, dt * 10)
        if !overBubble, bubbleFade < 0.01 { bubbleFade = 0 }
        let overBack = !solid && !isHidden && window.frame.contains(mouse)
        backFade += ((overBack ? 1 : 0) - backFade) * min(1, dt * 10)
        if !overBack, backFade < 0.01 { backFade = 0 }
        if near, !dodgeNear { startDodge(mouse: mouse) }
        dodgeNear = near
        dodge += ((near ? 1 : 0) - dodge) * min(1, dt * 7)
        if !look.dodgeOn, dodge < 0.001 { dodge = 0 }
        // 피하면서 한 말이 떠 있는 동안은 말풍선이 읽히게 덜 흐려진다
        let talking = dodgeLine != nil && message == dodgeLine
        if !talking { dodgeLine = nil }
        let a = CGFloat(look.opacity) * (1 - (talking ? 0.35 : 0.78) * dodge)
        if abs(window.alphaValue - a) > 0.002 { window.alphaValue = a }
        let pass = near || !solid
        if window.ignoresMouseEvents != pass { window.ignoresMouseEvents = pass }
    }

    /// 마우스(화면 좌표)가 화분·식물 위에 있는지. 여기서만 잎새가 마우스를 받는다
    func hitsPet(_ mouse: CGPoint) -> Bool {
        let s = scale
        let body = CGRect(x: origin.x + (cx - 62) * s, y: origin.y + (gy - 8) * s,
                          width: 124 * s, height: (plantTop + 28) * s)
        return body.contains(mouse)
    }

    /// 말풍선 자리 (화면 좌표)
    var bubbleScreenRect: CGRect? {
        guard let b = bubbleRect else { return nil }
        let s = scale
        return CGRect(x: origin.x + b.minX * s, y: origin.y + b.minY * s, width: b.width * s, height: b.height * s)
    }

    /// 막 피하기 시작: 마우스 반대쪽으로 몸을 빼고, 놀란 표정에 "!" 를 띄우고, 가끔 한마디 (처음 몇 번은 만지는 방법도)
    func startDodge(mouse: CGPoint) {
        dodgeSide = mouse.x > origin.x + ox ? -1 : 1
        guard state != .sleeping else { return }        // 자는 중이면 조용히 흐려지기만
        facing = -dodgeSide                              // 놀라서 마우스 쪽을 본다
        squash = -0.18
        particles.append(Particle(
            pos: CGPoint(x: cx - dodgeSide * 26, y: gy + min(plantTop, 150) + 8),
            vel: CGPoint(x: -dodgeSide * 10, y: 34), life: 0.7, maxLife: 0.7,
            text: "!", color: Config.alertColor, size: 18))
        let now = clock()
        guard pendingMeeting == nil, dodgeLastSaid.map({ now.timeIntervalSince($0) >= 8 }) ?? true else { return }
        dodgeLastSaid = now
        dodgeCount += 1
        let word = Pet.dodgeLines.randomElement()!
        let line = dodgeCount <= 3 || dodgeCount % 4 == 0 ? "\(word)\n\(Pet.dodgeHint)" : word
        say(line, duration: line.contains("\n") ? 3.2 : 1.6)
        dodgeLine = line
    }

    // MARK: 저장/복원

    var saveTimer: CGFloat = 5

    func restore(_ saved: SavedState) {
        // 꺼져 있던 동안에도 배는 고파진다
        let back = Date()
        let off = max(0, back.timeIntervalSince(saved.savedAt))
        let away = CGFloat(max(0, off - look.restSeconds(from: saved.savedAt, to: back)))
        hunger = min(1, max(0, saved.hunger) + away * Config.hungerPerSecond * saved.growth.species.thirstRate)
        followMouse = saved.followMouse
        growth = saved.growth
        stretchOn = saved.stretchOn
        waterOn = saved.waterOn
        lastGreetDay = saved.lastGreetDay
        chimeOn = saved.chimeOn

        // 저장된 자리가 지금 연결된 화면 안이면 그 화면 바닥에, 아니면 메인 화면 가운데로 떨어진다
        let spot = CGPoint(x: saved.x + ox, y: saved.y + oy + 30 * scale)
        if NSScreen.screens.contains(where: { $0.frame.contains(spot) }) {
            origin = CGPoint(x: saved.x, y: saved.y)
            origin.y = groundY
            if saved.sleeping {
                set(.sleeping, for: .infinity)
                nightNap = true
                return
            }
            set(.idle, for: .infinity)
        }

        if hunger > 0.75 {
            say(Lines.hungry.randomElement()!)
        } else if away > 3600 {
            say("보고 싶었어!")
        } else {
            say("다시 왔어!")
        }
    }

    func saveState() {
        // 지내는 모니터 위에 있으면 가로 자리를 새로 기억한다 (처음이면 지금 모니터를 기억)
        if look.screenID == nil || (homeScreen.map { $0.frame.contains(petCenter) } ?? false), state != .dragging {
            rememberScreen()
        }
        // 공중에 있어도 지금 화면의 바닥 높이로 저장한다
        SavedState(x: origin.x, y: groundY, hunger: hunger, followMouse: followMouse,
                   sleeping: state == .sleeping, savedAt: Date(), growth: growth, stretchOn: stretchOn,
                   waterOn: waterOn, lastGreetDay: lastGreetDay, chimeOn: chimeOn).save()
        look.save()
    }

    // MARK: 행동

    func say(_ text: String, duration: CGFloat = 4.5) {
        guard pendingMeeting == nil else { return }   // 회의 알림이 떠 있으면 가리지 않는다
        message = text
        messageTimer = duration
        wakeFrames()
    }

    func set(_ s: PetState, for duration: CGFloat) {
        state = s
        stateTimer = duration
        wakeFrames()
    }

    func jump(height: CGFloat) {
        vel.y = height
        vel.x = state == .walking ? vel.x : 0
        squash = -0.25
        state = .airborne
        wakeFrames()
    }

    /// 달린 열매를 모두 딴다 (잎새 클릭, 메뉴의 열매 따기)
    func harvestFruit() {
        guard growth.fruit > 0 else { return }
        lastInteraction = clock()
        nightNap = false
        let n = growth.harvest()
        say("\(growth.bloom == .strawberry ? "🍓" : "🧺") \(growth.fruitName) \(n)개 수확!\n지금까지 \(growth.harvests)개 땄어요", duration: 6)
        for _ in 0..<4 { spawnHeart() }
        if growth.bloom == .dandelion { blowFluff() }
        if growth.bloom == .balsam { popSeeds() }
        jump(height: 300)
        saveState()
    }

    func pet() {
        lastInteraction = clock()
        if let link = pendingLink, pendingMeeting == nil, message == link.message {
            pendingLink = nil
            openURL(link.url)
            say("열어 드렸어요!", duration: 2)
            return
        }
        if growth.fruit > 0, pendingMeeting == nil, state != .sleeping { harvestFruit(); return }
        if pendingMeeting != nil {
            // 회의 알림 확인
            pendingMeeting = nil
            say("확인! 회의 잘 다녀와요~")
            for _ in 0..<3 { spawnHeart() }
            return
        }
        if state == .sleeping {
            say("으음… 깼잖아!")
            set(.idle, for: 2)
            nightNap = false
            return
        }
        if let h = scene.holiday, h == .payday || h == .birthday, look.decorOn, hunger <= 0.75 {
            if h == .payday { spawnCoins() } else { for _ in 0..<3 { spawnHeart() } }
            if fireworks.isEmpty { launchFireworks(1) }   // 연달아 눌러도 한 발씩
            cheerUp()
            say(Pet.freshLine(h == .payday ? Lines.payday : Lines.birthday, after: message))
            jump(height: 420)
            return
        }
        for _ in 0..<3 { spawnHeart() }
        if hunger <= 0.75 { cheerUp() }
        say(hunger > 0.75 ? Lines.hungry.randomElement()! : Lines.pet.randomElement()!)
        jump(height: 420)
    }

    /// 회의 알림: 자고 있어도 깨서 폴짝 뛰며 말풍선으로 알린다
    func announceMeeting(title: String, start: Date) {
        if state == .sleeping || state == .dragging { set(.idle, for: .infinity) }
        cheer = nil; cheerTime = 0; quirk = nil   // 회의 알림 얼굴이 먼저
        pendingMeeting = (title, start)
        message = meetingText()
        messageTimer = 1
        nightNap = false
        if isHidden {
            onHiddenAlert?(true)   // 발표·화면 공유 중이면 펫 대신 메뉴바로만 알린다
            return
        }
        if state != .airborne { origin.y = groundY; jump(height: 380) }
    }

    /// 집중 모드·숨김 중에는 스스로 말을 걸지 않는다 (회의 알림만 예외)
    var canChat: Bool { focusEnd == nil && !isHidden && pendingMeeting == nil }

    // MARK: 말풍선 링크

    var pendingLink: (message: String, url: URL)?   // 이 말풍선이 떠 있을 때 누르면 링크를 연다 (슬랙 열기 등)
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }

    // MARK: 집중 모드

    static let focusChoices = [25, 50, 75]
    /// 알 수 없는 값이면 25분으로
    static func focusStep(_ minutes: Int) -> Int { focusChoices.contains(minutes) ? minutes : 25 }

    func startFocus() {
        let m = Pet.focusStep(look.focusMinutes)
        let now = clock()
        focusStart = now
        focusEnd = now.addingTimeInterval(TimeInterval(m * 60))
        say("🎯 \(m)분 집중! 조용히 있을게요\n끝나면 ☀️ 햇빛 \(m / 25)개 받아요")
    }

    /// 중간에 끝내기: 다 채운 25분만큼은 햇빛을 준다
    func stopFocus() {
        let units = focusStart.map { Int(clock().timeIntervalSince($0) / Config.focusUnit) } ?? 0
        focusEnd = nil
        focusStart = nil
        if units > 0 { giveSun(units, done: false) } else { say("집중 끝~ 수고했어요") }
    }

    /// 집중 25분마다 햇빛 하나. 여러 개면 그중 큰 변화(꽃 > 새 잎)를 말하고, 쉬는 시간은 25분마다 5분
    func giveSun(_ units: Int, done: Bool) {
        sunTime = Config.sunDuration
        focusDoneAt = clock()
        var best: Growth.Change?
        let today = dayString(clock())
        for _ in 0..<units {
            if let c = growth.sunned(today: today), best != .bloomed { best = c }
        }
        let got = units > 1 ? "햇빛 \(units)개" : "햇빛"
        let rest = "\n\(units * 5)분 쉬었다 해요"
        switch best {
        case .newLeaf?:
            let ahead = growth.species == .sprout && growth.bloom == nil ? "\n꽃봉오리까지 \(growth.budDays)/5" : ""
            say("☀️ \(got) 듬뿍! 새 잎이 났어요" + ahead + rest, duration: 10); for _ in 0..<4 { spawnHeart() }
        case .budSun?: say("☀️ \(got) 듬뿍! 꽃봉오리가 하루 당겨졌어요\n꽃봉오리까지 \(growth.budDays)/5" + rest, duration: 10); for _ in 0..<4 { spawnHeart() }
        case .bloomed?: say("☀️ \(got) 듬뿍! " + (growth.isBud ? "꽃봉오리가 맺혔어요 ✨" : "꽃이 피었어요 🌸") + rest, duration: 10); for _ in 0..<5 { spawnHeart() }
        default: say("🎯 집중 끝! \(got) 받았어요 ☀️ \(growth.sun % 4)/4" + rest, duration: 10)
        }
        if done {
            if state == .idle { jump(height: 300) }
        }
    }

    var focusMinutesLeft: Int? {
        guard let end = focusEnd else { return nil }
        return max(0, Int(ceil(end.timeIntervalSince(clock()) / 60)))
    }

    // MARK: 오늘 일정

    func showToday() {
        lastInteraction = clock()
        guard pendingMeeting == nil else { return }
        guard let events = todaySchedule() else {
            say("📋 캘린더 접근을 허용해 주세요", duration: 6)
            return
        }
        if events.isEmpty {
            say("📋 오늘 남은 회의가 없어요 🎉", duration: 6)
            return
        }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        var lines = events.prefix(4).map { e in
            "\(f.string(from: e.start))  \(e.title.count > 14 ? String(e.title.prefix(14)) + "…" : e.title)"
        }
        if events.count > 4 { lines.append("외 \(events.count - 4)개") }
        say("📋 오늘 남은 회의\n" + lines.joined(separator: "\n"), duration: 10)
    }

    // MARK: 숨기기

    /// ⌥⌘L·메뉴로 직접 숨기기/보이기. 자동으로 숨은 동안 꺼내면 이번 발표가 끝날 때까지 다시 숨지 않는다
    func toggleHiddenByUser() {
        if autoHidden {
            autoHidden = false
            autoHideSkip = true
        }
        setHidden(!isHidden)
    }

    func setHidden(_ hidden: Bool) {
        isHidden = hidden
        if hidden {
            window.orderOut(nil)
        } else {
            window.orderFrontRegardless()
            wakeFrames()
            onHiddenAlert?(false)
        }
    }

    // MARK: 생활 리듬 (1초마다)

    static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    func dayString(_ d: Date) -> String { Pet.dayFormat.string(from: d) }
    /// "yyyy-MM-dd" 두 날 사이의 날 수
    static func daysBetween(_ a: String, _ b: String) -> Int {
        guard let x = dayFormat.date(from: a), let y = dayFormat.date(from: b) else { return 0 }
        return Calendar.current.dateComponents([.day], from: x, to: y).day ?? 0
    }

    static let chimeChoices = [10, 15, 30, 60]
    /// 알 수 없는 값이면 30분으로
    static func chimeStep(_ every: Int) -> Int { chimeChoices.contains(every) ? every : 30 }
    static func chimeLabel(_ every: Int) -> String { every == 60 ? "1시간" : "\(every)분" }

    static let waterChoices = [60, 90, 120]
    /// 알 수 없는 값이면 1시간으로
    static func waterStep(_ every: Int) -> Int { waterChoices.contains(every) ? every : 60 }
    static func waterLabel(_ every: Int) -> String {
        every % 60 == 0 ? "\(every / 60)시간" : every > 60 ? "\(every / 60)시간 \(every % 60)분" : "\(every)분"
    }

    /// 24시간제: 14시 30분 → "14시 30분", 0시 → "0시"
    /// 말로 읽는 시각: "오후 3시", "오전 9시 30분", "낮 12시", "밤 12시"
    static func koreanTime(hour: Int, minute: Int) -> String {
        let h = hour % 24
        let part = h == 0 ? "밤" : h == 12 ? "낮" : h < 12 ? "오전" : "오후"
        let h12 = h % 12 == 0 ? 12 : h % 12
        return minute == 0 ? "\(part) \(h12)시" : "\(part) \(h12)시 \(minute)분"
    }
    /// 시각 알림 문장: "오후 3시예요", "오후 2시 30분이에요" (받침에 맞춰)
    static let overtimeGrace = 30              // 퇴근 뒤 이만큼(분)은 정리 시간으로 봐준다
    static let overtimeAway: TimeInterval = 10 * 60   // 이만큼 입력이 없으면 자리를 떴다고 본다

    /// 야근 중이면 퇴근 시각에서 지난 분. 자정을 넘겨 밤샘(아침 7시 전)도 이어서 센다
    static func overtimeMinutes(nowMin: Int, offWork: Int, workdayToday: Bool, workdayYesterday: Bool, idle: TimeInterval) -> Int? {
        guard idle < overtimeAway else { return nil }
        var past: Int?
        if workdayToday, nowMin >= offWork { past = nowMin - offWork }
        else if workdayYesterday, nowMin < Config.nightEnd * 60 { past = nowMin + 1440 - offWork }
        guard let p = past, p >= overtimeGrace else { return nil }
        return p
    }

    /// "1:05" 처럼 야근 시간 표
    static func overtimeLabel(_ minutes: Int) -> String { "🌙 야근 \(minutes / 60):" + String(format: "%02d", minutes % 60) }

    static let overtimeLines = [
        "🌙 야근 %d시간째…\n저도 같이 버틸게요",
        "☕ 커피 한 잔 할까요?\n야근 %d시간째예요",
        "😪 야근 %d시간째…\n내일 일은 내일의 나에게!",
        "🍜 야근 %d시간째\n저녁은 먹었어요?",
    ]

    static func chimeText(hour: Int, minute: Int) -> String {
        let t = koreanTime(hour: hour, minute: minute)
        return "🕐 " + t + (Korean.hasBatchim(t) ? "이에요" : "예요")
    }

    func routine() {
        let now = clock()
        let hour = Calendar.current.component(.hour, from: now)
        updateScene(now)
        if pendingLink != nil, message != pendingLink?.message { pendingLink = nil }   // 말풍선이 사라지면 링크도

        // 집중 모드 끝
        if let end = focusEnd, now >= end {
            let units = focusStart.map { Int((end.timeIntervalSince($0) / Config.focusUnit).rounded()) } ?? 1
            focusEnd = nil
            focusStart = nil
            giveSun(max(1, units), done: true)
        }

        // 발표·화면 공유·전체화면이면 숨고, 끝나면 돌아온다
        let showing = presenting()
        if look.autoHideOn, showing, !autoHidden, !autoHideSkip, !isHidden {
            autoHidden = true
            setHidden(true)
        }
        if !showing {
            autoHideSkip = false
            if autoHidden {
                autoHidden = false
                if isHidden { setHidden(false) }
            }
        }

        // 스트레칭: 입력이 5분 넘게 없으면 쉰 걸로 보고 다시 센다
        if idleSeconds() >= Config.breakIdle {
            activeSince = nil
        } else if activeSince == nil {
            activeSince = now
        } else if let since = activeSince, now.timeIntervalSince(since) >= Config.stretchAfter, stretchOn, canChat, !offDuty {
            say("🧘 1시간 넘게 일했어요\n스트레칭 하자!", duration: 10)
            activeSince = now
        }

        // 시각 알림: 정한 간격(10·15·30·60분)마다 한 번씩. 조용해야 할 때는 그 회차를 건너뛴다
        let minute = Calendar.current.component(.minute, from: now)
        let today = dayString(now)
        let slot = "\(today) \(hour):\(minute)"
        if minute % Pet.chimeStep(look.chimeEvery) == 0, lastChime != slot {
            lastChime = slot
            let night = hour >= Config.nightStart || hour < Config.nightEnd
            if chimeOn, canChat, !night, !offDuty, state != .sleeping {
                say(Pet.chimeText(hour: hour, minute: minute), duration: 5)
                chimedAt = now
            }
        }

        // 휴가 인사: 다녀오면 반기고, 휴가 전날 퇴근길엔 배웅한다
        if let end = look.vacationEnd, today > end, look.vacationNote != "back:\(end)", !offDuty, canChat, state != .sleeping, hour >= Config.nightEnd {
            look.vacationNote = "back:\(end)"   // 기간은 남겨 둔다: 오늘 물을 줄 때 연속 기록이 휴가를 건너뛴다
            look.save()
            say("🏖 휴가 잘 다녀오셨어요?\n보고 싶었어요!", duration: 10)
            jump(height: 380)
        }
        // 내일부터 쉬는 날이면 퇴근 인사로 배웅한다. 주말 바로 뒤에 휴가가 붙으면 휴가로 본다
        let cal = Calendar.current
        let tomorrow = dayString(cal.date(byAdding: .day, value: 1, to: now) ?? now)
        var nextWork = cal.date(byAdding: .day, value: 1, to: now) ?? now
        for _ in 0..<7 where look.weekendOff && look.isWeekend(dayString(nextWork)) && !look.onVacation(dayString(nextWork)) {
            nextWork = cal.date(byAdding: .day, value: 1, to: nextWork) ?? nextWork
        }
        let leavingTomorrow = !offDuty && look.onVacation(dayString(nextWork))
        let weekendTomorrow = !offDuty && look.isRest(tomorrow)

        // 퇴근 10분 전: 하루 한 번, 그 10분 사이에만
        let leaveAt = look.offWork
        let nowMin = hour * 60 + minute
        if nowMin >= leaveAt - 10, nowMin < leaveAt, leaveSoonDay != today, canChat, !offDuty, state != .sleeping {
            leaveSoonDay = today
            say("🎒 퇴근 10분 전이에요!\n슬슬 정리해요", duration: 8)
        }

        // 퇴근 인사: 하루 한 번 (휴가 중엔 쉬고, 휴가 전날엔 배웅)
        // 밤 시작 전까지, 늦게 퇴근하는 날도 적어도 1시간은 기다려 준다
        if nowMin >= leaveAt, nowMin < max(Config.nightStart * 60, leaveAt + 60), lastGreetDay != today, canChat, !offDuty {
            lastGreetDay = today
            if leavingTomorrow, let end = look.vacationEnd {
                look.vacationNote = "bye:\(end)"
                look.save()
                say(look.onVacation(tomorrow) ? "🏖 내일부터 휴가!\n잘 다녀와요, 물 걱정은 마요" : "🏖 주말 지나면 휴가!\n푹 쉬다 와요, 물 걱정은 마요", duration: 10)
            } else if look.isPayday(now) {
                say(weekendTomorrow ? "🍗 월급날에 주말까지!\n맛있는 거 먹고 푹 쉬어요" : "🍗 오늘은 월급날!\n맛있는 거 먹으러 가요", duration: 10)
                if look.decorOn { spawnCoins(); launchFireworks(2) }
            } else if weekendTomorrow {
                say("🌙 한 주 수고했어요!\n주말 잘 보내요", duration: 8)
            } else {
                say("🌙 오늘도 수고했어요!", duration: 8)
            }
        }

        // 야근: 퇴근 30분이 지났는데 화면 앞에 있으면 피곤한 얼굴로 곁을 지킨다
        let yesterday = dayString(cal.date(byAdding: .day, value: -1, to: now) ?? now)
        let wasOvertime = overtime != nil
        overtime = Pet.overtimeMinutes(nowMin: nowMin, offWork: leaveAt, workdayToday: !offDuty,
                                       workdayYesterday: look.workOn && !look.isRest(yesterday), idle: idleSeconds())
        if let ot = overtime, state != .sleeping, canChat {
            let otDay = nowMin < leaveAt ? yesterday : today     // 자정을 넘긴 밤샘은 전날 야근으로 센다
            if overtimeDay != otDay {
                overtimeDay = otDay
                overtimeHourSaid = ot / 60
                say("🌙 퇴근 시간이 지났어요…\n오늘은 야근이에요? 같이 있을게요", duration: 8)
            } else if ot / 60 > overtimeHourSaid {
                overtimeHourSaid = ot / 60
                say(String(format: Pet.overtimeLines.randomElement()!, ot / 60), duration: 8)
            }
        }
        if wasOvertime != (overtime != nil) { view.needsDisplay = true }

        // 밤에는 한동안 아무도 안 건드리면 졸고, 아침이 되면 깬다 (야근 중엔 같이 깨어 있는다)
        let night = hour >= Config.nightStart || hour < Config.nightEnd
        if night, overtime == nil, state == .idle, pendingMeeting == nil, !followMouse,
           now.timeIntervalSince(lastInteraction) >= Config.napAfterIdle {
            set(.sleeping, for: .infinity)
            nightNap = true
        } else if !night, nightNap {
            nightNap = false
            if state == .sleeping {
                set(.idle, for: .infinity)
                say("☀️ 좋은 아침!")
            }
        }

        // 히든 꽃봉오리: 진화하지 않고 꽃봉오리를 사흘 지켜보면 도감에 들어온다
        if growth.isBud, let since = growth.budSince, Pet.daysBetween(since, today) >= 3, Dex.load()[Bloom.bud.rawValue] == nil,
           canChat, message == nil, !night, state != .sleeping {
            _ = Dex.add(.bud, day: today)
            growth.budDay = today
            saveState()
            evolveBurst(.bud)
            say("✨ 꽃봉오리를 사흘이나 지켜봐 줬네요!\n🔒 히든 꽃 '꽃봉오리'가 도감에 들어왔어요 · \(Dex.countLine(Dex.load()))", duration: 10)
        }

        // 꽃봉오리: 진화하자고 하루 한 번 조른다
        if growth.isBud, growth.budDay != today, canChat, message == nil, !night, state != .sleeping {
            growth.budDay = today
            say("✨ 꽃봉오리가 터질 것 같아요!\n🪴 내 화분에서 진화할 수 있어요", duration: 8)
        }

        // 물 마시기: 화면 앞에 있는 동안 정한 간격(1시간·1시간 30분·2시간)마다. 20분 넘게 자리를 비우면 다시 센다
        // (다른 알림이 먼저 말하도록 맨 끝에서 보고, 말풍선이 떠 있으면 사라진 뒤에 알린다)
        if !waterOn || idleSeconds() >= Config.waterBreakIdle {
            waterSince = nil
        } else if waterSince == nil {
            waterSince = now
        } else if let since = waterSince, now.timeIntervalSince(since) >= TimeInterval(Pet.waterStep(look.waterEvery) * 60) {
            if offDuty || night || state == .sleeping {
                waterSince = now                 // 쉬는 날·밤·잘 때는 그 회차를 건너뛴다
            } else if canChat, message == nil {
                waterSince = now
                say("🚰 물 마실 시간이에요\n한 잔 마시고 와요 💧", duration: 8)
            }
        }
    }

    /// 계절·시간·날씨·기념일을 다시 보고, 비·눈이 오기 시작하거나 기념일이면 한 번 말한다
    func updateScene(_ now: Date) {
        let todayKey = dayString(now)
        vacation = look.onVacation(todayKey)
        restDay = look.isRest(todayKey)
        scene = Scene.at(now, weather: weatherNow, birthday: look.birthday, payday: look.isPayday(now))
        paydayEve = look.daysToPayday(from: now) == 1
        if let sky = scene.sky, sky != lastSky {
            let wasWet = lastSky == .rain || lastSky == .snow
            lastSky = sky
            if look.decorOn, canChat, state != .sleeping, !wasWet {
                if scene.rainy {
                    say(growth.species.likesRain ? "☔ 비다~ 시원하다!\n오늘 물은 비가 줄게요" : "☔ 비가 와요…\n저는 물 조금이면 되는데", duration: 6)
                }
                if sky == .snow { say("❄️ 밖에 눈이 와요!", duration: 6) }
            }
        }
        let today = dayString(now)
        // 기념일 인사는 아침이 되어 말풍선이 비었을 때 한다 (자정 야근 중이나 다른 말 위에 덮지 않게).
        // 휴가에서 돌아온 날은 그 인사가 먼저다 (routine 에서 이어서 한다)
        let welcomeBack = look.vacationEnd.map { today > $0 && look.vacationNote != "back:\($0)" && !offDuty } ?? false
        let greetNow = look.decorOn && look.greetedDay != today && canChat && state != .sleeping && message == nil && !welcomeBack
            && Calendar.current.component(.hour, from: now) >= Config.nightEnd
        if let h = scene.holiday, greetNow {
            look.greetedDay = today
            switch h {
            case .christmas: say("🎄 메리 크리스마스!", duration: 8)
            case .seollal: say("🧧 새해 복 많이 받으세요!", duration: 8)
            case .birthday: say("🎂 생일 축하해요!\n오늘은 당신의 날 ♥", duration: 10)
            case .payday: say("💰 월급날이에요!\n이번 달도 고생 많았어요", duration: 10)
            }
            if h == .payday { spawnCoins() } else { for _ in 0..<5 { spawnHeart() } }
            if h == .payday || h == .birthday { launchFireworks(3) }
        } else if scene.holiday == nil, paydayEve, greetNow {
            look.greetedDay = today   // 기념일이 없는 날이라 기념일 인사 기록을 같이 쓴다
            say("💸 내일이면 월급…!\n조금만 버텨요", duration: 8)
        }
    }

    /// 가끔 혼자 논다: 하품·기지개·콧노래·졸기. 마우스가 가까이 있거나 말하는 중이면 하지 않는다
    func anticStep(_ dt: CGFloat) {
        if let a = antic {
            guard state == .idle else { antic = nil; return }
            anticLeft -= dt
            if a == .hum {
                noteTimer -= dt
                if noteTimer <= 0 {
                    noteTimer = 0.8
                    particles.append(Particle(
                        pos: CGPoint(x: cx + facing * 22, y: gy + 50),
                        vel: CGPoint(x: facing * .random(in: 10...22), y: 26), life: 1.6, maxLife: 1.6,
                        text: ["♪", "♫"].randomElement()!, color: Config.lineColor, size: .random(in: 12...15)))
                }
            }
            if anticLeft <= 0 { antic = nil; anticCooldown = .random(in: 45...120) }
            return
        }
        guard look.anticsOn, state == .idle, canChat, !followMouse, message == nil, revive == 0 else { return }
        if let d = mouseOffset(eyeY: Config.eyeY), hypot(d.x, d.y) < Config.lookRadius { return }
        anticCooldown -= dt
        guard anticCooldown <= 0 else { return }
        startAntic(scene.part == .night ? [.yawn, .doze].randomElement()! : Antic.allCases.randomElement()!)
    }

    /// 잠깐 짓는 표정들의 시간: 어질어질, 쓰다듬은 뒤, 혼잣 표정
    func faceStep(_ dt: CGFloat) {
        if dizzyTime > 0 { dizzyTime = max(0, dizzyTime - dt) }
        if cheerTime > 0 { cheerTime = max(0, cheerTime - dt); if cheerTime == 0 { cheer = nil } }
        if quirk != nil {
            quirkLeft -= dt
            if quirkLeft <= 0 || state != .idle || antic != nil { quirk = nil; quirkCooldown = .random(in: 25...60) }
            return
        }
        guard look.anticsOn, state == .idle, antic == nil, canChat, message == nil, scene.part != .night else { return }
        quirkCooldown -= dt
        guard quirkCooldown <= 0 else { return }
        quirk = Quirk.allCases.randomElement()
        quirkLeft = 2.4
    }

    /// 쓰다듬어 주면 잠깐 기쁜 얼굴 (하트 눈·윙크·눈웃음 가운데 하나)
    func cheerUp() {
        cheer = [Eyes.heart, .wink, .happy].randomElement()
        cheerTime = 2.2
        quirk = nil
    }

    func startAntic(_ a: Antic) {
        antic = a
        anticLeft = a.length
        noteTimer = 0
    }

    /// 0 → 1 → 0 으로 부드럽게 오르내리는 혼자 놀기 세기
    var anticAmount: CGFloat {
        guard let a = antic else { return 0 }
        return sin(min(1, max(0, 1 - anticLeft / a.length)) * .pi)
    }

    /// 배경 파티클: 비·눈·봄 꽃잎·햇살 반짝임. 한 번에 한 가지만, 드문드문
    func ambientStep(_ dt: CGFloat) {
        guard look.decorOn, look.skyOn, !isHidden else { return }
        ambientTimer -= dt
        guard ambientTimer <= 0 else { return }
        let top = Config.windowSize.height - 10
        let w = Config.windowSize.width
        if scene.rainy {
            // 비는 세기·바람 없이 늘 같은 모습으로, 창 전체에 곧게 내린다 (잎새 뒤로 지나가니 가운데도 비운다 할 것 없다).
            // 다 같은 굵기·빠르기면 딱딱해 보여서 멀리 있는 빗줄기는 가늘고 흐리고 짧고 조금 느리게 (앞뒤 깊이감)
            ambientTimer = 0.2
            let depth = CGFloat.random(in: 0...1)   // 0 멀리 ~ 1 가까이
            let fall: CGFloat = 230 * (0.8 + 0.2 * depth)
            let life = (top - gy) / fall
            particles.append(Particle(
                pos: CGPoint(x: .random(in: 8...(w - 8)), y: top),
                vel: CGPoint(x: 0, y: -fall), life: life, maxLife: life,
                text: Particle.rainStreak, color: Config.canColor.withAlphaComponent(0.3 + 0.4 * depth),
                size: 10 * (0.7 + 0.3 * depth)))
        } else if scene.sky == .snow || (scene.season == .winter && scene.sky == nil) {
            // 눈도 세기 없이 한 가지: 눈 오는 날은 고르게, 날씨를 모르는 겨울엔 가끔 하나씩
            ambientTimer = scene.sky == .snow ? 0.45 : 1.8
            let speed = CGFloat.random(in: 18...28)
            particles.append(Particle(
                pos: CGPoint(x: .random(in: 10...(w - 10)), y: top),
                vel: CGPoint(x: .random(in: -6...6), y: -speed), life: (top - gy) / speed, maxLife: (top - gy) / speed,
                text: "❄", color: NSColor(calibratedRed: 0.55, green: 0.72, blue: 0.95, alpha: 1), size: .random(in: 10...14)))
        } else if scene.sky == .clear, scene.part == .day || scene.part == .morning {
            ambientTimer = .random(in: 2.5...4.5)
            particles.append(Particle(
                pos: CGPoint(x: cx + .random(in: -36...36), y: gy + .random(in: 80...130)),
                vel: CGPoint(x: 0, y: 6), life: 0.9, maxLife: 0.9,
                text: "✦", color: NSColor(calibratedRed: 1, green: 0.78, blue: 0.2, alpha: 1), size: .random(in: 11...15)))
        } else {
            ambientTimer = 2
        }
    }


    /// 터미널(leaf 명령)·Claude Code 에서 온 알림. kind: say / done / fail
    func external(kind: String, text: String) {
        lastInteraction = clock()
        if state == .sleeping { set(.idle, for: .infinity); nightNap = false }
        antic = nil
        switch kind {
        case "done":
            say("✅ " + (text.isEmpty ? "끝났어요!" : text), duration: 7)
            for _ in 0..<5 { spawnHeart() }
            if state == .idle { jump(height: 360) }
        case "fail":
            say("❌ " + (text.isEmpty ? "실패했어요…" : text), duration: 9)
            failTimer = 9
        default:
            say(text.isEmpty ? "부르셨어요?" : text, duration: 6)
            if state == .idle { jump(height: 240) }
        }
    }

    var slackLastSaid: Date?          // 슬랙 한마디를 너무 자주 하지 않게
    static let slackCooldown: TimeInterval = 90
    static let slackURL = URL(string: "slack://open")!

    /// 슬랙 배지가 바뀌었을 때: 새로 늘면 폴짝 뛰며 한마디 (90초에 한 번까지, 누르면 슬랙 열기).
    /// 집중·숨김·쉬는 날엔 말하지 않는다 (배지 숫자는 계속 보인다)
    func updateSlack(_ badge: String?) {
        let old = slackBadge
        slackBadge = badge
        guard let badge, badge != old else { return }
        let n = Int(badge), was = Int(old ?? "") ?? 0
        let grew = old == nil || (n ?? 0) > was
        guard grew, canChat, state == .idle || state == .walking else { return }
        let now = clock()
        if !offDuty, message == nil || message == pendingLink?.message,
           slackLastSaid.map({ now.timeIntervalSince($0) >= Pet.slackCooldown }) ?? true {
            slackLastSaid = now
            let head: String
            if let n {
                let new = max(1, n - was)
                head = n == new ? "💬 슬랙 새 메시지 \(n)개!" : "💬 슬랙 새 메시지 \(new)개 (안 읽음 \(n)개)"
            } else {
                head = "💬 슬랙에 새 소식이 있어요"
            }
            let text = head + "\n(화분을 누르면 슬랙 열기)"
            say(text, duration: 5)
            pendingLink = (text, Pet.slackURL)
        }
        jump(height: 200)
    }

    var lowBattery: Bool { battery.map { !$0.onAC && $0.level <= 20 } ?? false }

    /// 배터리: 20%·10% 아래로 내려가면 한 번씩 알리고, 충전기를 꽂으면 기운을 차린다
    func updateBattery(_ b: (level: Int, onAC: Bool)?) {
        let old = battery
        battery = b
        guard let b else { return }
        if let old, !old.onAC, b.onAC {
            lowBatteryNotified = 0
            if canChat, state != .sleeping {
                say("⚡ 충전한다~ 기운 난다!")
                for _ in 0..<4 { spawnHeart() }
                if state == .idle { jump(height: 340) }
            }
            return
        }
        guard !b.onAC else { lowBatteryNotified = 0; return }
        if b.level <= 10, lowBatteryNotified != 10 {
            lowBatteryNotified = 10
            say("🪫 배터리 \(b.level)%!\n충전해 주세요", duration: 9)   // 급하니 집중 중에도 알린다
        } else if b.level <= 20, lowBatteryNotified == 0 {
            lowBatteryNotified = 20
            if canChat { say("🔋 배터리 \(b.level)%…\n졸려요", duration: 7) }
        }
    }

    /// 비가 오면 빗물을 마신다: 목마름이 풀리고, 그날 물 준 것으로 친다 (연속 기록·성장·선물 그대로)
    func rainStep(_ dt: CGFloat) {
        hunger = max(0, hunger - dt / 14)   // 비가 오는 동안 목마름이 풀린다
        let now = clock()
        guard growth.lastWaterDay != dayString(now), state != .drinking, revive == 0, message == nil else { return }
        let yesterday = look.streakYesterday(today: now, lastWater: growth.lastWaterDay)
        let wasLastLeaf = growth.leaves == 1
        let wiltBefore = CGFloat(min(1, growth.neglect / Config.neglectPerLeaf))
        let change = growth.watered(today: dayString(now), yesterday: yesterday)
        if let gift = look.recordStreak(growth.streak) { pendingGift = gift }
        if look.dropPastVacation(today: dayString(now)) { look.save() }
        if wasLastLeaf {
            startRevive(from: wiltBefore, change: change)
        } else if change != nil {
            applyGrowth(change)
        }
    }

    /// 마지막 잎새에 물을 줬을 때: 반짝이며 천천히 초록으로 돌아오고, 끝나면 하트가 터진다
    func startRevive(from wilt: CGFloat, change: Growth.Change?) {
        revive = 1
        reviveWilt = max(wilt, 0.6)
        reviveLeaves = 1
        reviveChange = change
        say("살았다…!\n고마워요 🌱", duration: Config.reviveDuration + 1)
    }

    func reviveStep(_ dt: CGFloat) {
        guard revive > 0 else { return }
        revive = max(0, revive - dt / Config.reviveDuration)
        if Int.random(in: 0..<5) == 0 {
            particles.append(Particle(
                pos: CGPoint(x: cx + .random(in: -34...34), y: gy + .random(in: 70...130)),
                vel: CGPoint(x: .random(in: -8...8), y: .random(in: 14...30)), life: 1.0, maxLife: 1.0,
                text: "✨", color: .black, size: .random(in: 10...15)))
        }
        if revive == 0 {
            reviveLeaves = nil
            for _ in 0..<8 { spawnHeart() }
            if state == .idle || state == .happy { jump(height: 320) }
            switch reviveChange {
            case .newLeaf?: say("🌱 새 잎도 났어요!")
            default: say("이제 괜찮아요 ♥")
            }
            reviveChange = nil
        }
    }

    func dropLeaf() {
        particles.append(Particle(
            pos: CGPoint(x: cx + .random(in: -20...20), y: gy + 90),
            vel: CGPoint(x: .random(in: -25...25), y: -40), life: 1.8, maxLife: 1.8,
            text: "🍂", color: .black, size: 16))
    }

    func applyGrowth(_ change: Growth.Change?) {
        switch change {
        case .newLeaf?: say("🌱 새 잎이 났어요!"); for _ in 0..<3 { spawnHeart() }
        case .bloomed?: say(bloomedLine); for _ in 0..<5 { spawnHeart() }
        case .lostFlower?: dropLeaf(); if canChat { say("꽃이 졌어요… 물 주세요") }
        case .lostLeaf?: dropLeaf(); if canChat { say("잎이 떨어졌어요… 물 주세요") }
        case .lastLeaf?: dropLeaf(); if canChat { say("🍂 마지막 잎새예요…\n물 주세요") }
        case .fruited?:
            let fruitName = growth.fruitName
            say("\(growth.bloom == .strawberry ? "🍓" : "🌰") \(fruitName)\(Korean.hasBatchim(fruitName) ? "이" : "가") 열렸어요!\n눌러서 따 주세요", duration: 7)
            for _ in 0..<5 { spawnHeart() }
        case .lostFruit?: dropLeaf(); if canChat { say("열매가 떨어졌어요… 물 주세요") }
        case .soggy?: say("💧 물은 이제 충분해요!\n조금 쉬었다 주세요", duration: 7)
        case .overwatered?: say("😵 물이 너무 많아요…\n뿌리가 숨 막혀요. 하루만 쉬어요", duration: 8)
        case .spring?: say("🌱 봄이다!\n새순이 돋았어요", duration: 7); for _ in 0..<5 { spawnHeart() }
        case .winterRest?: say("❄️ 겨울엔 천천히 자랄게요\n그래도 물은 잊지 마요", duration: 8)
        case .budSun?: break   // 햇빛에서만 생기고 giveSun 이 말한다
        case nil: break
        }
    }

    /// 회의 말풍선 문구: 남은 시간은 매 프레임 다시 계산한다
    func meetingText() -> String? {
        guard let m = pendingMeeting else { return nil }
        let title = m.title.count > 16 ? String(m.title.prefix(16)) + "…" : m.title
        let left = m.start.timeIntervalSinceNow
        let head: String
        if left > 30 {
            head = "📅 \(Int(ceil(left / 60)))분 뒤 회의"
        } else if left > -60 {
            head = "📅 지금 회의 시작!"
        } else {
            head = "📅 회의 중이에요"
        }
        return head + "\n" + title
    }

    func feed() {
        feedThirsty = hunger >= 0.5
        lastInteraction = clock()
        nightNap = false
        if state == .airborne || state == .dragging { origin.y = groundY }
        set(.drinking, for: 3.2)
        vel = .zero
        say("물이다!")
    }

    // MARK: 화분

    /// 도감 꽃을 화분에 꺼낸다: 다 핀 그 꽃으로 바꾸고, 키우던 식물은 쉬게 보관한다 (보관하는 동안은 자라지 않는다).
    /// 꺼낸 꽃도 물을 주면 열매를 맺는 진짜 식물이고, 연속 기록·이름·화분은 그대로 가져간다
    func showBloom(_ b: Bloom) {
        guard Dex.load()[b.rawValue] != nil, growth.bloom != b else { return }
        let base = kept ?? growth
        var g = Growth(species: .sprout, born: dayString(clock()))
        g.bloomKind = b.rawValue
        g.leaves = 5; g.flower = true
        g.harvests = growth.harvests
        g.streak = growth.streak; g.lastWaterDay = growth.lastWaterDay; g.neglect = growth.neglect
        g.name = base.name; g.potDesign = base.potDesign; g.lockedSeason = base.lockedSeason
        if kept == nil { kept = growth }
        growth = g
        SavedState.saveKept(kept)
        antic = nil
        saveState()
        say("🪴 \(b.emoji) \(b.title)\(Korean.hasBatchim(b.title) ? "을" : "를") 화분에 꺼냈어요!\n키우던 \(base.title)\(Korean.hasBatchim(base.title) ? "은" : "는") 쉬고 있어요", duration: 8)
        for _ in 0..<5 { spawnHeart() }
        jump(height: 320)
    }

    /// 꺼내 둔 꽃을 넣고 키우던 식물로 돌아간다. 딴 열매 수와 연속 기록은 지금 화분 것을 이어받는다
    @discardableResult func restoreKept(quiet: Bool = false) -> Bool {
        guard var k = kept else { return false }
        k.harvests = max(k.harvests, growth.harvests)
        k.streak = growth.streak; k.lastWaterDay = growth.lastWaterDay; k.neglect = growth.neglect
        k.name = growth.name; k.potDesign = growth.potDesign; k.lockedSeason = growth.lockedSeason
        growth = k
        kept = nil
        SavedState.saveKept(nil)
        antic = nil
        saveState()
        if !quiet {
            say("🌱 키우던 \(k.title)\(Korean.hasBatchim(k.title) ? "으로" : "로") 돌아왔어요!", duration: 6)
            jump(height: 300)
        }
        return true
    }

    /// 다른 식물로 바꾼다. 지금 식물은 기록을 그대로 맡겨 두고, 전에 키우던 식물이면 이어서 키운다
    func switchSpecies(_ s: Species) {
        if kept != nil {   // 꺼내 둔 꽃은 넣고 키우던 식물에서 바꾼다
            restoreKept(quiet: true)
            if s == growth.species { say("\(s.emoji) \(s.withObject) 다시 키워요!", duration: 6); jump(height: 300); return }
        }
        guard s != growth.species else { return }
        garden[growth.species.rawValue] = growth
        growth = garden.removeValue(forKey: s.rawValue) ?? Growth(species: s, born: dayString(clock()))
        SavedState.saveGarden(garden)
        hunger = min(hunger, 0.3)
        antic = nil
        saveState()
        say("\(s.emoji) \(s.withObject) 키워요!\n\(s.intro)", duration: 7)
        jump(height: 320)
    }

    /// .bloomed 때 하는 말: 새싹은 꽃 대신 진화를 기다리는 꽃봉오리가 맺힌다
    var bloomedLine: String {
        growth.isBud ? "✨ 꽃봉오리가 맺혔어요!\n🪴 내 화분에서 진화할 수 있어요" : "🌸 꽃이 피었어요!"
    }

    /// 진화: 꽃봉오리에서 무슨 꽃이 필지 정한다 (도감에 없는 꽃만, 다 모았으면 모든 꽃. 지금 때에 맞는 꽃은 3배)
    @discardableResult func evolve() -> Bloom? {
        guard growth.isBud else { return nil }
        let found = Set(Dex.load().keys)
        let focusJustDone = focusDoneAt.map { clock().timeIntervalSince($0) < 30 * 60 } ?? false
        let sc = scene
        let now = clock()
        let secret = Bloom.hidden(now: now, found: found, survived: growth.survived)
        let b = secret ?? Bloom.pick(found: found, favored: { $0.favored(sc, focusJustDone: focusJustDone, now: now) })
        growth.bloomKind = b.rawValue
        growth.survived = false
        growth.fruit = max(growth.fruit, 1)   // 피면서 첫 열매가 함께 여문다
        growth.fruitDays = 0
        let isNew = Dex.add(b, day: dayString(clock()))
        let countLine = Dex.countLine(Dex.load())
        saveState()
        sunTime = Config.sunDuration
        evolveBurst(b)
        jump(height: b.rarity == .legend || b.rarity == .hidden ? 420 : 360)
        let badge = b.rarity == .legend ? "🌈 " : b.rarity == .rare ? "💎 " : ""
        let tail = secret != nil ? "🔒 히든 꽃을 찾았어요! · 도감 \(countLine)"
            : isNew ? "\(badge)\(b.rarity.label) · 도감 \(countLine)" : "\(badge)\(b.rarity.label) · 도감을 다 채웠어요!"
        say("✨ 진화! \(b.emoji) \(b.subject) 피었어요!\n\(tail)\n\(b.fruitName)도 여물었어요 (눌러서 따요)", duration: b.rarity.rawValue >= Bloom.Rarity.legend.rawValue ? 12 : 10)
        return b
    }

    /// 진화 순간 연출: 흔함·드묾은 금빛 꽃잎, 희귀는 그 꽃 빛깔로 더 많이 + 반짝이,
    /// 전설은 무지개빛 꽃잎 두 겹과 빛무리, 히든은 꽃을 덮던 보랏빛 안개가 걷히며 금빛이 퍼진다
    func evolveBurst(_ b: Bloom) {
        evolveBloom = b
        let from = CGPoint(x: cx, y: gy + Config.plantHeight)
        func burst(_ n: Int, speed: CGFloat, life: CGFloat, text: String = "✦", size: CGFloat = 12, color: (Int) -> NSColor) {
            for i in 0..<n {
                let a = CGFloat(i) / CGFloat(n) * 2 * .pi + .random(in: -0.08...0.08)
                particles.append(Particle(pos: from, vel: CGPoint(x: cos(a) * speed, y: sin(a) * speed + 40), life: life, maxLife: life,
                                          text: text, color: color(i), size: size))
            }
        }
        let gold = NSColor(calibratedRed: 1, green: 0.82, blue: 0.3, alpha: 1)
        switch b.rarity {
        case .common, .uncommon:
            evolveSpan = 1.6
            burst(14, speed: 90, life: 1.2) { _ in gold }
        case .rare:
            evolveSpan = 2.2
            burst(22, speed: 100, life: 1.4) { i in i % 3 == 2 ? .white : b.tint }
            burst(8, speed: 55, life: 1.6, text: "✧", size: 14) { _ in b.tint.blended(withFraction: 0.5, of: .white) ?? .white }
        case .legend:
            evolveSpan = 3.2
            burst(28, speed: 135, life: 1.6) { i in NSColor(calibratedHue: CGFloat(i) / 28, saturation: 0.6, brightness: 1, alpha: 1) }
            burst(16, speed: 70, life: 2, text: "✧", size: 15) { i in NSColor(calibratedHue: CGFloat(i) / 16 + 0.5, saturation: 0.45, brightness: 1, alpha: 1) }
            for _ in 0..<6 {   // 별이 천천히 떠오른다
                particles.append(Particle(pos: CGPoint(x: from.x + .random(in: -40...40), y: from.y + .random(in: -10...20)),
                                          vel: CGPoint(x: .random(in: -10...10), y: .random(in: 25...45)), life: 2.6, maxLife: 2.6,
                                          text: "★", color: gold, size: .random(in: 11...16)))
            }
        case .hidden:
            evolveSpan = 3
            for i in 0..<18 {   // 꽃을 덮던 보랏빛 안개가 제각각 흩어진다
                let a = CGFloat.random(in: 0..<(2 * .pi)), v = CGFloat.random(in: 18...62), life = CGFloat.random(in: 0.8...1.5)
                particles.append(Particle(pos: CGPoint(x: from.x + cos(a) * 8, y: from.y + sin(a) * 8), vel: CGPoint(x: cos(a) * v, y: sin(a) * v + 12),
                                          life: life, maxLife: life, text: "●",
                                          color: NSColor(calibratedRed: 0.36 + CGFloat(i % 3) * 0.06, green: 0.26, blue: 0.5, alpha: .random(in: 0.3...0.55)),
                                          size: .random(in: 5...11)))
            }
            burst(20, speed: 110, life: 1.5) { _ in gold }
            burst(10, speed: 60, life: 1.9, text: "✧", size: 15) { _ in NSColor(calibratedRed: 1, green: 0.95, blue: 0.7, alpha: 1) }
        }
        evolveTime = evolveSpan
        for _ in 0..<(b.rarity == .common || b.rarity == .uncommon ? 6 : 9) { spawnHeart() }
    }

    /// 진화 빛: back은 꽃 뒤 빛무리, 아니면 꽃 앞 반짝이·퍼지는 고리 (등급이 높을수록 화려하게)
    func evolveAura(_ ctx: CGContext, at c: CGPoint, back: Bool) {
        guard evolveTime > 0 else { return }
        let left = min(1, evolveTime / evolveSpan), t = 1 - left
        let rarity = evolveBloom?.rarity ?? .common
        let gold = rgb(1, 0.92, 0.55)
        if back {
            switch rarity {
            case .common, .uncommon: glow(ctx, at: c, radius: 60, color: gold, alpha: left * 0.8)
            case .rare: glow(ctx, at: c, radius: 70, color: evolveBloom?.tint ?? gold, alpha: left * 0.7)
            case .legend:
                glow(ctx, at: c, radius: 84, color: NSColor(calibratedHue: (time * 0.25).truncatingRemainder(dividingBy: 1), saturation: 0.35, brightness: 1, alpha: 1), alpha: left * 0.75)
                glow(ctx, at: c, radius: 46, color: .white, alpha: left * 0.6)
            case .hidden: glow(ctx, at: c, radius: 80, color: rgb(1, 0.86, 0.4), alpha: left * 0.85)
            }
            return
        }
        guard rarity.rawValue >= Bloom.Rarity.rare.rawValue else { return }
        if rarity == .hidden, t < 0.4 {
            // 히든: 처음엔 꽃이 보랏빛 안개에 싸여 있다가 소용돌이치며 걷힌다
            let k = 1 - t / 0.4
            let veil = rgb(0.3, 0.22, 0.44)
            glow(ctx, at: c, radius: 30 + (1 - k) * 26, color: veil, alpha: k * k * 0.9)
            for i in 0..<5 {
                let a = time * 2.4 + CGFloat(i) / 5 * 2 * .pi
                let r = 12 + (1 - k) * 30
                glow(ctx, at: CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r * 0.8), radius: 14, color: veil, alpha: k * 0.6)
            }
        }
        // 퍼지는 빛 고리 (희귀는 한 겹, 전설·히든은 두 겹)
        let rings = rarity == .rare ? 1 : 2
        for k in 0..<rings {
            let p = t * (rarity == .rare ? 1.4 : 1.6) - CGFloat(k) * 0.35
            guard p > 0, p < 1 else { continue }
            let r = 16 + p * 80
            ctx.setLineWidth(2.6 * (1 - p) + 0.6)
            if rarity == .legend {
                for seg in 0..<24 {   // 무지개 고리
                    let a0 = CGFloat(seg) / 24 * 2 * .pi, a1 = CGFloat(seg + 1) / 24 * 2 * .pi
                    ctx.setStrokeColor(NSColor(calibratedHue: CGFloat(seg) / 24, saturation: 0.55, brightness: 1, alpha: (1 - p) * 0.9).cgColor)
                    ctx.addArc(center: c, radius: r, startAngle: a0, endAngle: a1 + 0.02, clockwise: false); ctx.strokePath()
                }
            } else {
                let color = rarity == .rare ? (evolveBloom?.tint ?? gold) : rgb(1, 0.85, 0.35)
                ctx.setStrokeColor(color.withAlphaComponent((1 - p) * 0.85).cgColor)
                ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); ctx.strokePath()
            }
        }
        // 꽃 둘레를 도는 반짝이
        let n = rarity == .rare ? 6 : 10
        for i in 0..<n {
            let a = time * (rarity == .rare ? 1.6 : 2.2) + CGFloat(i) / CGFloat(n) * 2 * .pi
            let rr: CGFloat = rarity == .rare ? 30 : 38
            let color = rarity == .legend ? NSColor(calibratedHue: CGFloat(i) / CGFloat(n), saturation: 0.45, brightness: 1, alpha: 1)
                : rarity == .rare ? (i % 2 == 0 ? .white : evolveBloom?.tint ?? gold) : rgb(1, 0.93, 0.6)
            let twinkle = 0.6 + 0.4 * sin(time * 6 + CGFloat(i) * 1.3)
            sparkle(ctx, at: CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr * 0.8), r: 4.2 * twinkle * min(1, left * 1.6), color: color)
        }
    }

    /// 봉숭아 꼬투리가 톡 터지며 씨앗이 튄다
    func popSeeds() {
        for i in 0..<12 {
            let a = CGFloat(i) / 12 * 2 * .pi
            particles.append(Particle(pos: CGPoint(x: cx + 6, y: gy + Config.plantHeight - 20),
                                      vel: CGPoint(x: cos(a) * 110, y: sin(a) * 110 + 60), life: 0.9, maxLife: 0.9,
                                      text: "•", color: NSColor(calibratedRed: 0.45, green: 0.3, blue: 0.18, alpha: 1), size: 11))
        }
    }

    /// 민들레 홀씨가 후 날아간다
    func blowFluff() {
        for _ in 0..<10 {
            particles.append(Particle(pos: CGPoint(x: cx + .random(in: -20...20), y: gy + Config.plantHeight + .random(in: -10...10)),
                                      vel: CGPoint(x: .random(in: 20...70), y: .random(in: 25...60)), life: 2.4, maxLife: 2.4,
                                      text: "✻", color: NSColor(white: 1, alpha: 0.95), size: .random(in: 9...13)))
        }
    }

    /// 같은 식물을 처음부터 새로 심는다 (새싹은 진화한 뒤에)
    func replant() {
        guard growth.canReplant, kept == nil else { return }
        growth = growth.replanted(today: dayString(clock()))
        hunger = 0.2
        saveState()
        say("🌱 새로 심었어요!\n\(growth.generation)대째 \(growth.species.isWord)", duration: 7)
        for _ in 0..<3 { spawnHeart() }
    }

    func toggleSleep() {
        if state == .sleeping {
            say(Lines.wake.randomElement()!)
            set(.idle, for: 2)
        } else {
            set(.sleeping, for: .infinity)   // 깨울 때까지 잔다
        }
    }

    func comeHere() {
        let mouse = NSEvent.mouseLocation
        origin = CGPoint(x: mouse.x - ox, y: mouse.y - oy)
        vel = .zero
        state = .airborne
        userMoved = true
        thrown = true
        say("짜잔!")
    }

    static let rocketTime: CGFloat = 0.45

    /// 같은 말을 연달아 하지 않게 고른다
    static func freshLine(_ lines: [String], after last: String?) -> String {
        lines.filter { $0 != last }.randomElement() ?? lines[0]
    }

    /// 생일·월급날 폭죽: n 발을 조금씩 엇갈려 쏘아 올린다
    func launchFireworks(_ n: Int) {
        // 말풍선 양옆에서 번갈아 터진다 (가운데는 말풍선에 가린다)
        let side: CGFloat = Bool.random() ? 1 : -1
        let hue0 = CGFloat.random(in: 0..<1)
        for k in 0..<n {
            fireworks.append((left: Pet.rocketTime + CGFloat(k) * 0.38, launched: false,
                              x: cx + side * (k % 2 == 0 ? 80 : -80) + .random(in: -10...10), top: gy + Config.plantHeight + .random(in: 50...95),
                              hue: (hue0 + CGFloat(k) * 0.37).truncatingRemainder(dividingBy: 1)))
        }
        wakeFrames()
    }

    func fireworkStep(_ dt: CGFloat) {
        guard !fireworks.isEmpty else { return }
        for i in fireworks.indices {
            fireworks[i].left -= dt
            let f = fireworks[i]
            if !f.launched, f.left <= Pet.rocketTime {
                fireworks[i].launched = true
                let start = CGPoint(x: f.x + .random(in: -6...6), y: gy + 24)
                let t = max(0.05, f.left)
                particles.append(Particle(pos: start, vel: CGPoint(x: (f.x - start.x) / t, y: (f.top - start.y) / t), life: t, maxLife: t,
                                          text: "•", color: NSColor(calibratedHue: f.hue, saturation: 0.35, brightness: 1, alpha: 1), size: 10))
            }
            if f.left <= 0 {
                let c = CGPoint(x: f.x, y: f.top)
                for j in 0..<20 {   // 바깥 불꽃
                    let a = CGFloat(j) / 20 * 2 * .pi + .random(in: -0.06...0.06), v = CGFloat.random(in: 54...66)
                    particles.append(Particle(pos: c, vel: CGPoint(x: cos(a) * v, y: sin(a) * v - 12), life: 1.0, maxLife: 1.0, text: "✦",
                                              color: NSColor(calibratedHue: f.hue, saturation: 0.45, brightness: 1, alpha: 1), size: .random(in: 8...11)))   // 은은한 파스텔
                }
                for j in 0..<8 {    // 안쪽 반짝이 (다른 빛깔)
                    let a = CGFloat(j) / 8 * 2 * .pi + 0.4, v = CGFloat.random(in: 26...36)
                    particles.append(Particle(pos: c, vel: CGPoint(x: cos(a) * v, y: sin(a) * v - 8), life: 0.8, maxLife: 0.8, text: "•",
                                              color: NSColor(calibratedHue: (f.hue + 0.5).truncatingRemainder(dividingBy: 1), saturation: 0.3, brightness: 1, alpha: 1), size: 8))
                }
            }
        }
        fireworks.removeAll { $0.left <= 0 }
    }

    /// 월급날: 동전이 짤랑 튀어 오른다
    func spawnCoins() {
        for i in 0..<6 {
            let a = (0.25 + 0.5 * CGFloat(i) / 5) * .pi
            particles.append(Particle(
                pos: CGPoint(x: cx + .random(in: -10...10), y: gy + Config.plantHeight * 0.6),
                vel: CGPoint(x: cos(a) * .random(in: 80...110), y: sin(a) * .random(in: 90...120) + 20), life: 1.2, maxLife: 1.2,
                text: Particle.coin, color: NSColor(calibratedRed: 1, green: 0.8, blue: 0.28, alpha: 1), size: .random(in: 8...10)))
        }
    }

    func spawnHeart() {
        particles.append(Particle(
            pos: CGPoint(x: cx + .random(in: -24...24), y: gy + Config.plantHeight + .random(in: 0...12)),
            vel: CGPoint(x: .random(in: -15...15), y: .random(in: 40...70)),
            life: 1.4, maxLife: 1.4, text: "♥", color: Config.heartColor, size: .random(in: 13...19)))
    }

    // MARK: 루프

    /// Mac 이 잠자는 동안은 tick 이 멈춘다. 깨어나면 그동안 흐른 시간(쉬는 날 빼고)만큼 목마름을 채운다.
    /// 잎이 지는 방치는 켜져 있을 때만 센다 (밤새 덮어 둔 사이에 시들지는 않게)
    func catchUpThirst() {
        let now = clock()
        defer { lastTickWall = now }
        guard let last = lastTickWall else { return }
        let gap = now.timeIntervalSince(last)
        guard gap > 5 else { return }
        let awake = max(0, gap - look.restSeconds(from: last, to: now))
        hunger = min(1, hunger + Config.hungerPerSecond * growth.species.thirstRate * CGFloat(awake))
    }

    func tick(_ dt: CGFloat) {
        time += dt
        if !restDay { hunger = min(1, hunger + Config.hungerPerSecond * growth.species.thirstRate * dt) }  // 쉬는 날엔 목마르지 않다
        catchUpThirst()
        if growth.soggy > 0 { growth.dryOut(TimeInterval(dt)) }

        saveTimer -= dt
        if saveTimer <= 0 { saveTimer = 5; saveState() }

        if hunger >= 1, !restDay { applyGrowth(growth.neglected(for: TimeInterval(dt))) }
        reviveStep(dt)
        sunTime = max(0, sunTime - dt)
        evolveTime = max(0, evolveTime - dt)
        failTimer = max(0, failTimer - dt)
        if sunTime > 0, Int.random(in: 0..<8) == 0 {
            particles.append(Particle(
                pos: CGPoint(x: cx + .random(in: -40...40), y: gy + .random(in: 70...130)),
                vel: CGPoint(x: 0, y: 8), life: 0.9, maxLife: 0.9,
                text: "✦", color: NSColor(calibratedRed: 1, green: 0.78, blue: 0.2, alpha: 1), size: .random(in: 10...14)))
        }
        if scene.rainy { rainStep(dt) }
        anticStep(dt)
        ambientStep(dt)
        if let gift = pendingGift, state == .idle, revive == 0, message == nil {
            pendingGift = nil
            say("🎁 선물이 왔어요: \(gift.title)!\n(⚙️ 설정 › 꾸미기에서 바꿀 수 있어요)", duration: 8)
            for _ in 0..<4 { spawnHeart() }
        }
        routineTimer -= dt
        if routineTimer <= 0 { routineTimer = 1; routine() }

        // 감은 눈은 0.13초: 켠 틱에는 깎지 않아야 15번에서도 두 프레임, 60번에서는 여덟 프레임 보인다
        blinking = max(0, blinking - dt)
        blinkTimer -= dt
        if blinkTimer <= 0 { blinking = 0.13; blinkTimer = .random(in: 2...5) }

        if pendingMeeting != nil {
            message = meetingText()   // 클릭해서 확인할 때까지 계속 띄운다
            messageTimer = 1
        } else if messageTimer > 0 {
            messageTimer -= dt
            if messageTimer <= 0 { message = nil }
        }

        switch state {
        case .idle:
            // 시키지 않으면 가만히 있는다 (숨쉬기·눈 깜빡임·마우스 쳐다보기만)
            if followMouse { followStep(dt) }
        case .walking:
            if followMouse { followStep(dt); break }
            origin.x += vel.x * dt
            if origin.x < minX { origin.x = minX; vel.x = abs(vel.x); facing = 1 }
            if origin.x > maxX { origin.x = maxX; vel.x = -abs(vel.x); facing = -1 }
            stateTimer -= dt
            if stateTimer <= 0 { set(.idle, for: .random(in: 1...3)) }
        case .sleeping:
            zTimer -= dt
            if zTimer <= 0 {
                zTimer = 0.9
                particles.append(Particle(
                    pos: CGPoint(x: cx + facing * 30, y: gy + 70),
                    vel: CGPoint(x: facing * 14, y: 28), life: 2, maxLife: 2,
                    text: "z", color: Config.lineColor, size: .random(in: 12...17)))
            }
            stateTimer -= dt
            if stateTimer <= 0 { say(Lines.wake.randomElement()!); set(.idle, for: 2) }
        case .airborne:
            if look.home == .shelf, origin.y < groundY {
                // 선반 아래에 놓으면 풍선처럼 둥실 올라가 선반에 앉는다
                vel.y = min(700, vel.y + Config.gravity * 0.7 * dt)
                vel.x *= 0.98
                origin.x = min(maxX, max(minX, origin.x + vel.x * dt))
                origin.y += vel.y * dt
                if origin.y >= groundY {
                    origin.y = groundY
                    vel = .zero
                    squash = 0.12
                    set(.idle, for: .random(in: 1...2))
                    if userMoved { userMoved = false; rememberScreen() }
                }
                break
            }
            vel.y -= Config.gravity * dt
            origin.x += vel.x * dt
            origin.y += vel.y * dt
            vel.x *= 0.995
            if origin.x < minX { origin.x = minX; vel.x = abs(vel.x) * 0.6 }
            if origin.x > maxX { origin.x = maxX; vel.x = -abs(vel.x) * 0.6 }
            if origin.y <= groundY {
                origin.y = groundY
                let impact = -vel.y
                squash = min(0.5, impact / 2200)
                if impact > 500 {
                    vel.y = impact * 0.35
                    if impact > 1400 { say(Lines.landed.randomElement()!); dizzyTime = 1.8 }
                } else {
                    vel = .zero
                    set(.idle, for: .random(in: 1...2.5))
                    if userMoved { userMoved = false; rememberScreen() }
                }
            }
        case .dragging:
            break
        case .drinking:
            stateTimer -= dt
            if Int.random(in: 0..<3) == 0 {
                particles.append(Particle(
                    pos: CGPoint(x: cx + 40, y: gy + 116),   // 물뿌리개는 늘 오른쪽
                    vel: CGPoint(x: -.random(in: 0...20), y: -95), life: 0.55, maxLife: 0.55,
                    text: "•", color: Config.canColor, size: 11))
            }
            if stateTimer <= 0 {
                hunger = 0
                let now = clock()
                let yesterday = look.streakYesterday(today: now, lastWater: growth.lastWaterDay)
                let wasLastLeaf = growth.leaves == 1
                let wiltBefore = CGFloat(min(1, growth.neglect / Config.neglectPerLeaf))
                let soggyChange = growth.handWatered(today: dayString(now), thirsty: feedThirsty)
                let change = growth.watered(today: dayString(now), yesterday: yesterday)
                if let gift = look.recordStreak(growth.streak) { pendingGift = gift }
                if look.dropPastVacation(today: dayString(now)) { look.save() }
                if let soggyChange {
                    applyGrowth(soggyChange)                     // 물을 너무 자주 주면 그 얘기부터
                } else if wasLastLeaf {
                    startRevive(from: wiltBefore, change: change)
                } else if change != nil {
                    applyGrowth(change)
                } else {
                    say(waterOn ? "시원하다!\n당신도 물 한 잔 마셔요 💧" : Lines.fed.randomElement()!)
                    if waterOn { waterSince = now }   // 같이 마시자고 했으니 물 마시기 알림도 여기서 다시 센다
                    for _ in 0..<4 { spawnHeart() }
                }
                set(.happy, for: 1.6)
            }
        case .happy:
            stateTimer -= dt
            if stateTimer <= 0 { set(.idle, for: 2) }
        }

        lookAtMouseIfNear()
        dodgeStep(dt)
        heldStep(dt)
        fireworkStep(dt)
        faceStep(dt)
        squash += (0 - squash) * min(1, dt * 9)

        particles = particles.compactMap { p in
            var p = p
            p.life -= dt
            guard p.life > 0 else { return nil }
            p.pos.x += p.vel.x * dt
            p.pos.y += p.vel.y * dt
            return p
        }

        if window.frame.origin != origin { window.setFrameOrigin(origin) }
        if !isHidden { view.needsDisplay = true }
    }

    /// 펫 눈 위치에서 마우스까지의 벡터 (화면 좌표)
    func mouseOffset(eyeY: CGFloat, mouse m: CGPoint = NSEvent.mouseLocation) -> CGPoint? {
        return CGPoint(x: m.x - (origin.x + ox), y: m.y - (origin.y + (gy + eyeY) * scale))
    }

    /// 마우스가 가까이 오면 멈춰 서서 마우스 쪽으로 몸을 돌린다
    func lookAtMouseIfNear() {
        guard state == .idle || state == .walking,
              let d = mouseOffset(eyeY: Config.eyeY),
              hypot(d.x, d.y) < Config.lookRadius else { return }
        if state == .walking, !followMouse { set(.idle, for: .random(in: 1.5...3)) }
        if state == .idle, abs(d.x) > 8 { facing = d.x > 0 ? 1 : -1 }
    }

    /// 마우스 따라오기: 자리는 그대로, 멀리 있어도 얼굴(눈동자)만 마우스를 따라간다
    func followStep(_ dt: CGFloat, mouse: CGPoint = NSEvent.mouseLocation) {
        if state == .walking { set(.idle, for: .infinity) }
        let dx = mouse.x - (origin.x + ox)
        if abs(dx) > 8 { facing = dx > 0 ? 1 : -1 }
    }

    // MARK: 마우스

    func mouseDown(_ e: NSEvent) {
        wakeFrames()
        lastInteraction = clock()
        let m = NSEvent.mouseLocation
        grabOffset = CGPoint(x: m.x - origin.x, y: m.y - origin.y)
        dragMoved = false
        lastDragPos = m
        lastDragTime = e.timestamp
        dragVel = .zero
    }

    func mouseDragged(_ e: NSEvent) {
        let m = NSEvent.mouseLocation
        if !dragMoved, hypot(m.x - origin.x - grabOffset.x, m.y - origin.y - grabOffset.y) < 3 { return }
        if !dragMoved {
            dragMoved = true
            say(Lines.grabbed.randomElement()!, duration: 1.5)
        }
        state = .dragging
        origin = CGPoint(x: m.x - grabOffset.x, y: m.y - grabOffset.y)
        let dt = max(0.001, e.timestamp - lastDragTime)
        let v = CGPoint(x: (m.x - lastDragPos.x) / dt, y: (m.y - lastDragPos.y) / dt)
        dragVel = CGPoint(x: dragVel.x * 0.5 + v.x * 0.5, y: dragVel.y * 0.5 + v.y * 0.5)
        if abs(v.x) > 30 { facing = v.x > 0 ? 1 : -1 }
        lastDragPos = m
        lastDragTime = e.timestamp
    }

    func mouseUp(_ e: NSEvent) {
        lastInteraction = clock()
        if dragMoved {
            vel = CGPoint(x: max(-1400, min(1400, dragVel.x)), y: max(-1400, min(1400, dragVel.y)))
            state = .airborne
            userMoved = true
            thrown = true
            return
        }
        // 더블클릭이면 오늘 일정, 한 번이면 (더블클릭이 아닌 게 확실해진 뒤) 쓰다듬기
        pendingClick?.cancel()
        if e.clickCount >= 2 {
            pendingClick = nil
            if look.workOn { showToday() }
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.pet() }
        pendingClick = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: work)
    }

    // MARK: 그리기

    func draw() {
        drawnMotion = false
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bw = Config.bodySize.width, bh = Config.bodySize.height
        let decor = look.decorOn
        let weather = decor && look.skyOn   // 날씨·배경 그림
        let sc = scene

        var sx: CGFloat = 1 + squash * 0.3
        var sy: CGFloat = 1 - squash * 0.3
        var bob: CGFloat = 0
        var tilt: CGFloat = 0
        // 방치 정도: 목마름이 꽉 찬 채로 지난 시간 / 잎 하나가 지는 시간 (0 → 1 로 점점 마른다)
        let fade = revive * revive                                 // 되살아나기: 처음엔 빠르게, 끝은 부드럽게
        let wilt = max(CGFloat(min(1, growth.neglect / Config.neglectPerLeaf)), fade * reviveWilt)
        var droop: CGFloat = (hunger > 0.75 ? 0.35 : 0) + wilt * 0.45   // 목마르면 처지고, 방치될수록 더 처진다
        var sway = sin(time * 1.4) * 0.06
        var bend: CGFloat = 0   // 바람에 휘는 정도: +면 줄기 끝은 오른쪽, 잎은 시계 방향 (그림 좌표)
        switch state {
        case .idle: sy *= 1 + sin(time * 2.2) * 0.012
        case .walking: bob = abs(sin(time * 11)) * 3; sway = sin(time * 11) * 0.12
        case .sleeping: droop += 0.45; sway = sin(time * 0.8) * 0.03
        case .dragging: tilt = sin(time * 7) * 0.14; sway = sin(time * 9) * 0.25
        case .drinking: sway = sin(time * 3) * 0.08; droop *= max(0, stateTimer / 3.2)
        case .happy: bob = abs(sin(time * 9)) * 5; sway = sin(time * 14) * 0.2; droop = 0
        case .airborne: sy *= 1.04; sx *= 0.97; sway = 0.2
        }
        if revive > 0 { droop = max(droop, fade * (0.35 + reviveWilt * 0.45)); sway *= 0.3 }   // 천천히 펴진다

        // 햇빛 쬐기: 잎을 활짝, 배터리 부족: 축 처짐, CPU 바쁨: 바들바들
        let sunK = min(1, sunTime / 0.6, (Config.sunDuration - sunTime) / 0.6)
        if sunTime > 0 { droop -= 0.4 * sunK }
        if lowBattery, state == .idle || state == .walking { droop += 0.25 }
        if cpuBusy, state == .idle { sway += sin(time * 22) * 0.03 }

        // 마우스를 피하는 중: 반대쪽으로 몸을 빼고 움츠린다
        var dodgeShift: CGFloat = 0
        if dodge > 0.001, state != .sleeping {
            tilt -= dodgeSide * 0.17 * dodge
            bend += dodgeSide * 0.22 * dodge
            dodgeShift = dodgeSide * 9 * dodge
            sy *= 1 - 0.07 * dodge
            sway *= 1 - dodge
        }

        // 혼자 놀기: 몸짓
        let k = anticAmount
        switch antic {
        case .yawn?: sy *= 1 + 0.05 * k
        case .stretch?: sy *= 1 + 0.07 * k; droop -= 0.45 * k; sway *= 1 - k
        case .hum?: sway = sin(time * 3.2) * 0.13 * k + sway * (1 - k)
        case .doze?: droop += 0.3 * k; tilt = sin(time * 1.6) * 0.04 * k
        case nil: break
        }

        // 그림자
        if state != .dragging && state != .airborne {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.12).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - bw * 0.5, y: gy - 5, width: bw, height: 9))
        }

        // 배경 장식: 마우스가 빈 자리에 오면 비쳐 보이게 흐려진다.
        // 잡거나 던진 동안은 창째 움직여 비·눈·구름이 화분에 붙어 다니는 것처럼 보이니 걷어 둔다 (heldFade)
        if heldFade < 1 {
            beginBackFade(ctx, hide: heldFade)
            if sunTime > 0 { drawSun(ctx, alpha: sunK) }

            // 밤하늘 별, 흐린 날 구름 (창 좌표)
            if weather, sc.part == .night, sc.sunny { drawStars(ctx) }
            // 해 질 녘 해와 구름은 모양이 거의 안 바뀐다: 한 번 그려 둔 그림을 붙인다 (그라데이션·투명 레이어를 매 프레임 다시 그리지 않게)
            if weather, sc.part == .evening, sc.sunny {
                let minute = Int((sc.duskProgress * 120).rounded())   // 해는 1분에 한 번만 내려간다
                drawSprite(ctx, key: "sunset|\(minute)", rect: CGRect(x: cx - 128, y: gy - 6, width: 84, height: 70)) { c in
                    drawSunset(c, progress: sc.duskProgress)
                }
            }
            if weather, sc.sky == .cloudy {
                let at = CGPoint(x: cx - 82 + sin(time * 0.25) * 8, y: gy + 178)
                let box = CGRect(x: -32, y: -14, width: 64, height: 40)
                drawSprite(ctx, key: "cloud", rect: box.offsetBy(dx: at.x, dy: at.y), anchor: box) { c in
                    drawCloud(c, at: .zero)
                }
            }
            // 비·눈·꽃잎·바람은 잎새 뒤로 지나간다 (화분·얼굴·알약 글자 위를 가로지르면 지저분해 보인다)
            for p in particles where Particle.weather.contains(p.text) { drawParticle(ctx, p) }
            endBackFade(ctx)
        }

        // 해 질 녘에는 잎새 전체에 노을빛을 얹는다
        let dusk = weather && sc.part == .evening && sc.sunny
        if dusk { ctx.beginTransparencyLayer(auxiliaryInfo: nil) }

        ctx.saveGState()
        let baseCTM = ctx.ctm
        ctx.translateBy(x: cx + dodgeShift, y: gy + bob)
        if tilt != 0 { ctx.translateBy(x: 0, y: bh / 2); ctx.rotate(by: tilt); ctx.translateBy(x: 0, y: -bh / 2) }
        ctx.scaleBy(x: sx, y: sy)   // 식물·화분은 좌우로 뒤집지 않는다 (얼굴만 facing 쪽으로 돌린다)
        var potToView = ctx.ctm.concatenating(baseCTM.inverted())   // 화분 좌표 → 창 좌표 (눈 쌓인 자리를 노을빛에서 뺄 때)

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let potLine = Config.potLine.cgColor

        // 비 오는 날: 비를 반기며 잎을 활짝 편다 (선인장은 비가 별로)
        let species = growth.species
        let rainJoy = weather && sc.rainy && species.likesRain
        if rainJoy, state == .idle || state == .walking { droop -= 0.35 }
        // 과습: 물에 불어 축 처진다
        droop += CGFloat(max(0, growth.soggy - 0.3)) * 0.45

        // 화분 크기는 늘 같다 (화면을 더 차지하지 않게). 모양은 고른 디자인
        ctx.saveGState()
        potToView = ctx.ctm.concatenating(baseCTM.inverted())

        drawPot(ctx, design: growth.pot, line: potLine)
        let soil = Config.soilColor.blended(withFraction: wilt * 0.7, of: Config.drySoilColor) ?? Config.soilColor
        let wetSoil = soil.blended(withFraction: CGFloat(growth.soggy) * 0.5, of: NSColor(calibratedRed: 0.18, green: 0.12, blue: 0.09, alpha: 1)) ?? soil
        ctx.setFillColor(wetSoil.cgColor)
        ctx.fillEllipse(in: CGRect(x: -31, y: 54, width: 62, height: 8))
        if growth.soggy >= 0.5 {
            // 과습: 흙 위에 고인 물웅덩이
            ctx.setFillColor(Config.canColor.withAlphaComponent(0.75).cgColor)
            ctx.fillEllipse(in: CGRect(x: 8, y: 56, width: 16, height: 4))
            ctx.fillEllipse(in: CGRect(x: -22, y: 55.5, width: 10, height: 3.5))
        }
        if decor, sc.snowCover { drawSnowRim(ctx) }
        ctx.restoreGState()

        // 식물 (종류마다 다르게)
        // 잎 색: 목마르면 누레지고(thirst), 방치될수록 갈색으로 마른다(wilt), 과습이면 노랗게 뜬다. 가을엔 잎 끝이 단풍 든다
        let thirst = max(min(1, max(0, (hunger - 0.6) / 0.4)), fade)
        let pose = PlantPose(
            n: max(1, min(5, reviveLeaves ?? growth.leaves)), droop: droop, sway: sway, bend: bend, wilt: wilt, thirst: thirst,
            soggy: CGFloat(growth.soggy),
            autumnTip: plantSeason(sc).on && plantSeason(sc).season == .autumn
                ? (Config.autumnColor.blended(withFraction: wilt * 0.6, of: Config.witheredColor) ?? Config.autumnColor) : nil,
            dew: decor && sc.part == .morning && !sc.rainy && sc.sky != .snow,
            rainJoy: rainJoy, stature: currentStature())
        ctx.saveGState()
        let shape: PlantShape
        switch species {
        case .sprout, .sunflower: shape = drawStemPlant(ctx, pose, species: species, sc: sc)
        case .cactus: shape = drawCactus(ctx, pose)
        case .cherry: shape = drawCherry(ctx, pose, sc: sc)
        }
        if rainJoy, heldFade < 1 { drawSplashes(ctx, tip: shape.tip, alpha: 1 - heldFade) }   // 잡혀 있으면 비가 안 보이니 튀는 빗방울도 걷는다
        if decor, sc.holiday == .christmas { drawLights(ctx, along: shape.along) }
        ctx.restoreGState()
        plantTop = shape.top

        // 토분 테두리 꾸미기: 리본, 모자
        ctx.saveGState()
        if look.has(.ribbon) { drawRibbon(ctx) }
        drawHeadwear(ctx, decor: decor, scene: sc)
        ctx.restoreGState()

        // 바닥 소품: 오른쪽 이름표, 왼쪽 기념일 물건
        if look.has(.nameTag) { drawNameTag(ctx) }
        if decor, sc.holiday == .birthday { drawnMotion = true; drawCake(ctx, at: CGPoint(x: -64, y: 0)) }   // 촛불이 초당 2번 일렁인다
        if decor, sc.holiday == .seollal { drawLuckyPouch(ctx, at: CGPoint(x: -62, y: 0)) }
        if decor, sc.holiday == .christmas { drawGift(ctx, at: CGPoint(x: -62, y: 0)) }

        // 물뿌리개 (물 주는 중)
        if state == .drinking {
            ctx.saveGState()
            ctx.translateBy(x: 54, y: 124)
            ctx.rotate(by: 0.75 + sin(time * 3) * 0.05)
            let can = CGPath(roundedRect: CGRect(x: -2, y: -10, width: 26, height: 18), cornerWidth: 4, cornerHeight: 4, transform: nil)
            ctx.setFillColor(Config.canColor.cgColor); ctx.addPath(can); ctx.fillPath()
            ctx.setStrokeColor(potLine); ctx.setLineWidth(2); ctx.addPath(can); ctx.strokePath()
            ctx.setLineWidth(4); ctx.move(to: CGPoint(x: 0, y: -4)); ctx.addLine(to: CGPoint(x: -16, y: 4)); ctx.strokePath()
            ctx.setLineWidth(2.5)
            ctx.addArc(center: CGPoint(x: 11, y: 8), radius: 8, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        }

        ctx.saveGState()
        drawFace(ctx, thirst: thirst, wilt: wilt)

        // 더운 날 땀방울
        if (weather && sc.hot) || cpuBusy, state == .idle || state == .walking, antic == nil {
            let t = (time * 0.5).truncatingRemainder(dividingBy: 1)
            drawDrop(ctx, at: CGPoint(x: 22, y: 40 - t * 10), size: 6.5, alpha: 1 - t * 0.5)
        }
        ctx.restoreGState()
        ctx.restoreGState()

        if dusk {
            // 눈은 노을빛에서 빼서 늘 하얗게 둔다
            ctx.saveGState()
            if decor, sc.snowCover {
                ctx.addRect(CGRect(origin: .zero, size: Config.windowSize))
                ctx.addPath(Pet.snowOutline().copy(using: [potToView]) ?? Pet.snowOutline())
                ctx.clip(using: .evenOdd)
            }
            ctx.setBlendMode(.sourceAtop)
            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.2, alpha: 0.26).cgColor)
            ctx.fill(CGRect(origin: .zero, size: Config.windowSize))
            ctx.restoreGState()
            ctx.endTransparencyLayer()
        }

        if look.has(.butterfly) { drawButterfly(ctx) }

        // 집중 남은 시간(오른쪽)·슬랙 새 메시지(왼쪽): 토분 옆 작은 표
        if let left = focusMinutesLeft {
            drawPill(ctx, "🎯 \(left)분", at: CGPoint(x: cx + 80, y: gy + 66))
        } else if vacation {
            drawPill(ctx, "🏖 휴가", at: CGPoint(x: cx + 80, y: gy + 66))
        } else if restDay {
            drawPill(ctx, "☕ 주말", at: CGPoint(x: cx + 80, y: gy + 66))
        } else if let ot = overtime, state != .sleeping {
            drawPill(ctx, Pet.overtimeLabel(ot), at: CGPoint(x: cx + 80, y: gy + 66))
        }
        if overtime != nil, state != .sleeping, state != .dragging, state != .airborne {
            drawMug(ctx, at: CGPoint(x: cx + 50, y: gy))   // 화분 옆 커피 한 잔
        }
        if look.slackOn, look.workOn, let badge = slackBadge {
            drawPill(ctx, badge.isEmpty ? "💬" : "💬 \(badge)", at: CGPoint(x: cx - 80, y: gy + 66))
        }

        // 파티클 (날씨 파티클은 위에서 배경과 함께 그렸다)
        beginBackFade(ctx)
        for p in particles where !Particle.weather.contains(p.text) { drawParticle(ctx, p) }
        endBackFade(ctx)

        // 말풍선
        if let message {
            drawBubble(message, ctx: ctx, top: gy + bob + (plantTop + 24) * sy,
                       roof: (currentScreen.maxY - origin.y) / scale)
        }
    }

    /// 파티클 하나. 날씨 파티클은 창 가장자리 띠에서 흐려진다
    func drawParticle(_ ctx: CGContext, _ p: Particle) {
        let weather = Particle.weather.contains(p.text)
        if weather {
            let band: CGFloat = 28
            let w = Config.windowSize.width, h = Config.windowSize.height
            let edge = min(p.pos.x, w - p.pos.x, p.pos.y, h - p.pos.y) / band
            guard edge > 0 else { return }
            ctx.saveGState()
            if edge < 1 { ctx.setAlpha(edge * edge * (3 - 2 * edge)) }   // 부드럽게 (smoothstep)
        }
        defer { if weather { ctx.restoreGState() } }
        if p.text == Particle.coin {
            // 앞뒤로 뒤집히며 납작해졌다 둥글어진다. 끝에서 스르르 사라진다
            let flip = max(0.15, abs(cos(p.life * 9 + p.size)))
            let r = CGRect(x: p.pos.x - p.size / 2 * flip, y: p.pos.y - p.size / 2, width: p.size * flip, height: p.size)
            ctx.saveGState()
            ctx.setAlpha(min(1, p.life / p.maxLife * 2.5))
            ctx.setFillColor(p.color.cgColor); ctx.fillEllipse(in: r)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.78, green: 0.55, blue: 0.12, alpha: 1).cgColor); ctx.setLineWidth(1.1)
            ctx.strokeEllipse(in: r)
            ctx.restoreGState()
            return
        }
        if p.text == Particle.rainStreak {
            // 빗줄기는 떨어지는 방향과 같은 방향의 짧은 선. 60번보다 느리게(30·20번) 그릴 때는 더 움직인 만큼 꼬리를 늘린다
            let speed = max(1, hypot(p.vel.x, p.vel.y))
            let d = CGPoint(x: p.vel.x / speed * p.size, y: p.vel.y / speed * p.size)
            let tail = CGPoint(x: p.vel.x * blurTime, y: p.vel.y * blurTime)
            ctx.setStrokeColor(p.color.withAlphaComponent(p.color.alphaComponent * min(1, p.life / p.maxLife * 1.5)).cgColor)
            ctx.setLineWidth(1 + p.color.alphaComponent); ctx.setLineCap(.round)   // 가까운(진한) 빗줄기일수록 굵게
            ctx.move(to: CGPoint(x: p.pos.x - d.x / 2 - tail.x, y: p.pos.y - d.y / 2 - tail.y))
            ctx.addLine(to: CGPoint(x: p.pos.x + d.x / 2, y: p.pos.y + d.y / 2))
            ctx.strokePath()
            return
        }
        drawText(p.text, at: p.pos, size: p.size, color: p.color.withAlphaComponent(min(1, p.life / p.maxLife * 1.5)))
    }

    // MARK: 그려 둔 그림 (스프라이트)

    private var sprites: [String: CGImage] = [:]

    /// draw 로 그린 그림을 화면 해상도 그대로 한 번만 그려 두고, 다음부터는 rect 자리에 붙인다.
    /// anchor: 그림을 그릴 때 쓰는 자리 (rect 와 크기가 같다). 주지 않으면 rect 그대로 그린다
    func drawSprite(_ ctx: CGContext, key: String, rect: CGRect, anchor: CGRect? = nil, draw: (CGContext) -> Void) {
        let k = max(1, (ctx.ctm.a * ctx.ctm.a + ctx.ctm.b * ctx.ctm.b).squareRoot())   // 창 좌표 1pt 가 몇 픽셀인지
        let space = window.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        let src = anchor ?? rect
        let fullKey = "\(key)|\(k)|\(space.name.map { $0 as String } ?? "")|\(src.origin.x),\(src.origin.y)"
        if sprites[fullKey] == nil {
            if sprites.count > 32 { sprites.removeAll() }
            let w = Int((src.width * k).rounded(.up)), h = Int((src.height * k).rounded(.up))
            guard let bmp = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { draw(ctx); return }
            bmp.scaleBy(x: k, y: k)
            bmp.translateBy(x: -src.minX, y: -src.minY)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bmp, flipped: false)
            draw(bmp)
            NSGraphicsContext.restoreGraphicsState()
            sprites[fullKey] = bmp.makeImage()
        }
        guard let img = sprites[fullKey] else { draw(ctx); return }
        ctx.draw(img, in: CGRect(x: rect.minX, y: rect.minY, width: CGFloat(img.width) / k, height: CGFloat(img.height) / k))
    }

    /// 배경 장식을 흐리게 그리기 시작/끝 (흐려지지 않았으면 아무것도 안 한다)
    /// hide: 그만큼 더 흐리게 (1 이면 안 보인다). 잡거나 던진 동안 배경 날씨를 걷을 때 쓴다
    func beginBackFade(_ ctx: CGContext, hide: CGFloat = 0) {
        let alpha = (1 - 0.85 * backFade) * (1 - hide)
        guard alpha < 1, !backFadeOpen else { return }
        backFadeOpen = true
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    }
    func endBackFade(_ ctx: CGContext) {
        guard backFadeOpen else { return }
        backFadeOpen = false
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    enum Eyes { case open, closed, happy, round, half, squeeze, sparkle, heart, wink, dizzy }
    enum Mouth { case smile, grin, frown, flat, o, yawn, drink, tongue, wavy, pout }
    enum Brows { case none, sad, focused, raised }
    /// 가끔 혼자 짓는 표정 (혼자 놀기를 켰을 때, 몇십 초에 한 번 잠깐)
    enum Quirk: CaseIterable { case wink, tongue, content, curious, whistle }

    struct Face: Equatable { var eyes: Eyes; var mouth: Mouth; var brows: Brows; var cheek: CGFloat; var tired: Bool }

    /// 지금 지을 얼굴을 정한다. 잠·물 마시기·놀람 같은 상태는 그대로 짓고,
    /// 서 있거나 걸을 때는 기분(회의·집중·목마름·월급날·혼잣 표정·날씨·요일 등 앞선 하나) → 혼자 놀기 몸짓 → 쓰다듬은 뒤 → 움찔 순서로 덮는다.
    /// 세게 떨어져 어질어질하면 마지막에 모두 덮는다
    func face(thirst: CGFloat, wilt: CGFloat) -> Face {
        var eyes = Eyes.open, mouth = Mouth.smile, brows = Brows.none
        var cheek: CGFloat = 1
        var tired = false
        switch state {
        case .sleeping: eyes = .closed; mouth = .flat
        case .happy: eyes = .happy; mouth = .grin; cheek = 1.5
        case .drinking: eyes = .happy; mouth = .drink
        case .dragging, .airborne:
            eyes = .round; mouth = .o
            if let c = cheer, state == .airborne, !thrown, pendingMeeting == nil { eyes = c; mouth = c == .wink ? .tongue : .grin; cheek = 1.6 }   // 쓰다듬어 줘서 폴짝
        case .idle, .walking:
            let cal = Calendar.current, now = clock()
            let hour = cal.component(.hour, from: now), weekday = cal.component(.weekday, from: now)
            let workday = look.workOn && !restDay
            let nowMin = hour * 60 + cal.component(.minute, from: now)
            // 심심함은 오늘 10시부터 센다 (어젯밤·주말 사이는 빼고), 퇴근 전까지만
            let tenAM = cal.date(bySettingHour: 10, minute: 0, second: 0, of: now) ?? now
            let ignored = now.timeIntervalSince(max(lastInteraction, tenAM))
            if pendingMeeting != nil {
                eyes = .round; mouth = .o                        // 회의 알림: 놀란 눈
            } else if focusEnd != nil {
                brows = .focused; mouth = .flat                  // 집중: 진지한 눈썹
            } else if failTimer > 0 {
                brows = .sad; mouth = .frown                     // 터미널 작업 실패: 시무룩
            } else if sunTime > 0 {
                eyes = .happy; mouth = .grin; cheek = 1.5        // 햇빛: 눈부시게 행복
            } else if growth.soggy >= 0.5 {
                brows = .sad; mouth = .flat; cheek = 0.6         // 과습: 물에 불어 기운 없음
            } else if overtime != nil {
                eyes = .half; mouth = .flat; cheek = 0.5; tired = true   // 야근: 퀭한 눈에 다크서클
            } else if lowBattery {
                eyes = .half; mouth = .flat                      // 배터리 부족: 졸림
            } else if scene.holiday == .payday, look.decorOn, thirst <= 0.5, wilt <= 0.35 {
                eyes = .happy; mouth = .grin; cheek = 1.6        // 월급날: 신났다 (목마르면 목마른 얼굴이 먼저)
            } else if look.decorOn, look.skyOn, scene.rainy, !growth.species.likesRain {
                brows = .sad; mouth = .flat                      // 선인장: 비는 별로
            } else if look.decorOn, look.skyOn, scene.rainy {
                mouth = .grin; cheek = 1.5                       // 비: 반갑다
            } else if thirst > 0.5 || wilt > 0.35 {
                brows = .sad; mouth = .frown; cheek = 0.4        // 목마름: 시무룩
            } else if paydayEve, scene.holiday == nil, look.decorOn {
                eyes = .half; brows = .sad; cheek = 0.7          // 월급 전날: 지쳤지만 웃는다
            } else if let q = quirk {
                switch q {                                       // 가끔 혼자 짓는 표정
                case .wink: eyes = .wink; mouth = .grin
                case .tongue: eyes = .happy; mouth = .tongue     // 메롱
                case .content: eyes = .happy; cheek = 1.5        // 흐뭇
                case .curious: eyes = .round; brows = .raised; mouth = .o   // 갸웃?
                case .whistle: eyes = .closed; mouth = .pout     // 휘파람
                }
            } else if look.decorOn, look.skyOn, scene.hot {
                mouth = .tongue                                  // 더운 날: 헥헥 (땀방울은 따로 흐른다)
            } else if look.decorOn, look.skyOn, scene.cold {
                mouth = .wavy; cheek = 1.8                       // 추운 날: 덜덜, 볼이 빨갛다
            } else if hunger < 0.2 {
                mouth = .grin; cheek = 1.6                       // 물 마신 지 얼마 안 됨: 볼 빨간 미소
            } else if growth.fruit > 0 {
                eyes = .sparkle                                  // 열매가 열렸다: 자랑하고 싶어 반짝반짝
            } else if workday, weekday == 6, hour >= 15, nowMin < look.offWork {
                eyes = .sparkle; mouth = .grin                   // 금요일 오후: 퇴근이 코앞
            } else if workday, weekday == 2, hour >= Config.nightEnd, hour < 12 {
                eyes = .half; brows = .sad; mouth = .flat        // 월요일 아침: 월요병
            } else if workday, ignored > 3 * 3600, nowMin < look.offWork {
                mouth = .pout                                    // 세 시간 넘게 안 놀아 줬다: 뾰로통
            }
            switch antic {
            case .yawn?: eyes = .closed; mouth = .yawn
            case .stretch?: eyes = .happy
            case .hum?: eyes = .happy; mouth = .o
            case .doze?: eyes = .half; mouth = .flat; brows = .none
            case nil: break
            }
            if let c = cheer, cheerTime > 0, pendingMeeting == nil {
                eyes = c; mouth = c == .wink ? .tongue : .grin; cheek = 1.6; brows = .none; tired = false   // 쓰다듬은 뒤: 기뻐서
            }
            if dodge > 0.25, pendingMeeting == nil {
                eyes = dodge > 0.85 ? .squeeze : .round; mouth = .o; brows = .none; cheek = 1.3; tired = false   // 이크! 놀라 움찔
            }
        }

        if dizzyTime > 0, state == .idle || state == .airborne {
            eyes = .dizzy; mouth = .wavy; brows = .none; cheek = 1; tired = false   // 세게 떨어져 어질어질 (눈이 빙글빙글 돈다)
        }

        return Face(eyes: eyes, mouth: mouth, brows: brows, cheek: cheek, tired: tired)
    }

    /// 얼굴을 그린다 (고르는 건 face)
    func drawFace(_ ctx: CGContext, thirst: CGFloat, wilt: CGFloat) {
        let f = face(thirst: thirst, wilt: wilt)
        let eyes = f.eyes, mouth = f.mouth, brows = f.brows, cheek = f.cheek, tired = f.tired
        if eyes == .dizzy { drawnMotion = true }
        let line = Config.lineColor.cgColor
        let faceX: CGFloat = 3 * facing   // 바라보는 쪽으로 얼굴이 살짝 옮겨 간다
        let eyeY = Config.eyeY
        // 마우스가 가까이 있을 때(따라오기를 켜면 멀리서도) 눈동자가 마우스를 따라간다
        var look = CGPoint.zero
        if let toMouse = mouseOffset(eyeY: eyeY), followMouse || hypot(toMouse.x, toMouse.y) < Config.lookRadius {
            let len = max(1, hypot(toMouse.x, toMouse.y))
            look = CGPoint(x: toMouse.x / len * 2.5, y: toMouse.y / len * 2)
        }

        for side in [CGFloat(-1), 1] {
            let ex = faceX + side * 12
            ctx.setFillColor(Config.cheekColor.withAlphaComponent(min(0.9, 0.55 * cheek)).cgColor)
            let cw = 12 * (cheek > 1 ? 1.15 : 1)
            ctx.fillEllipse(in: CGRect(x: ex + side * 6 - cw / 2, y: 15, width: cw, height: 7))

            if tired {   // 다크서클
                ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.35, blue: 0.55, alpha: 0.45).cgColor)
                ctx.setLineWidth(1.6); ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: ex - 4.5, y: eyeY - 5))
                ctx.addQuadCurve(to: CGPoint(x: ex + 4.5, y: eyeY - 5), control: CGPoint(x: ex, y: eyeY - 8.5))
                ctx.strokePath()
            }
            ctx.setStrokeColor(line); ctx.setLineWidth(2.4)
            switch eyes {
            case .closed:
                ctx.move(to: CGPoint(x: ex - 4, y: eyeY + 1))
                ctx.addQuadCurve(to: CGPoint(x: ex + 4, y: eyeY + 1), control: CGPoint(x: ex, y: eyeY - 4))
                ctx.strokePath()
            case .happy:
                ctx.move(to: CGPoint(x: ex - 4, y: eyeY - 2))
                ctx.addLine(to: CGPoint(x: ex, y: eyeY + 2))
                ctx.addLine(to: CGPoint(x: ex + 4, y: eyeY - 2))
                ctx.strokePath()
            case .round:
                ctx.setFillColor(.white)
                let r = CGRect(x: ex - 5, y: eyeY - 5, width: 10, height: 10)
                ctx.fillEllipse(in: r); ctx.strokeEllipse(in: r)
                ctx.setFillColor(line); ctx.fillEllipse(in: CGRect(x: ex - 2 + look.x * 0.5, y: eyeY - 2 + look.y * 0.5, width: 4, height: 4))
            case .squeeze:
                // 질끈 감은 눈: > <
                ctx.move(to: CGPoint(x: ex + side * 4, y: eyeY + 3.5))
                ctx.addLine(to: CGPoint(x: ex - side * 3, y: eyeY))
                ctx.addLine(to: CGPoint(x: ex + side * 4, y: eyeY - 3.5))
                ctx.strokePath()
            case .half:
                // 졸린 눈: 아래 반쪽만
                ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 1).cgColor)
                ctx.fillEllipse(in: CGRect(x: ex - 3.5, y: eyeY - 5, width: 7, height: 5))
                ctx.move(to: CGPoint(x: ex - 4.5, y: eyeY - 0.5)); ctx.addLine(to: CGPoint(x: ex + 4.5, y: eyeY - 0.5))
                ctx.strokePath()
            case .sparkle:
                // 반짝이는 큰 눈: 하이라이트 두 개
                let r = CGRect(x: ex - 4.6 + look.x, y: eyeY - 6 + look.y, width: 9.2, height: 12)
                ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 1).cgColor); ctx.fillEllipse(in: r)
                ctx.setFillColor(.white)
                ctx.fillEllipse(in: CGRect(x: r.minX + 1.2, y: r.maxY - 4.6, width: 3.6, height: 3.6))
                ctx.fillEllipse(in: CGRect(x: r.maxX - 3, y: r.minY + 1.6, width: 1.8, height: 1.8))
            case .heart:
                let h = CGMutablePath()
                h.move(to: CGPoint(x: ex, y: eyeY - 4.5))
                h.addCurve(to: CGPoint(x: ex, y: eyeY + 2.2), control1: CGPoint(x: ex - 7.5, y: eyeY + 0.5), control2: CGPoint(x: ex - 3.8, y: eyeY + 6.5))
                h.addCurve(to: CGPoint(x: ex, y: eyeY - 4.5), control1: CGPoint(x: ex + 3.8, y: eyeY + 6.5), control2: CGPoint(x: ex + 7.5, y: eyeY + 0.5))
                ctx.setFillColor(NSColor(calibratedRed: 0.93, green: 0.3, blue: 0.4, alpha: 1).cgColor)
                ctx.addPath(h); ctx.fillPath()
            case .wink:
                if side * facing > 0 {   // 바라보는 쪽 눈만 찡긋
                    ctx.move(to: CGPoint(x: ex - 4, y: eyeY - 2))
                    ctx.addLine(to: CGPoint(x: ex, y: eyeY + 2))
                    ctx.addLine(to: CGPoint(x: ex + 4, y: eyeY - 2))
                    ctx.strokePath()
                } else {
                    let r = CGRect(x: ex - 3.5 + look.x, y: eyeY - 5 + look.y, width: 7, height: 10)
                    ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 1).cgColor); ctx.fillEllipse(in: r)
                    ctx.setFillColor(.white)
                    ctx.fillEllipse(in: CGRect(x: r.minX + 1.2, y: r.maxY - 4, width: 3, height: 3))
                }
            case .dizzy:
                // 빙글빙글 소용돌이
                let spin = time * 7 * side
                let sp = CGMutablePath()
                for k in 0...28 {
                    let t = CGFloat(k) / 28, a = spin + t * 3.6 * .pi, r = 0.6 + t * 4.4
                    let pt = CGPoint(x: ex + cos(a) * r, y: eyeY + sin(a) * r)
                    if k == 0 { sp.move(to: pt) } else { sp.addLine(to: pt) }
                }
                ctx.setLineWidth(1.6); ctx.addPath(sp); ctx.strokePath(); ctx.setLineWidth(2.4)
            case .open:
                if blinking > 0 {
                    ctx.move(to: CGPoint(x: ex - 4, y: eyeY)); ctx.addLine(to: CGPoint(x: ex + 4, y: eyeY))
                    ctx.strokePath()
                } else {
                    let r = CGRect(x: ex - 3.5 + look.x, y: eyeY - 5 + look.y, width: 7, height: 10)
                    ctx.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 1).cgColor); ctx.fillEllipse(in: r)
                    ctx.setFillColor(.white)
                    ctx.fillEllipse(in: CGRect(x: r.minX + 1.2, y: r.maxY - 4, width: 3, height: 3))
                }
            }

            // 눈썹: 시무룩하면 바깥쪽이 처지고, 집중하면 안쪽이 내려간다
            ctx.setLineWidth(2)
            switch brows {
            case .sad:
                ctx.move(to: CGPoint(x: ex - side * 4, y: eyeY + 10)); ctx.addLine(to: CGPoint(x: ex + side * 4, y: eyeY + 7.5))
                ctx.strokePath()
            case .focused:
                ctx.move(to: CGPoint(x: ex - side * 4, y: eyeY + 7)); ctx.addLine(to: CGPoint(x: ex + side * 4, y: eyeY + 10))
                ctx.strokePath()
            case .raised:
                ctx.move(to: CGPoint(x: ex - 4, y: eyeY + 9)); ctx.addQuadCurve(to: CGPoint(x: ex + 4, y: eyeY + 9), control: CGPoint(x: ex, y: eyeY + 13.5))
                ctx.strokePath()
            case .none: break
            }
        }

        // 입
        let my: CGFloat = 16
        ctx.setStrokeColor(line); ctx.setLineWidth(2)
        let mouthFill = NSColor(calibratedRed: 0.6, green: 0.2, blue: 0.2, alpha: 1).cgColor
        switch mouth {
        case .drink:
            let open = (sin(time * 10) + 1) * 1.5
            ctx.setFillColor(mouthFill)
            ctx.fillEllipse(in: CGRect(x: faceX - 3, y: my - 2 - open, width: 6, height: 3 + open))
        case .yawn:
            let open = 2 + anticAmount * 7
            let r = CGRect(x: faceX - 3.5 - anticAmount, y: my + 1 - open, width: 7 + anticAmount * 2, height: open)
            ctx.setFillColor(mouthFill); ctx.fillEllipse(in: r); ctx.strokeEllipse(in: r)
        case .o:
            ctx.strokeEllipse(in: CGRect(x: faceX - 2.5, y: my - 3, width: 5, height: 5))
        case .flat:
            ctx.move(to: CGPoint(x: faceX - 3, y: my)); ctx.addLine(to: CGPoint(x: faceX + 3, y: my)); ctx.strokePath()
        case .frown:
            ctx.move(to: CGPoint(x: faceX - 4, y: my - 2))
            ctx.addQuadCurve(to: CGPoint(x: faceX + 4, y: my - 2), control: CGPoint(x: faceX, y: my + 2))
            ctx.strokePath()
        case .grin:
            // 활짝 웃는 입: 아래로 둥근 반달
            let p = CGMutablePath()
            p.move(to: CGPoint(x: faceX - 5, y: my + 1))
            p.addQuadCurve(to: CGPoint(x: faceX + 5, y: my + 1), control: CGPoint(x: faceX, y: my - 7))
            p.closeSubpath()
            ctx.setFillColor(mouthFill); ctx.addPath(p); ctx.fillPath()
            ctx.addPath(p); ctx.strokePath()
        case .smile:
            ctx.move(to: CGPoint(x: faceX - 5, y: my + 1))
            ctx.addQuadCurve(to: CGPoint(x: faceX, y: my), control: CGPoint(x: faceX - 2.5, y: my - 3))
            ctx.addQuadCurve(to: CGPoint(x: faceX + 5, y: my + 1), control: CGPoint(x: faceX + 2.5, y: my - 3))
            ctx.strokePath()
        case .tongue:
            // 웃는 입 아래로 혀를 빼꼼 (메롱·헥헥)
            let t = CGRect(x: faceX - 2.4 + facing * 0.8, y: my - 5.2, width: 4.8, height: 5.4)
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.55, blue: 0.6, alpha: 1).cgColor); ctx.fillEllipse(in: t)
            ctx.setLineWidth(1.4); ctx.strokeEllipse(in: t); ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: faceX - 5, y: my + 1))
            ctx.addQuadCurve(to: CGPoint(x: faceX + 5, y: my + 1), control: CGPoint(x: faceX, y: my - 2.5))
            ctx.strokePath()
        case .wavy:
            // 덜덜·어질어질: 물결 입
            ctx.move(to: CGPoint(x: faceX - 5, y: my))
            for i in 1...4 {
                let x = faceX - 5 + 2.5 * CGFloat(i)
                ctx.addQuadCurve(to: CGPoint(x: x, y: my), control: CGPoint(x: x - 1.25, y: my + (i % 2 == 0 ? -1.8 : 1.8)))
            }
            ctx.strokePath()
        case .pout:
            // 삐죽 내민 입 (휘파람·뾰로통): 바라보는 쪽으로 볼록한 3
            let f = facing
            ctx.move(to: CGPoint(x: faceX - f * 1.2, y: my + 3.4))
            ctx.addQuadCurve(to: CGPoint(x: faceX - f * 0.4, y: my), control: CGPoint(x: faceX + f * 3.6, y: my + 3.2))
            ctx.addQuadCurve(to: CGPoint(x: faceX - f * 1.2, y: my - 3.4), control: CGPoint(x: faceX + f * 3.6, y: my - 3.2))
            ctx.strokePath()
        }
    }

    // MARK: 꾸미기 그리기 (토분 좌표: 바닥 가운데가 원점, 위가 +y)

    /// 경로 안을 방사형 그라데이션으로 칠하고 테두리를 두른다 (꽃잎: 밑동 → 끝)
    func fillRadial(_ ctx: CGContext, _ path: CGPath, colors: [NSColor], stops: [CGFloat], center: CGPoint = .zero, radius: CGFloat, line: CGFloat = 1, lineColor: NSColor = Config.potLine) {
        ctx.saveGState(); ctx.addPath(path); ctx.clip()
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { $0.cgColor } as CFArray, locations: stops) {
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [.drawsAfterEndLocation])
        }
        ctx.restoreGState()
        if line > 0 { ctx.setStrokeColor(lineColor.cgColor); ctx.setLineWidth(ow(line)); ctx.addPath(path); ctx.strokePath() }
    }

    func fillStroke(_ ctx: CGContext, _ path: CGPath, _ fill: NSColor, width: CGFloat = 1.6, outline: Bool = true) {
        ctx.setFillColor(fill.cgColor); ctx.addPath(path); ctx.fillPath()
        ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(outline ? ow(width) : width); ctx.addPath(path); ctx.strokePath()
    }

    /// 화분에 핀 꽃은 잎·줄기·화분과 그림체를 맞춘다: 테두리는 잎만큼 굵게, 결·윤곽 같은 가는 선은 빼고 (도감 아이콘은 그대로 자세히)
    var potStyle = false
    func ow(_ w: CGFloat) -> CGFloat { potStyle && w >= 0.9 ? max(w, 1.2) : w }   // 큰 꽃잎 테두리만. 수국·물망초 같은 작은 꽃송이 테는 그대로 (굵히면 뭉개진다), 0 은 테두리 없음
    /// 가는 장식 선: 화분에선 그리지 않는다 (색을 지워 둔다. 다음 선은 늘 색부터 정한다)
    func fine(_ ctx: CGContext, _ w: CGFloat) {
        ctx.setLineWidth(w)
        if potStyle { ctx.setStrokeColor(NSColor.clear.cgColor) }
    }

    /// 뒤집힌 좌표계에서도 글자가 바로 보이게 쓴다
    func drawUprightText(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, color: NSColor) {
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        drawText(s, at: .zero, size: size, color: color)
        ctx.restoreGState()
    }

    func drawDrop(_ ctx: CGContext, at p: CGPoint, size: CGFloat, alpha: CGFloat = 1) {
        let d = CGMutablePath()
        d.move(to: CGPoint(x: p.x, y: p.y + size))
        d.addQuadCurve(to: CGPoint(x: p.x, y: p.y - size * 0.6), control: CGPoint(x: p.x + size, y: p.y - size * 0.4))
        d.addQuadCurve(to: CGPoint(x: p.x, y: p.y + size), control: CGPoint(x: p.x - size, y: p.y - size * 0.4))
        ctx.setFillColor(NSColor(calibratedRed: 0.62, green: 0.82, blue: 0.98, alpha: 0.9 * alpha).cgColor)
        ctx.addPath(d); ctx.fillPath()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.3, green: 0.5, blue: 0.75, alpha: alpha).cgColor)
        ctx.setLineWidth(1); ctx.addPath(d); ctx.strokePath()
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.9 * alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: p.x - size * 0.35, y: p.y - size * 0.1, width: size * 0.3, height: size * 0.3))
    }

    /// 집중을 마치면 오른쪽 위에 해가 떠서 빛살이 천천히 돈다
    func drawSun(_ ctx: CGContext, alpha: CGFloat) {
        let c = CGPoint(x: cx + 74, y: gy + 176)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: time * 0.6)
        ctx.setStrokeColor(NSColor(calibratedRed: 1, green: 0.7, blue: 0.15, alpha: 1).cgColor)
        ctx.setLineWidth(3); ctx.setLineCap(.round)
        for i in 0..<8 {
            let a = CGFloat(i) / 8 * 2 * .pi
            ctx.move(to: CGPoint(x: cos(a) * 19, y: sin(a) * 19)); ctx.addLine(to: CGPoint(x: cos(a) * 26, y: sin(a) * 26)); ctx.strokePath()
        }
        ctx.rotate(by: -time * 0.6)
        let disc = CGRect(x: -14, y: -14, width: 28, height: 28)
        ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.84, blue: 0.3, alpha: 1).cgColor); ctx.fillEllipse(in: disc)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.9, green: 0.58, blue: 0.1, alpha: 1).cgColor); ctx.setLineWidth(2); ctx.strokeEllipse(in: disc)
        // 해님도 웃는다
        ctx.setLineWidth(1.6)
        for x in [CGFloat(-5), 5] {
            ctx.move(to: CGPoint(x: x - 2.5, y: 2)); ctx.addQuadCurve(to: CGPoint(x: x + 2.5, y: 2), control: CGPoint(x: x, y: 5)); ctx.strokePath()
        }
        ctx.move(to: CGPoint(x: -4, y: -4)); ctx.addQuadCurve(to: CGPoint(x: 4, y: -4), control: CGPoint(x: 0, y: -8)); ctx.strokePath()
        ctx.restoreGState()
    }

    /// 바람 줄기: 가로선 끝이 동그랗게 말린 모양. side 쪽으로 날아간다

    /// 해 질 녘: 왼쪽 지평선에 걸친 해가 졸린 얼굴로 천천히 가라앉는다
    func drawSunset(_ ctx: CGContext, progress: CGFloat) {
        let horizon = gy + 4
        let r: CGFloat = 19
        let c = CGPoint(x: cx - 86, y: horizon + 8 - min(1, max(0, progress)) * 22)
        let line = NSColor(calibratedRed: 0.86, green: 0.42, blue: 0.16, alpha: 1)
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: horizon, width: Config.windowSize.width, height: Config.windowSize.height))
        // 은은한 빛무리
        let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [NSColor(calibratedRed: 1, green: 0.62, blue: 0.3, alpha: 0.35).cgColor,
                                       NSColor(calibratedRed: 1, green: 0.62, blue: 0.3, alpha: 0).cgColor] as CFArray,
                              locations: [0, 1])!
        ctx.drawRadialGradient(glow, startCenter: c, startRadius: r, endCenter: c, endRadius: r + 16, options: [])
        // 위쪽으로만 짧은 햇살
        ctx.setStrokeColor(NSColor(calibratedRed: 1, green: 0.6, blue: 0.25, alpha: 0.9).cgColor)
        ctx.setLineWidth(2.5); ctx.setLineCap(.round)
        for i in 0..<5 {
            let a = CGFloat.pi * (0.12 + 0.19 * CGFloat(i))
            ctx.move(to: CGPoint(x: c.x + cos(a) * (r + 5), y: c.y + sin(a) * (r + 5)))
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * (r + 10), y: c.y + sin(a) * (r + 10)))
            ctx.strokePath()
        }
        // 해: 위는 주황, 아래로 갈수록 붉게
        let disc = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        ctx.saveGState()
        ctx.addEllipse(in: disc); ctx.clip()
        let body = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [NSColor(calibratedRed: 1, green: 0.74, blue: 0.32, alpha: 1).cgColor,
                                       NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.24, alpha: 1).cgColor] as CFArray,
                              locations: [0, 1])!
        ctx.drawLinearGradient(body, start: CGPoint(x: c.x, y: c.y + r), end: CGPoint(x: c.x, y: c.y - r), options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(2); ctx.strokeEllipse(in: disc)
        // 졸린 얼굴: 감은 눈, 작은 미소, 볼터치
        ctx.setStrokeColor(NSColor(calibratedRed: 0.5, green: 0.22, blue: 0.1, alpha: 1).cgColor)
        ctx.setLineWidth(1.6)
        for x in [CGFloat(-6), 6] {
            ctx.move(to: CGPoint(x: c.x + x - 3, y: c.y + 6)); ctx.addQuadCurve(to: CGPoint(x: c.x + x + 3, y: c.y + 6), control: CGPoint(x: c.x + x, y: c.y + 3.5)); ctx.strokePath()
            ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.4, blue: 0.4, alpha: 0.45).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x + x * 1.55 - 3, y: c.y - 1, width: 6, height: 3.5))
        }
        ctx.move(to: CGPoint(x: c.x - 3, y: c.y + 1)); ctx.addQuadCurve(to: CGPoint(x: c.x + 3, y: c.y + 1), control: CGPoint(x: c.x, y: c.y - 1.5)); ctx.strokePath()
        ctx.restoreGState()
        // 지평선: 해 아래로 짧은 물결선 둘
        ctx.setStrokeColor(line.withAlphaComponent(0.55).cgColor); ctx.setLineWidth(1.8); ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: c.x - r - 8, y: horizon)); ctx.addLine(to: CGPoint(x: c.x + r + 8, y: horizon)); ctx.strokePath()
        ctx.move(to: CGPoint(x: c.x - r + 2, y: horizon - 4)); ctx.addLine(to: CGPoint(x: c.x + r - 6, y: horizon - 4)); ctx.strokePath()
    }

    /// 토분 옆 작은 알약 모양 표 (집중 남은 시간, 슬랙)
    func drawPill(_ ctx: CGContext, _ text: String, at c: CGPoint) {
        let (str, sz) = texts.laid("pill|" + text) {
            NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold),
                                                          .foregroundColor: Config.lineColor])
        }
        let r = CGRect(x: c.x - sz.width / 2 - 7, y: c.y - sz.height / 2 - 3, width: sz.width + 14, height: sz.height + 6)
        // 글자 그리기(조판·이모지 글꼴 찾기)가 매 프레임 그리기 시간의 40% 가까이 들었다: 알약째 한 번 그려 두고 붙인다.
        // 테두리 두께만큼 넓히고 정수 자리에 맞춰, 붙일 때 픽셀이 어긋나 흐려지지 않게 한다
        drawSprite(ctx, key: "pill|" + text, rect: r.insetBy(dx: -2, dy: -2).integral) { c in
            let corner: CGFloat = 6   // 말풍선처럼 살짝만 둥글게 (알약 모양은 너무 동글동글해 보인다)
            let pill = CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner, transform: nil)
            c.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor); c.addPath(pill); c.fillPath()
            c.setStrokeColor(Config.lineColor.withAlphaComponent(0.7).cgColor); c.setLineWidth(1.4); c.addPath(pill); c.strokePath()
            str.draw(at: CGPoint(x: r.minX + 7, y: r.minY + 3))
        }
    }

    /// 비 오는 날: 잎 위로 빗방울이 톡톡 튄다 (자리마다 번갈아)
    func drawSplashes(_ ctx: CGContext, tip: CGPoint, alpha: CGFloat = 1) {
        let spots = [CGPoint(x: -38, y: 102), CGPoint(x: 34, y: 118), CGPoint(x: tip.x + 4, y: tip.y + 36)]
        for (i, p) in spots.enumerated() {
            let on = sin(time * 2.6 + CGFloat(i) * 2.1)
            guard on > 0.2 else { continue }
            ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.65, blue: 0.9, alpha: 0.9 * on * alpha).cgColor)
            ctx.setLineWidth(1.4)
            for a in [CGFloat(-0.9), 0, 0.9] {
                ctx.move(to: CGPoint(x: p.x + sin(a) * 3, y: p.y + cos(a) * 3))
                ctx.addLine(to: CGPoint(x: p.x + sin(a) * 7, y: p.y + cos(a) * 7))
                ctx.strokePath()
            }
        }
    }

    /// 겨울: 테두리에 소복이 쌓인 눈과 고드름
    static let icicles: [(x: CGFloat, h: CGFloat)] = [(-24, 6), (-8, 4), (14, 7), (27, 4.5)]

    static func snowPath() -> CGMutablePath {
        let snow = CGMutablePath()
        snow.addRoundedRect(in: CGRect(x: -38, y: 54, width: 76, height: 7), cornerWidth: 3.5, cornerHeight: 3.5)
        for (x, r) in [(CGFloat(-30), CGFloat(5.5)), (-19, 6.5), (19, 6), (30, 5)] {
            snow.addEllipse(in: CGRect(x: x - r, y: 58 - r * 0.55, width: r * 2, height: r * 1.3))
        }
        return snow
    }

    static func iciclePath(x: CGFloat, h: CGFloat) -> CGMutablePath {
        let icicle = CGMutablePath()
        icicle.move(to: CGPoint(x: x - 2.2, y: 45))
        icicle.addLine(to: CGPoint(x: x + 2.2, y: 45))
        icicle.addLine(to: CGPoint(x: x, y: 45 - h))
        icicle.closeSubpath()
        return icicle
    }

    /// 눈 테두리와 고드름이 차지하는 자리 전체(바깥선 포함)를 겹침 없는 한 모양으로
    static let snowOutlineCache: CGPath = {
        let rim = snowPath()
        var shape = rim.union(rim.copy(strokingWithWidth: 3, lineCap: .round, lineJoin: .round, miterLimit: 10))
        for i in icicles {
            let p = iciclePath(x: i.x, h: i.h)
            shape = shape.union(p.union(p.copy(strokingWithWidth: 1, lineCap: .round, lineJoin: .round, miterLimit: 10)))
        }
        return shape
    }()
    static func snowOutline() -> CGPath { snowOutlineCache }

    /// 화분: 몸통과 무늬 → 손잡이·다리 같은 덧붙이 → 테두리
    func drawPot(_ ctx: CGContext, design d: PotDesign, line: CGColor) {
        let body = d.bodyPath
        if d == .crate {
            // 상자 다리
            for x in [CGFloat(-29), 21] {
                let leg = CGPath(rect: CGRect(x: x, y: 0, width: 8, height: 6), transform: nil)
                ctx.setFillColor(d.accent.cgColor); ctx.addPath(leg); ctx.fillPath()
                ctx.setStrokeColor(line); ctx.setLineWidth(2); ctx.addPath(leg); ctx.strokePath()
            }
        }
        if d == .pedestal {
            // 받침다리
            let foot = CGMutablePath()
            foot.move(to: CGPoint(x: -19, y: 0)); foot.addLine(to: CGPoint(x: 19, y: 0))
            foot.addLine(to: CGPoint(x: 9, y: 10)); foot.addLine(to: CGPoint(x: -9, y: 10)); foot.closeSubpath()
            ctx.setFillColor(d.body.cgColor); ctx.addPath(foot); ctx.fillPath()
            ctx.setStrokeColor(line); ctx.setLineWidth(2.2); ctx.addPath(foot); ctx.strokePath()
        }
        if d == .mug {
            // 머그 손잡이 (오른쪽)
            let handle = CGMutablePath()
            handle.addRoundedRect(in: CGRect(x: 26, y: 12, width: 17, height: 24), cornerWidth: 8, cornerHeight: 10)
            ctx.setStrokeColor(line); ctx.setLineWidth(7.5); ctx.addPath(handle); ctx.strokePath()
            ctx.setStrokeColor(d.body.cgColor); ctx.setLineWidth(4); ctx.addPath(handle); ctx.strokePath()
        }
        ctx.setFillColor(d.body.cgColor); ctx.addPath(body); ctx.fillPath()
        ctx.saveGState(); ctx.addPath(body); ctx.clip()
        drawPotPattern(ctx, d)
        ctx.restoreGState()
        ctx.setStrokeColor(line); ctx.setLineWidth(2.5); ctx.addPath(body); ctx.strokePath()
        if d == .bucket {
            // 양동이 손잡이 귀와 리벳
            for side in [CGFloat(-1), 1] {
                let ear = CGPath(ellipseIn: CGRect(x: side * 35 - 4.5, y: 36, width: 9, height: 9), transform: nil)
                ctx.setFillColor(d.accent.cgColor); ctx.addPath(ear); ctx.fillPath()
                ctx.setStrokeColor(line); ctx.setLineWidth(2); ctx.addPath(ear); ctx.strokePath()
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fillEllipse(in: CGRect(x: side * 35 - 1.5, y: 39, width: 3, height: 3))
            }
        }
        // 테두리
        let rim = CGPath(roundedRect: d.rimRect, cornerWidth: d.rimCorner, cornerHeight: d.rimCorner, transform: nil)
        ctx.setFillColor(d.rim.cgColor); ctx.addPath(rim); ctx.fillPath()
        switch d {
        case .porcelain, .pedestal:
            ctx.setStrokeColor(d.accent.cgColor); ctx.setLineWidth(1.5)
            ctx.move(to: CGPoint(x: d.rimRect.minX + 3, y: d.rimRect.midY - 1)); ctx.addLine(to: CGPoint(x: d.rimRect.maxX - 3, y: d.rimRect.midY - 1)); ctx.strokePath()
        case .basket:
            // 꼰 테두리
            ctx.setStrokeColor(NSColor(calibratedRed: 0.55, green: 0.38, blue: 0.2, alpha: 0.8).cgColor); ctx.setLineWidth(1.4)
            var x = d.rimRect.minX + 3
            while x < d.rimRect.maxX - 3 {
                ctx.move(to: CGPoint(x: x, y: d.rimRect.minY + 2)); ctx.addLine(to: CGPoint(x: x + 4, y: d.rimRect.maxY - 2)); ctx.strokePath()
                x += 5
            }
        case .crate:
            ctx.setStrokeColor(line); ctx.setLineWidth(1)
            for x in [CGFloat(-12), 12] { ctx.move(to: CGPoint(x: x, y: d.rimRect.minY)); ctx.addLine(to: CGPoint(x: x, y: d.rimRect.maxY)); ctx.strokePath() }
        default: break
        }
        ctx.setStrokeColor(line); ctx.setLineWidth(2.5); ctx.addPath(rim); ctx.strokePath()
    }

    /// 화분 몸통 무늬 (몸통 모양으로 잘린 상태에서 그린다)
    func drawPotPattern(_ ctx: CGContext, _ d: PotDesign) {
        switch d {
        case .clay: break
        case .jar:
            // 유약 광택
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.45).cgColor); ctx.setLineCap(.round)
            ctx.setLineWidth(4); ctx.move(to: CGPoint(x: -24, y: 10)); ctx.addQuadCurve(to: CGPoint(x: -24, y: 40), control: CGPoint(x: -31, y: 25)); ctx.strokePath()
            ctx.setLineWidth(1.8); ctx.move(to: CGPoint(x: -16, y: 12)); ctx.addQuadCurve(to: CGPoint(x: -17, y: 28), control: CGPoint(x: -21, y: 20)); ctx.strokePath()
        case .porcelain:
            let blue = d.accent
            ctx.setStrokeColor(blue.cgColor); ctx.setLineWidth(1.6)
            for (y, amp) in [(CGFloat(6), CGFloat(2.2)), (12, 1.6)] {
                ctx.move(to: CGPoint(x: -34, y: y))
                var x: CGFloat = -34
                while x < 34 { ctx.addQuadCurve(to: CGPoint(x: x + 8, y: y), control: CGPoint(x: x + 4, y: y + amp * (Int((x + 34) / 8) % 2 == 0 ? 1 : -1) * 2)); x += 8 }
                ctx.strokePath()
            }
            ctx.setFillColor(blue.cgColor)
            for x in [CGFloat(-24), 24] {
                for k in 0..<5 {
                    let a = CGFloat(k) / 5 * 2 * .pi
                    ctx.fillEllipse(in: CGRect(x: x + cos(a) * 2.2 - 1.3, y: 33 + sin(a) * 2.2 - 1.3, width: 2.6, height: 2.6))
                }
            }
        case .bucket:
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.9).cgColor)
            for row in 0..<5 { for col in 0..<8 {
                let x = -34 + CGFloat(col) * 10 + (row % 2 == 0 ? 0 : 5), y = 4 + CGFloat(row) * 9
                ctx.fillEllipse(in: CGRect(x: x - 2.2, y: y - 2.2, width: 4.4, height: 4.4)) } }
        case .mug:
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.75).cgColor)
            for k in 0..<8 { ctx.fill(CGRect(x: -32 + CGFloat(k) * 9, y: 0, width: 4, height: 48)) }
        case .basket:
            let weave = NSColor(calibratedRed: 0.6, green: 0.44, blue: 0.24, alpha: 0.7)
            ctx.setStrokeColor(weave.cgColor); ctx.setLineWidth(1.2)
            for y in stride(from: CGFloat(4), to: 48, by: 6) { ctx.move(to: CGPoint(x: -36, y: y)); ctx.addLine(to: CGPoint(x: 36, y: y)); ctx.strokePath() }
            for row in 0..<8 { for col in 0..<10 {
                let x = -36 + CGFloat(col) * 8 + (row % 2 == 0 ? 0 : 4), y = 1 + CGFloat(row) * 6
                ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x + 2, y: y + 6)); ctx.strokePath() } }
        case .crate:
            ctx.setFillColor(NSColor(calibratedRed: 0.5, green: 0.66, blue: 0.9, alpha: 0.35).cgColor)
            for k in 0..<9 { ctx.fill(CGRect(x: -34 + CGFloat(k) * 8, y: 0, width: 4, height: 48)) }
            for k in 0..<7 { ctx.fill(CGRect(x: -34, y: 5 + CGFloat(k) * 8, width: 68, height: 4)) }
        case .pedestal:
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.62, alpha: 0.7).cgColor); ctx.setLineWidth(1)
            for (a, b) in [(CGPoint(x: -30, y: 40), CGPoint(x: 10, y: 10)), (CGPoint(x: -6, y: 44), CGPoint(x: 30, y: 20)), (CGPoint(x: -34, y: 22), CGPoint(x: -14, y: 10))] {
                ctx.move(to: a); ctx.addCurve(to: b, control1: CGPoint(x: a.x + 18, y: a.y - 4), control2: CGPoint(x: b.x - 14, y: b.y + 12)); ctx.strokePath()
            }
        case .rainbow:
            let cols: [NSColor] = [NSColor(calibratedRed: 1, green: 0.7, blue: 0.7, alpha: 1), NSColor(calibratedRed: 1, green: 0.84, blue: 0.6, alpha: 1),
                                   NSColor(calibratedRed: 0.98, green: 0.95, blue: 0.6, alpha: 1), NSColor(calibratedRed: 0.72, green: 0.9, blue: 0.7, alpha: 1),
                                   NSColor(calibratedRed: 0.7, green: 0.82, blue: 0.98, alpha: 1)]
            for (k, c) in cols.enumerated() { ctx.setFillColor(c.cgColor); ctx.fill(CGRect(x: -36, y: CGFloat(k) * 4.5, width: 72, height: 4.5)) }
        }
    }

    func drawSnowRim(_ ctx: CGContext) {
        let edge = NSColor(calibratedRed: 0.62, green: 0.7, blue: 0.82, alpha: 1).cgColor
        let snow = Pet.snowPath()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setStrokeColor(edge); ctx.setLineWidth(3); ctx.addPath(snow); ctx.strokePath()   // 바깥선만 남도록 굵게 긋고
        ctx.setFillColor(NSColor(calibratedWhite: 0.995, alpha: 1).cgColor); ctx.addPath(snow); ctx.fillPath()
        ctx.endTransparencyLayer()
        for (x, h) in Pet.icicles {
            let icicle = Pet.iciclePath(x: x, h: h)
            ctx.setFillColor(NSColor(calibratedRed: 0.85, green: 0.93, blue: 1, alpha: 0.95).cgColor); ctx.addPath(icicle); ctx.fillPath()
            ctx.setStrokeColor(edge); ctx.setLineWidth(1); ctx.addPath(icicle); ctx.strokePath()
        }
    }

    func drawRibbon(_ ctx: CGContext) {
        let red = NSColor(calibratedRed: 0.93, green: 0.36, blue: 0.48, alpha: 1)
        let c = CGPoint(x: 25, y: 51)
        for side in [CGFloat(-1), 1] {
            let loop = CGMutablePath()
            loop.move(to: c)
            loop.addQuadCurve(to: CGPoint(x: c.x + side * 9, y: c.y + 5), control: CGPoint(x: c.x + side * 3, y: c.y + 9))
            loop.addQuadCurve(to: c, control: CGPoint(x: c.x + side * 11, y: c.y - 4))
            fillStroke(ctx, loop, red, width: 1.3)
            let tail = CGMutablePath()
            tail.move(to: c)
            tail.addLine(to: CGPoint(x: c.x + side * 5, y: c.y - 9))
            tail.addLine(to: CGPoint(x: c.x + side * 2, y: c.y - 8))
            tail.closeSubpath()
            fillStroke(ctx, tail, red, width: 1.3)
        }
        let knot = CGPath(ellipseIn: CGRect(x: c.x - 2.5, y: c.y - 2.5, width: 5, height: 5), transform: nil)
        fillStroke(ctx, knot, red, width: 1.3)
    }

    /// 머리(토분 테두리 왼쪽)에 쓰는 것. 크리스마스 > 잘 때 수면모자 > 고른 모자 > 밤 수면모자
    func drawHeadwear(_ ctx: CGContext, decor: Bool, scene sc: Scene) {
        enum Hat { case santa, nightcap, tinyHat, crown }
        var hat: Hat?
        if decor, sc.holiday == .christmas { hat = .santa }
        else if decor, state == .sleeping { hat = .nightcap }
        else if look.has(.crown) { hat = .crown }
        else if look.has(.tinyHat) { hat = .tinyHat }
        else if decor, sc.part == .night { hat = .nightcap }
        guard let hat else { return }

        ctx.saveGState()
        ctx.translateBy(x: -24, y: 57)
        ctx.rotate(by: 0.32)
        if hat == .nightcap || hat == .santa { ctx.scaleBy(x: 1.3, y: 1.3) }
        switch hat {
        case .tinyHat:
            let ink = NSColor(calibratedWhite: 0.2, alpha: 1)
            fillStroke(ctx, CGPath(ellipseIn: CGRect(x: -12, y: -2, width: 24, height: 6), transform: nil), ink, width: 1.3)
            fillStroke(ctx, CGPath(roundedRect: CGRect(x: -7, y: 1, width: 14, height: 14), cornerWidth: 2, cornerHeight: 2, transform: nil), ink, width: 1.3)
            ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.3, blue: 0.3, alpha: 1).cgColor)
            ctx.fill(CGRect(x: -6.3, y: 3, width: 12.6, height: 3))
        case .crown:
            let gold = NSColor(calibratedRed: 1.0, green: 0.8, blue: 0.25, alpha: 1)
            let c = CGMutablePath()
            c.move(to: CGPoint(x: -10, y: 0)); c.addLine(to: CGPoint(x: 10, y: 0))
            c.addLine(to: CGPoint(x: 11, y: 12)); c.addLine(to: CGPoint(x: 5, y: 6))
            c.addLine(to: CGPoint(x: 0, y: 14)); c.addLine(to: CGPoint(x: -5, y: 6))
            c.addLine(to: CGPoint(x: -11, y: 12)); c.closeSubpath()
            fillStroke(ctx, c, gold, width: 1.3)
            ctx.setFillColor(NSColor(calibratedRed: 0.9, green: 0.25, blue: 0.35, alpha: 1).cgColor)
            ctx.fillEllipse(in: CGRect(x: -2, y: 2, width: 4, height: 4))
        case .nightcap, .santa:
            let body = hat == .santa ? NSColor(calibratedRed: 0.88, green: 0.22, blue: 0.24, alpha: 1)
                                     : NSColor(calibratedRed: 0.55, green: 0.65, blue: 0.92, alpha: 1)
            let cone = CGMutablePath()
            cone.move(to: CGPoint(x: -11, y: 2))
            cone.addQuadCurve(to: CGPoint(x: -16, y: 18), control: CGPoint(x: -4, y: 20))   // 끝이 옆으로 늘어진다
            cone.addQuadCurve(to: CGPoint(x: 11, y: 2), control: CGPoint(x: 8, y: 20))
            cone.closeSubpath()
            fillStroke(ctx, cone, body, width: 1.3)
            if hat == .nightcap {
                ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.95, blue: 0.6, alpha: 1).cgColor)
                ctx.fillEllipse(in: CGRect(x: 0, y: 8, width: 2.5, height: 2.5))
                ctx.fillEllipse(in: CGRect(x: -6, y: 12, width: 2, height: 2))
            }
            fillStroke(ctx, CGPath(roundedRect: CGRect(x: -12, y: -1, width: 24, height: 5), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil), .white, width: 1.3)
            fillStroke(ctx, CGPath(ellipseIn: CGRect(x: -20, y: 14, width: 7, height: 7), transform: nil), .white, width: 1.3)
        }
        ctx.restoreGState()
    }

    func drawNameTag(_ ctx: CGContext) {
        let wood = NSColor(calibratedRed: 0.87, green: 0.72, blue: 0.5, alpha: 1)
        let text = growth.tagName
        // 이름이 길면 팻말을 넓히고 글씨를 조금 줄인다
        let size: CGFloat = text.count > 4 ? 8 : 9
        let textW = texts.measure(text, bold: size).width
        let w = max(30, textW + 10)
        ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(3)
        ctx.move(to: CGPoint(x: 60, y: 0)); ctx.addLine(to: CGPoint(x: 60, y: 18)); ctx.strokePath()
        fillStroke(ctx, CGPath(roundedRect: CGRect(x: 60 - w / 2, y: 15, width: w, height: 15), cornerWidth: 3, cornerHeight: 3, transform: nil), wood)
        drawUprightText(ctx, text, at: CGPoint(x: 60, y: 22.5), size: size, color: Config.potLine)
    }

    func drawCake(_ ctx: CGContext, at p: CGPoint) {
        let cream = NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.86, alpha: 1)
        let pink = NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.72, alpha: 1)
        fillStroke(ctx, CGPath(roundedRect: CGRect(x: p.x - 15, y: p.y, width: 30, height: 17), cornerWidth: 3, cornerHeight: 3, transform: nil), cream)
        ctx.setFillColor(pink.cgColor); ctx.fill(CGRect(x: p.x - 14, y: p.y + 7, width: 28, height: 3.5))
        let top = CGMutablePath()
        top.addRoundedRect(in: CGRect(x: p.x - 15, y: p.y + 13, width: 30, height: 5), cornerWidth: 2.5, cornerHeight: 2.5)
        fillStroke(ctx, top, pink, width: 1.2)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.5, green: 0.7, blue: 0.95, alpha: 1).cgColor); ctx.setLineWidth(2.5)
        ctx.move(to: CGPoint(x: p.x, y: p.y + 18)); ctx.addLine(to: CGPoint(x: p.x, y: p.y + 26)); ctx.strokePath()
        let flicker = 1 + sin(time * 13) * 0.15
        ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.72, blue: 0.2, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: p.x - 2.2, y: p.y + 26, width: 4.4, height: 7 * flicker))
    }

    func drawLuckyPouch(_ ctx: CGContext, at p: CGPoint) {
        let red = NSColor(calibratedRed: 0.86, green: 0.24, blue: 0.3, alpha: 1)
        let pouch = CGMutablePath()
        pouch.move(to: CGPoint(x: p.x - 6, y: p.y + 20))
        pouch.addQuadCurve(to: CGPoint(x: p.x - 4, y: p.y), control: CGPoint(x: p.x - 18, y: p.y + 6))
        pouch.addLine(to: CGPoint(x: p.x + 4, y: p.y))
        pouch.addQuadCurve(to: CGPoint(x: p.x + 6, y: p.y + 20), control: CGPoint(x: p.x + 18, y: p.y + 6))
        pouch.closeSubpath()
        fillStroke(ctx, pouch, red)
        // 주름 잡힌 입구와 끈
        fillStroke(ctx, CGPath(ellipseIn: CGRect(x: p.x - 8, y: p.y + 19, width: 16, height: 6), transform: nil), red, width: 1.3)
        ctx.setStrokeColor(NSColor(calibratedRed: 1, green: 0.8, blue: 0.25, alpha: 1).cgColor); ctx.setLineWidth(2)
        ctx.move(to: CGPoint(x: p.x - 7, y: p.y + 19)); ctx.addLine(to: CGPoint(x: p.x + 7, y: p.y + 19)); ctx.strokePath()
        ctx.move(to: CGPoint(x: p.x + 2, y: p.y + 19)); ctx.addLine(to: CGPoint(x: p.x + 5, y: p.y + 11)); ctx.strokePath()
        drawUprightText(ctx, "福", at: CGPoint(x: p.x, y: p.y + 9), size: 9, color: NSColor(calibratedRed: 1, green: 0.85, blue: 0.3, alpha: 1))
    }

    func drawGift(_ ctx: CGContext, at p: CGPoint) {
        let green = NSColor(calibratedRed: 0.36, green: 0.66, blue: 0.42, alpha: 1)
        fillStroke(ctx, CGPath(roundedRect: CGRect(x: p.x - 12, y: p.y, width: 24, height: 18), cornerWidth: 2, cornerHeight: 2, transform: nil), green)
        ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.22, blue: 0.24, alpha: 1).cgColor)
        ctx.fill(CGRect(x: p.x - 2, y: p.y + 0.8, width: 4, height: 16.4))
        ctx.fill(CGRect(x: p.x - 11.2, y: p.y + 8, width: 22.4, height: 3.5))
        drawRibbonBow(ctx, at: CGPoint(x: p.x, y: p.y + 19))
    }

    func drawRibbonBow(_ ctx: CGContext, at c: CGPoint) {
        let red = NSColor(calibratedRed: 0.88, green: 0.22, blue: 0.24, alpha: 1)
        for side in [CGFloat(-1), 1] {
            let loop = CGMutablePath()
            loop.move(to: c)
            loop.addQuadCurve(to: CGPoint(x: c.x + side * 7, y: c.y + 4), control: CGPoint(x: c.x + side * 2, y: c.y + 8))
            loop.addQuadCurve(to: c, control: CGPoint(x: c.x + side * 9, y: c.y - 3))
            fillStroke(ctx, loop, red, width: 1.2)
        }
    }

    /// 크리스마스: 줄기를 따라 꼬마 전구
    func drawLights(_ ctx: CGContext, along onStem: (CGFloat) -> CGPoint) {
        let colors: [NSColor] = [.systemRed, .systemYellow, .systemBlue, .systemGreen]
        for i in 0..<6 {
            let p = onStem(0.12 + CGFloat(i) * 0.15)
            let on = 0.55 + 0.45 * sin(time * 3 + CGFloat(i) * 1.7)
            ctx.setFillColor(colors[i % 4].withAlphaComponent(0.35 * on).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
            ctx.setFillColor(colors[i % 4].withAlphaComponent(0.6 + 0.4 * on).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2))
        }
    }

    // MARK: 하늘 그리기 (창 좌표)

    func drawStars(_ ctx: CGContext) {
        let spots: [(CGFloat, CGFloat, CGFloat)] = [(-92, 150, 0), (78, 172, 2.1), (104, 122, 4.2), (-70, 196, 5.3)]
        for (dx, dy, phase) in spots {
            let a = 0.35 + 0.4 * (sin(time * 1.3 + phase) + 1) / 2
            drawText("✦", at: CGPoint(x: cx + dx, y: gy + dy), size: 11,
                     color: NSColor(calibratedRed: 1, green: 0.88, blue: 0.45, alpha: a))
        }
    }

    /// 흐린 날 뭉게구름: 둥근 바닥에 크기가 다른 봉우리 셋, 조는 얼굴
    func drawCloud(_ ctx: CGContext, at c: CGPoint) {
        let line = NSColor(calibratedRed: 0.58, green: 0.65, blue: 0.76, alpha: 1)
        let cloud = CGMutablePath()
        cloud.addRoundedRect(in: CGRect(x: -26, y: -9, width: 52, height: 18), cornerWidth: 9, cornerHeight: 9)
        for (x, y, r) in [(CGFloat(-11), CGFloat(6), CGFloat(9)), (3, 10, 12.5), (16, 4, 8)] {
            cloud.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.setAlpha(0.95)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(3); ctx.addPath(cloud); ctx.strokePath()   // 바깥선만 남도록 굵게 긋고
        ctx.setFillColor(NSColor(calibratedWhite: 0.99, alpha: 1).cgColor); ctx.addPath(cloud); ctx.fillPath()   // 위에 채운다
        ctx.saveGState(); ctx.addPath(cloud); ctx.clip()                                                  // 아래쪽 옅은 그림자
        ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.9, blue: 0.96, alpha: 1).cgColor)
        ctx.fill(CGRect(x: -40, y: -12, width: 80, height: 7))
        ctx.restoreGState()
        ctx.endTransparencyLayer()
        // 조는 얼굴
        ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(1.4); ctx.setLineCap(.round)
        for x in [CGFloat(-6), 6] {
            ctx.move(to: CGPoint(x: x - 2.2, y: 1.5))
            ctx.addQuadCurve(to: CGPoint(x: x + 2.2, y: 1.5), control: CGPoint(x: x, y: -0.8))
            ctx.strokePath()
        }
        ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.6, blue: 0.68, alpha: 0.5).cgColor)
        ctx.fillEllipse(in: CGRect(x: -12.5, y: -3.5, width: 4.5, height: 2.6))
        ctx.fillEllipse(in: CGRect(x: 8, y: -3.5, width: 4.5, height: 2.6))
        ctx.restoreGState()
    }

    func drawButterfly(_ ctx: CGContext) {
        let p = CGPoint(x: cx + sin(time * 0.45) * 72, y: gy + 112 + sin(time * 0.9) * 22)
        let flap = 0.35 + 0.65 * abs(sin(time * 9))
        let dir: CGFloat = cos(time * 0.45) >= 0 ? 1 : -1
        let wing = NSColor(calibratedRed: 0.62, green: 0.6, blue: 0.98, alpha: 1)
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.scaleBy(x: dir * 1.35, y: 1.35)
        for (dy, w, h) in [(CGFloat(1), CGFloat(9), CGFloat(8)), (-5, 6, 6)] {
            for side in [CGFloat(-1), 1] {
                let r = CGRect(x: side > 0 ? 0 : -w * flap, y: dy - h / 2, width: w * flap, height: h)
                ctx.setFillColor(wing.cgColor); ctx.fillEllipse(in: r)
                ctx.setStrokeColor(NSColor(calibratedRed: 0.35, green: 0.3, blue: 0.6, alpha: 1).cgColor)
                ctx.setLineWidth(1); ctx.strokeEllipse(in: r)
            }
        }
        ctx.setFillColor(NSColor(calibratedRed: 0.3, green: 0.25, blue: 0.4, alpha: 1).cgColor)
        ctx.fill(CGRect(x: -1, y: -7, width: 2, height: 12))
        ctx.restoreGState()
    }

    /// 잎 한 장을 그린다. p 에서 시작해 angle 방향으로 뻗는 갸름한 잎
    func drawLeaf(_ ctx: CGContext, at p: CGPoint, angle: CGFloat, length: CGFloat, color: NSColor,
                  line: NSColor = Config.leafLine, tip: NSColor? = nil, dew: Bool = false) {
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: angle)
        let w = length * 0.42
        let leaf = CGMutablePath()
        leaf.move(to: .zero)
        leaf.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.45, y: w))
        leaf.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.55, y: -w))
        if let tip, let rgb = color.usingColorSpace(.deviceRGB), let tipRGB = tip.usingColorSpace(.deviceRGB),
           let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb.cgColor, tipRGB.cgColor] as CFArray,
                              locations: [0.3, 1]) {
            // 가을: 잎 끝으로 갈수록 단풍 든다
            ctx.saveGState(); ctx.addPath(leaf); ctx.clip()
            ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: length, y: 0), options: [.drawsAfterEndLocation])
            ctx.restoreGState()
        } else {
            ctx.setFillColor(color.cgColor); ctx.addPath(leaf); ctx.fillPath()
        }
        ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(2); ctx.addPath(leaf); ctx.strokePath()
        ctx.setLineWidth(1.2)
        ctx.move(to: CGPoint(x: length * 0.12, y: 0)); ctx.addLine(to: CGPoint(x: length * 0.8, y: 0)); ctx.strokePath()
        if dew { drawDrop(ctx, at: CGPoint(x: length * 0.6, y: w * 0.2), size: 5) }   // 아침 이슬
        ctx.restoreGState()
    }

    // MARK: 식물 종류별 그리기 (화분 좌표, 흙 위 y≈58에서 자란다)

    /// 줄기가 있는 식물: 새싹, 해바라기
    func drawStemPlant(_ ctx: CGContext, _ f: PlantPose, species: Species, sc: Scene) -> PlantShape {
        let tall: CGFloat = species == .sunflower ? 140 : 120
        let h = tall * (1 + 0.24 * f.stature)
        let base = CGPoint(x: 0, y: 58)
        let tip = CGPoint(x: (f.sway + f.bend) * 40, y: h - 14 - f.droop * 12 - abs(f.bend) * 10)
        let ctrl = CGPoint(x: -6 + (f.sway + f.bend * 0.6) * 10, y: 88 + (h - 120) * 0.45)
        let sway = f.sway - f.bend * 1.3   // 잎은 바람 부는 쪽으로 눕는다 (각도는 반시계가 +)
        let droop = f.droop
        func onStem(_ t: CGFloat) -> CGPoint {
            let a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
            return CGPoint(x: a * base.x + b * ctrl.x + c * tip.x, y: a * base.y + b * ctrl.y + c * tip.y)
        }
        let thick: CGFloat = species == .sunflower ? 1.45 : 1
        let stem = CGMutablePath()
        stem.move(to: base)
        stem.addQuadCurve(to: tip, control: ctrl)
        ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(6 * thick); ctx.addPath(stem); ctx.strokePath()
        let stemColor = Config.stemColor.blended(withFraction: f.wilt * 0.5, of: Config.witheredColor) ?? Config.stemColor
        ctx.setStrokeColor(stemColor.cgColor); ctx.setLineWidth(3 * thick); ctx.addPath(stem); ctx.strokePath()

        // 잎: 기본 세 장(왼쪽 아래·오른쪽 가운데·맨 위), 자라면 4·5번째가 붙고 시들면 맨 위 한 장만 남는다
        var baseLeaf: NSColor
        switch species {
        case .sunflower: baseLeaf = NSColor(calibratedRed: 0.42, green: 0.68, blue: 0.3, alpha: 1)
        default: baseLeaf = Config.leafColor
        }
        let bloom = species == .sprout ? growth.bloom : nil
        if let c = bloom?.leafColor { baseLeaf = c }
        let autumnTip = bloom == .camellia ? nil : f.autumnTip   // 동백 잎은 사계절 푸르다
        let leafColor = f.tint(baseLeaf)
        let size = (species == .sunflower ? 1.18 : 1) * (1 - 0.14 * f.stature)
        let n = f.n
        // 다음에 떨어질 잎(5→왼쪽 아래, 4→오른쪽 아래, 3→오른쪽 가운데, 2→왼쪽)이 가장 먼저 바싹 마른다
        let nextToFall: Int? = n >= 2 ? [2: 0, 3: 1, 4: 3, 5: 4][n] : nil
        func leaf(_ slot: Int, at p: CGPoint, angle: CGFloat, length: CGFloat, droopSign: CGFloat) {
            let doomed = slot == nextToFall
            let color = doomed ? (leafColor.blended(withFraction: f.wilt * 0.8, of: Config.witheredColor) ?? leafColor) : leafColor
            let curl = 1 - f.wilt * (doomed ? 0.25 : 0.12)            // 마를수록 오그라든다
            let sag = doomed ? f.wilt * 0.35 * droopSign : 0
            let dry = f.wilt * (doomed ? 0.9 : 0.6)
            let line = Config.leafLine.blended(withFraction: dry, of: Config.potLine) ?? Config.leafLine   // 테두리도 갈색으로
            drawLeaf(ctx, at: p, angle: angle + sag, length: length * size * curl, color: color, line: line,
                     tip: autumnTip, dew: (f.dew && slot == 2) || f.rainJoy)
        }
        if n >= 5 {   // 다섯 번째: 왼쪽 아래 작은 잎
            leaf(4, at: onStem(0.12), angle: .pi - 0.35 + droop + sway + sin(time * 1.8 + 3) * 0.04, length: 26, droopSign: 1)
        }
        if n >= 4 {   // 네 번째: 오른쪽 아래 잎
            leaf(3, at: onStem(0.2), angle: 0.22 - droop + sway + sin(time * 1.5 + 2) * 0.04, length: 32, droopSign: -1)
        }
        if n >= 2 {
            leaf(0, at: onStem(0.38), angle: .pi - 0.55 + droop + sway + sin(time * 1.9) * 0.04, length: 44, droopSign: 1)
        }
        if n >= 3 {
            leaf(1, at: onStem(0.68), angle: 0.5 - droop + sway + sin(time * 1.7 + 1) * 0.04, length: 38, droopSign: -1)
        }

        // 꼭대기: 해바라기는 잎이 넷 넘으면 꽃봉오리·꽃, 나머지는 맨 위 잎
        var top = h
        if species == .sunflower, n >= 4 {
            // 아침엔 해 뜨는 쪽(화면 오른쪽), 저녁엔 해 지는 쪽(왼쪽)으로 고개를 돌린다. 햇빛을 쬘 땐 하늘을 본다
            var turn: CGFloat = sc.part == .morning ? -0.32 : sc.part == .evening ? 0.32 : 0
            if sunTime > 0 { turn = 0 }
            drawSunflowerHead(ctx, at: tip, angle: turn + droop * 0.9 + sway * 0.5,
                              open: growth.flower, seeds: growth.fruit > 0, wilt: f.wilt)
            top = tip.y + 34
        } else if bloom == .clover || bloom == .luckyClover {
            // 클로버: 맨 위 잎 대신 하트 잎 뭉치, 꽃은 그 위 짧은 꽃대에
            drawCloverLeaves(ctx, at: tip, four: bloom == .luckyClover, color: leafColor, droop: droop)
            if growth.flower {
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.6)
                ctx.move(to: tip); ctx.addLine(to: CGPoint(x: tip.x + 4, y: tip.y + 16)); ctx.strokePath()
                drawBloom(ctx, bloom!, at: CGPoint(x: tip.x + 4, y: tip.y + 19), sc: sc, wilt: f.wilt)
                top = tip.y + 26
            } else {
                top = tip.y + 14
            }
        } else if let bloom, growth.flower {
            // 완성체: 맨 위 잎은 옆으로 비켜 주고, 줄기 끝에 꽃이 크게 핀다
            leaf(2, at: onStem(0.86), angle: .pi - 0.75 + droop + sway + sin(time * 1.6 + 4) * 0.04, length: 28, droopSign: 1)
            let c = CGPoint(x: tip.x, y: tip.y + 6)
            evolveAura(ctx, at: c, back: true)
            drawBloom(ctx, bloom, at: c, scale: 1.35, sc: sc, wilt: f.wilt)
            evolveAura(ctx, at: c, back: false)
            top = tip.y + (bloom.tall ? 40 : 24)
        } else {
            leaf(2, at: tip, angle: .pi / 2 + 0.2 + droop * 1.6 + sway * 1.5, length: 32, droopSign: 1)
            if species == .sprout, growth.flower {
                let c = CGPoint(x: tip.x - 2, y: tip.y + 8)
                evolveAura(ctx, at: c, back: true)
                drawBud(ctx, at: c)
                evolveAura(ctx, at: c, back: false)
            }
        }
        // 덤으로 피는 꽃: 가을 코스모스, 생일·기념일 장미
        if let bloom, growth.flower, (bloom == .cosmos && sc.season == .autumn) || (bloom == .rose && sc.celebrating) {
            let p = onStem(0.7)
            let side: CGFloat = bloom == .cosmos ? 1 : -1
            let c = CGPoint(x: p.x + side * 16, y: p.y + 10)
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.6)
            ctx.move(to: p); ctx.addQuadCurve(to: c, control: CGPoint(x: p.x + side * 12, y: p.y)); ctx.strokePath()
            drawBloom(ctx, bloom, at: c, scale: 0.75, sc: sc, wilt: f.wilt)
        }

        if species == .sprout, growth.fruit > 0 {
            if let bloom { drawBloomFruit(ctx, bloom, along: onStem, wilt: f.wilt) } else { drawPod(ctx, from: onStem(0.6)) }
        }
        return PlantShape(tip: tip, top: top, along: onStem)
    }

    // MARK: 새싹 완성체 그리기 (꽃 가운데가 원점, 위가 +y)

    func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(calibratedRed: r, green: g, blue: b, alpha: 1) }

    /// 가운데를 둘러싼 꽃잎 n장 (둥근 꽃잎, pointed 면 끝이 뾰족한 꽃잎)
    func petalRing(_ ctx: CGContext, at c: CGPoint = .zero, n: Int, inner: CGFloat, len: CGFloat, width w: CGFloat, rot: CGFloat = 0,
                   pointed: Bool = false, line: CGFloat = 1, color: (Int) -> NSColor) {
        for i in 0..<n {
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: rot + CGFloat(i) / CGFloat(n) * 2 * .pi)
            let p = CGMutablePath()
            if pointed {
                p.move(to: CGPoint(x: inner, y: 0))
                p.addQuadCurve(to: CGPoint(x: inner + len, y: 0), control: CGPoint(x: inner + len * 0.5, y: w))
                p.addQuadCurve(to: CGPoint(x: inner, y: 0), control: CGPoint(x: inner + len * 0.5, y: -w))
            } else {
                p.addEllipse(in: CGRect(x: inner, y: -w / 2, width: len, height: w))
            }
            fillStroke(ctx, p, color(i), width: line)
            ctx.restoreGState()
        }
    }

    func dot(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ color: NSColor, line: Bool = true) {
        let p = CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), transform: nil)
        if line { fillStroke(ctx, p, color, width: 1, outline: false) } else { ctx.setFillColor(color.cgColor); ctx.addPath(p); ctx.fillPath() }
    }

    /// 네 갈래 반짝이
    func sparkle(_ ctx: CGContext, at p: CGPoint, r: CGFloat, color: NSColor) {
        guard r > 0.3 else { return }
        let s = CGMutablePath()
        s.move(to: CGPoint(x: p.x, y: p.y + r))
        s.addQuadCurve(to: CGPoint(x: p.x + r, y: p.y), control: p)
        s.addQuadCurve(to: CGPoint(x: p.x, y: p.y - r), control: p)
        s.addQuadCurve(to: CGPoint(x: p.x - r, y: p.y), control: p)
        s.addQuadCurve(to: CGPoint(x: p.x, y: p.y + r), control: p)
        ctx.setFillColor(color.cgColor); ctx.addPath(s); ctx.fillPath()
    }

    func glow(_ ctx: CGContext, at c: CGPoint, radius: CGFloat, color: NSColor, alpha: CGFloat) {
        guard alpha > 0.01, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                               colors: [color.withAlphaComponent(alpha).cgColor, color.withAlphaComponent(0).cgColor] as CFArray,
                                               locations: [0, 1]) else { return }
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
    }

    /// 진화를 기다리는 꽃봉오리: 끝이 환하게 물들고 둘레에 반짝이가 돈다
    func drawBud(_ ctx: CGContext, at c: CGPoint) {
        let pulse = 0.5 + 0.5 * sin(time * 2.4)
        glow(ctx, at: CGPoint(x: c.x, y: c.y + 3), radius: 24 + 4 * pulse, color: rgb(1, 0.93, 0.55), alpha: 0.35 + 0.25 * pulse)
        let sepal = rgb(0.4, 0.62, 0.28)
        for s in [CGFloat(-1), 1] {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x, y: c.y - 7))
            p.addQuadCurve(to: CGPoint(x: c.x + s * 8, y: c.y + 3), control: CGPoint(x: c.x + s * 10, y: c.y - 6))
            p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - 7), control: CGPoint(x: c.x + s * 2, y: c.y - 1))
            fillRadial(ctx, p, colors: [sepal.blended(withFraction: 0.2, of: .black) ?? sepal, sepal.blended(withFraction: 0.25, of: .white) ?? sepal], stops: [0, 1], center: CGPoint(x: c.x, y: c.y - 7), radius: 12, line: 1)
        }
        let bud = CGMutablePath()
        bud.move(to: CGPoint(x: c.x, y: c.y + 12))
        bud.addCurve(to: CGPoint(x: c.x, y: c.y - 6), control1: CGPoint(x: c.x + 10, y: c.y + 4), control2: CGPoint(x: c.x + 8, y: c.y - 6))
        bud.addCurve(to: CGPoint(x: c.x, y: c.y + 12), control1: CGPoint(x: c.x - 8, y: c.y - 6), control2: CGPoint(x: c.x - 10, y: c.y + 4))
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [rgb(0.5, 0.72, 0.32).cgColor, rgb(1, 0.86, 0.92).cgColor] as CFArray, locations: [0.15, 0.9]) {
            ctx.saveGState(); ctx.addPath(bud); ctx.clip()
            ctx.drawLinearGradient(g, start: CGPoint(x: c.x, y: c.y - 6), end: CGPoint(x: c.x, y: c.y + 12), options: [])
            ctx.restoreGState()
        }
        ctx.saveGState(); ctx.addPath(bud); ctx.clip()   // 감싼 꽃잎 겹선과 끝의 분홍 물
        ctx.setStrokeColor(rgb(0.86, 0.5, 0.62).withAlphaComponent(0.55).cgColor); ctx.setLineWidth(0.8)
        ctx.move(to: CGPoint(x: c.x - 5, y: c.y - 3)); ctx.addQuadCurve(to: CGPoint(x: c.x + 1, y: c.y + 11), control: CGPoint(x: c.x + 3, y: c.y + 2)); ctx.strokePath()
        ctx.move(to: CGPoint(x: c.x + 5.5, y: c.y - 1)); ctx.addQuadCurve(to: CGPoint(x: c.x + 2, y: c.y + 9), control: CGPoint(x: c.x + 1.5, y: c.y + 3)); ctx.strokePath()
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.45).cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - 4.2, y: c.y + 1, width: 1.8, height: 5))   // 윤기
        ctx.restoreGState()
        ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(1.4); ctx.addPath(bud); ctx.strokePath()
        drawnMotion = true   // 반짝이가 초당 20pt 가까이 돈다
        for i in 0..<3 {
            let a = time * 1.2 + CGFloat(i) * 2.094
            sparkle(ctx, at: CGPoint(x: c.x + cos(a) * 17, y: c.y + 3 + sin(a) * 10),
                    r: 2.6 + 1.4 * sin(time * 3 + CGFloat(i)), color: rgb(1, 0.85, 0.3))
        }
    }

    /// 클로버 잎: 하트 잎이 셋(네잎클로버는 넷)
    func drawCloverLeaves(_ ctx: CGContext, at c: CGPoint, four: Bool, color: NSColor, droop: CGFloat) {
        let n = four ? 4 : 3
        if four {   // 네잎클로버: 네 잎 둘레에 행운의 연둣빛 후광
            glow(ctx, at: c, radius: 30, color: rgb(0.72, 0.96, 0.42), alpha: 0.42 + 0.08 * sin(time * 1.4))
        }
        for i in 0..<n {
            let a = (four ? .pi / 4 : .pi / 2) + CGFloat(i) / CGFloat(n) * 2 * .pi + sin(time * 1.4) * 0.05 - droop * 0.3
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: a)
            let heart = CGMutablePath()
            heart.move(to: .zero)
            heart.addCurve(to: CGPoint(x: 12, y: 0), control1: CGPoint(x: 2, y: 10), control2: CGPoint(x: 15, y: 9))
            heart.addCurve(to: .zero, control1: CGPoint(x: 15, y: -9), control2: CGPoint(x: 2, y: -10))
            ctx.setFillColor(color.cgColor); ctx.addPath(heart); ctx.fillPath()
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.6); ctx.addPath(heart); ctx.strokePath()
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor); ctx.setLineWidth(1.2)   // 하얀 V 무늬
            ctx.move(to: CGPoint(x: 4, y: 3)); ctx.addLine(to: CGPoint(x: 7, y: 0)); ctx.addLine(to: CGPoint(x: 4, y: -3)); ctx.strokePath()
            if four {   // 잎맥: 가운데 줄기에서 잎 끝 홈까지
                ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.45).cgColor); ctx.setLineWidth(0.8)
                ctx.move(to: CGPoint(x: 1.5, y: 0)); ctx.addLine(to: CGPoint(x: 11, y: 0)); ctx.strokePath()
            }
            ctx.restoreGState()
        }
        if four {   // 네잎클로버: 잎 위로 금빛이 번갈아 반짝
            for (k, (dx, dy)) in [(CGFloat(10), CGFloat(11)), (-11, -8)].enumerated() {
                let w = sin(time * 0.9 + CGFloat(k) * 2.4)
                if w > 0.72 { sparkle(ctx, at: CGPoint(x: c.x + dx, y: c.y + dy), r: 5 * (w - 0.72) / 0.28, color: rgb(1, 0.92, 0.45)) }
            }
        }
    }

    /// 진화한 새싹의 꽃. c 는 꽃 가운데, scale 은 크기
    func drawBloom(_ ctx: CGContext, _ b: Bloom, at c: CGPoint, scale: CGFloat = 1, sc: Scene, wilt: CGFloat) {
        let fade: (NSColor) -> NSColor = { $0.blended(withFraction: wilt * 0.55, of: Config.witheredColor) ?? $0 }
        let spin = sin(time * 0.8) * 0.06
        let hour = Calendar.current.component(.hour, from: clock())
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.scaleBy(x: scale, y: scale)
        let o = CGPoint.zero
        let prevPot = potStyle
        potStyle = !drawingIcon
        defer { potStyle = prevPot }
        // 전설 꽃은 히든 꽃처럼 저마다의 후광을 두른다 (시들면 옅어진다. 네잎클로버는 잎 둘레에)
        let aura = 1 - wilt * 0.6, breathe = sin(time * 1.4)
        switch b {
        case .rainbow:   // 빛깔이 천천히 바뀌는 무지개빛, 가운데는 하얗게
            glow(ctx, at: o, radius: 28, color: NSColor(calibratedHue: (time * 0.06).truncatingRemainder(dividingBy: 1), saturation: 0.5, brightness: 1, alpha: 1),
                 alpha: (0.45 + 0.08 * breathe) * aura)
            glow(ctx, at: o, radius: 15, color: .white, alpha: 0.5 * aura)
        case .edelweiss:   // 눈처럼 차가운 흰빛
            glow(ctx, at: o, radius: 26, color: rgb(0.8, 0.9, 1), alpha: (0.45 + 0.08 * breathe) * aura)
        case .eveningPrimrose where !(hour >= 18 || hour < 6):   // 낮에 오므려 있어도 달빛이 남아 있다 (밤엔 활짝 피며 더 밝게)
            glow(ctx, at: CGPoint(x: 0, y: 3), radius: 22, color: rgb(1, 0.95, 0.6), alpha: (0.26 + 0.05 * breathe) * aura)
        default: break
        }
        switch b {
        case .daisy:
            let open: CGFloat = sc.sunny && sc.part != .night ? 1.12 : 0.85   // 맑은 날 활짝
            // 데이지: 길이가 제각각인 가는 흰 꽃잎 두 겹, 끝은 분홍으로 살짝 물든다. 가운데는 봉긋한 노란 단추에 작은 통꽃이 오톨도톨
            let white = fade(.white), blush = fade(rgb(1, 0.72, 0.8)), cream = fade(rgb(0.96, 0.95, 0.92))
            func ray(_ n: Int, len L0: CGFloat, w W: CGFloat, rot: CGFloat, base: NSColor) {
                for i in 0..<n {
                    let L = L0 * open * (1 - 0.12 * CGFloat((i * 7) % 5) / 4)
                    ctx.saveGState(); ctx.rotate(by: rot + CGFloat(i) / CGFloat(n) * 2 * .pi)
                    let p = CGPath(roundedRect: CGRect(x: 2.5, y: -W / 2, width: L, height: W), cornerWidth: W / 2, cornerHeight: W / 2, transform: nil)
                    ctx.saveGState(); ctx.addPath(p); ctx.clip()
                    if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [base.cgColor, base.cgColor, blush.cgColor] as CFArray, locations: [0, 0.72, 1]) {
                        ctx.drawLinearGradient(g, start: CGPoint(x: 2.5, y: 0), end: CGPoint(x: 2.5 + L, y: 0), options: [])
                    }
                    ctx.restoreGState()
                    ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(0.85)); ctx.addPath(p); ctx.strokePath()
                    ctx.restoreGState()
                }
            }
            ray(16, len: 10.5, w: 3.3, rot: 0.1 + spin, base: cream)
            ray(14, len: 9.5, w: 3.4, rot: spin, base: white)
            let button = CGPath(ellipseIn: CGRect(x: -4.8, y: -4.8, width: 9.6, height: 9.6), transform: nil)
            ctx.saveGState(); ctx.addPath(button); ctx.clip()
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(1, 0.95, 0.55)).cgColor, fade(rgb(1, 0.8, 0.18)).cgColor, fade(rgb(0.92, 0.6, 0.08)).cgColor] as CFArray, locations: [0, 0.5, 1]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: -1.4, y: 1.4), startRadius: 0, endCenter: .zero, endRadius: 5, options: [])
            }
            ctx.restoreGState()
            ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(button); ctx.strokePath()
            for (r, n) in [(CGFloat(3.4), 11), (1.8, 6)] {
                for i in 0..<n {
                    let a = CGFloat(i) / CGFloat(n) * 2 * .pi + r
                    dot(ctx, CGPoint(x: cos(a) * r, y: sin(a) * r), 0.5, fade(rgb(0.84, 0.54, 0.08)), line: false)
                }
            }
        case .tulip:
            let seed = (growth.born ?? "").unicodeScalars.reduce(growth.generation) { $0 + Int($1.value) }
            // 꽃잎 여섯이 겹쳐 오므린 컵: 뒤 꽃잎은 진하게, 앞 꽃잎은 밝게, 가운데 결이 한 줄씩
            let color = fade([rgb(0.92, 0.2, 0.22), rgb(1, 0.8, 0.2), rgb(0.98, 0.55, 0.7)][seed % 3])
            let deep = color.blended(withFraction: 0.22, of: .black) ?? color
            let light = color.blended(withFraction: 0.25, of: .white) ?? color
            func tulipPetal(tip: CGPoint, half: CGFloat, base: CGFloat, fill: NSColor) {
                let pt = CGMutablePath()
                pt.move(to: CGPoint(x: -half * 0.55, y: base))
                pt.addCurve(to: tip, control1: CGPoint(x: -half * 1.3, y: base + 7), control2: CGPoint(x: tip.x - half * 0.7, y: tip.y - 4))
                pt.addCurve(to: CGPoint(x: half * 0.55, y: base), control1: CGPoint(x: tip.x + half * 0.7, y: tip.y - 4), control2: CGPoint(x: half * 1.3, y: base + 7))
                pt.addQuadCurve(to: CGPoint(x: -half * 0.55, y: base), control: CGPoint(x: 0, y: base - 3))
                // 밑동은 짙고 끝으로 갈수록 밝게, 한쪽에 윤기 한 줄
                ctx.saveGState(); ctx.addPath(pt); ctx.clip()
                let low = fill.blended(withFraction: 0.2, of: .black) ?? fill, high = fill.blended(withFraction: 0.22, of: .white) ?? fill
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [low.cgColor, fill.cgColor, high.cgColor] as CFArray, locations: [0, 0.5, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: base), end: tip, options: [.drawsAfterEndLocation])
                }
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor); ctx.setLineWidth(1.1)
                ctx.move(to: CGPoint(x: -half * 0.5, y: base + 4)); ctx.addQuadCurve(to: CGPoint(x: tip.x - half * 0.3, y: tip.y - 5), control: CGPoint(x: -half * 0.75, y: (base + tip.y) / 2)); ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.3)); ctx.addPath(pt); ctx.strokePath()
                ctx.setStrokeColor(deep.withAlphaComponent(0.55).cgColor); ctx.setLineWidth(0.8)
                ctx.move(to: CGPoint(x: tip.x * 0.2, y: base + 1)); ctx.addLine(to: CGPoint(x: tip.x * 0.8, y: tip.y - 3)); ctx.strokePath()
            }
            ctx.saveGState(); ctx.rotate(by: spin * 0.5)
            ctx.saveGState(); ctx.translateBy(x: -3, y: 0); tulipPetal(tip: CGPoint(x: -1.5, y: 15), half: 5.5, base: -6, fill: deep); ctx.restoreGState()
            ctx.saveGState(); ctx.translateBy(x: 3, y: 0); tulipPetal(tip: CGPoint(x: 1.5, y: 15), half: 5.5, base: -6, fill: deep); ctx.restoreGState()
            ctx.saveGState(); ctx.translateBy(x: -4, y: 0); tulipPetal(tip: CGPoint(x: -2.5, y: 13), half: 5, base: -6, fill: color); ctx.restoreGState()
            ctx.saveGState(); ctx.translateBy(x: 4, y: 0); tulipPetal(tip: CGPoint(x: 2.5, y: 13), half: 5, base: -6, fill: color); ctx.restoreGState()
            tulipPetal(tip: CGPoint(x: 0, y: 12.5), half: 6.2, base: -6.5, fill: light)
            ctx.restoreGState()
        case .cosmos:
            // 코스모스: 실처럼 가는 깃털 잎 위로 넓은 꽃잎 여덟. 꽃잎 끝은 세 갈래 톱니, 밑동은 짙게 물들고 끝으로 갈수록 옅어진다.
            // 가운데는 작은 통꽃이 소복한 노란 단추. 빛깔은 화분마다 하나 (분홍·하양·자주), 바람에 하늘하늘 흔들린다
            let seed = (growth.born ?? "").unicodeScalars.reduce(growth.generation) { $0 + Int($1.value) }
            let tone = drawingIcon ? 0 : seed % 3
            let tip = fade([rgb(1, 0.72, 0.86), rgb(1, 0.98, 0.98), rgb(0.9, 0.36, 0.66)][tone])
            let root = fade([rgb(0.9, 0.36, 0.62), rgb(0.96, 0.7, 0.82), rgb(0.7, 0.14, 0.44)][tone])
            let vein = fade(rgb(0.78, 0.24, 0.5))
            // 깃털 잎: 가는 잎줄기에 실 같은 갈래가 어긋나게
            ctx.setStrokeColor(fade(rgb(0.36, 0.62, 0.28)).cgColor); ctx.setLineWidth(0.9)
            for (base, dir) in [(CGPoint(x: -2, y: -9), CGFloat(-1)), (CGPoint(x: 2, y: -11), 1)] {
                let end = CGPoint(x: base.x + dir * 13, y: base.y + 2)
                ctx.move(to: base); ctx.addQuadCurve(to: end, control: CGPoint(x: base.x + dir * 7, y: base.y - 3)); ctx.strokePath()
                for k in 1...5 {
                    let t = CGFloat(k) / 6
                    let p = CGPoint(x: base.x + dir * 13 * t, y: base.y - 1.6 * sin(t * .pi) + 2 * t)
                    for sd in [CGFloat(1), -1] {
                        ctx.move(to: p); ctx.addLine(to: CGPoint(x: p.x + dir * 2.6, y: p.y + sd * (3.2 - t * 1.2))); ctx.strokePath()
                    }
                }
            }
            let sway = sin(time * 0.9) * 0.07
            ctx.saveGState(); ctx.rotate(by: sway)
            for i in 0..<8 {
                ctx.saveGState(); ctx.rotate(by: CGFloat(i) / 8 * 2 * .pi + spin + 0.2)
                let L: CGFloat = 13.5, w: CGFloat = 6.6
                let pt = CGMutablePath()
                pt.move(to: CGPoint(x: 2, y: 0))
                pt.addQuadCurve(to: CGPoint(x: L, y: w * 0.5), control: CGPoint(x: L * 0.45, y: w))
                pt.addLine(to: CGPoint(x: L - 1.6, y: w * 0.22)); pt.addLine(to: CGPoint(x: L + 0.3, y: 0))
                pt.addLine(to: CGPoint(x: L - 1.6, y: -w * 0.22)); pt.addLine(to: CGPoint(x: L, y: -w * 0.5))
                pt.addQuadCurve(to: CGPoint(x: 2, y: 0), control: CGPoint(x: L * 0.45, y: -w))
                ctx.saveGState(); ctx.addPath(pt); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [root.cgColor, tip.cgColor] as CFArray, locations: [0.15, 0.7]) {
                    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: L, y: 0), options: [.drawsAfterEndLocation])
                }
                ctx.setStrokeColor(vein.withAlphaComponent(0.45).cgColor); fine(ctx, 0.6)
                for dy in [CGFloat(-1.6), 0, 1.6] { ctx.move(to: CGPoint(x: 3.5, y: dy * 0.4)); ctx.addLine(to: CGPoint(x: L * 0.75, y: dy)); ctx.strokePath() }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.05)); ctx.addPath(pt); ctx.strokePath()
                ctx.restoreGState()
            }
            dot(ctx, o, 3.9, fade(rgb(0.98, 0.72, 0.12)))
            for i in 0..<10 {   // 소복한 통꽃
                let a = CGFloat(i) / 10 * 2 * .pi
                dot(ctx, CGPoint(x: cos(a) * 2.6, y: sin(a) * 2.6), 0.75, fade(rgb(1, 0.88, 0.3)), line: false)
            }
            dot(ctx, CGPoint(x: -0.6, y: 0.6), 1.2, fade(rgb(1, 0.9, 0.45)), line: false)
            ctx.restoreGState()
        case .clover, .luckyClover:
            for i in 0..<7 {   // 하얀 공 꽃
                let a = CGFloat(i) / 7 * 2 * .pi
                dot(ctx, CGPoint(x: cos(a) * 4, y: sin(a) * 4 + 1), 2.6, fade(rgb(0.98, 0.97, 0.92)), line: true)
            }
            dot(ctx, CGPoint(x: 0, y: 1), 2.4, fade(rgb(0.98, 0.95, 0.85)), line: false)
        case .dandelion:
            // 민들레: 끝이 톱니진 가는 혀꽃이 겹겹이 빽빽하고, 뒤로 젖혀진 초록 총포가 비친다.
            // 도감에선 옆 꽃대에 하얀 홀씨 공이 함께 서고 홀씨 몇 개가 날아간다 (화분에선 열매로 따로 맺힌다)
            if drawingIcon {
                // 도감: 꽃이 주인공. 뒤로 작은 홀씨 공이 살짝 겹쳐 서고, 밑동엔 톱니(사자 이빨) 잎이 벌어진다
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1.8))
                ctx.move(to: CGPoint(x: 3, y: -22)); ctx.addQuadCurve(to: CGPoint(x: 15, y: -2), control: CGPoint(x: 13, y: -14)); ctx.strokePath()
                ctx.setLineWidth(2.2)
                ctx.move(to: CGPoint(x: 3, y: -22)); ctx.addQuadCurve(to: CGPoint(x: 0, y: -8), control: CGPoint(x: 1, y: -15)); ctx.strokePath()
                for dir in [CGFloat(-1), 1] {   // 톱니 잎
                    let leaf = CGMutablePath()
                    leaf.move(to: CGPoint(x: 3, y: -23))
                    let L: CGFloat = 17
                    for k in 0...4 {   // 위쪽 가장자리: 뒤로 젖힌 이빨
                        let t = CGFloat(k + 1) / 5
                        let x = 3 + dir * L * t, y = -23 + 7 * t
                        leaf.addLine(to: CGPoint(x: x - dir * 2.6, y: y + 3.2 - t * 1.4))
                        leaf.addLine(to: CGPoint(x: x, y: y + 0.6))
                    }
                    leaf.addQuadCurve(to: CGPoint(x: 3, y: -23), control: CGPoint(x: 3 + dir * L * 0.55, y: -25))
                    leaf.closeSubpath()
                    ctx.setFillColor(rgb(0.44, 0.68, 0.32).cgColor); ctx.addPath(leaf); ctx.fillPath()
                    ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(leaf); ctx.strokePath()
                }
                let puff = CGPoint(x: 15.5, y: 3.5)
                dot(ctx, puff, 8.6, NSColor(white: 1, alpha: 0.9), line: false)
                ctx.setStrokeColor(NSColor(white: 0.66, alpha: 0.95).cgColor); fine(ctx, 0.6)
                for i in 0..<22 {
                    let a = CGFloat(i) / 22 * 2 * .pi + 0.1
                    let e = CGPoint(x: puff.x + cos(a) * 8.6, y: puff.y + sin(a) * 8.6)
                    ctx.move(to: puff); ctx.addLine(to: e); ctx.strokePath()
                    dot(ctx, e, 1.35, NSColor(white: 1, alpha: 1), line: false)
                    ctx.setStrokeColor(NSColor(white: 0.66, alpha: 0.95).cgColor); fine(ctx, 0.6)
                }
                ctx.setStrokeColor(NSColor(white: 0.55, alpha: 0.9).cgColor); ctx.setLineWidth(0.8)
                ctx.addPath(CGPath(ellipseIn: CGRect(x: puff.x - 9.6, y: puff.y - 9.6, width: 19.2, height: 19.2), transform: nil)); ctx.strokePath()
                dot(ctx, puff, 1.8, rgb(0.72, 0.62, 0.4), line: false)
                let f = CGPoint(x: 26, y: 15)   // 날아가는 홀씨 하나
                ctx.setStrokeColor(NSColor(white: 0.55, alpha: 0.95).cgColor); fine(ctx, 0.7)
                ctx.move(to: CGPoint(x: f.x - 1.5, y: f.y - 4)); ctx.addLine(to: f); ctx.strokePath()
                for j in 0..<6 {
                    let a = CGFloat(j) / 5 * 2.2 + 0.5
                    ctx.move(to: f); ctx.addLine(to: CGPoint(x: f.x + cos(a) * 3.4, y: f.y + sin(a) * 3.4)); ctx.strokePath()
                }
            }
            let gold = fade(rgb(1, 0.8, 0.1)), mid = fade(rgb(1, 0.87, 0.24)), core = fade(rgb(0.98, 0.7, 0.06))
            petalRing(ctx, n: 9, inner: 7, len: 6.5, width: 1.8, rot: 0.2, pointed: true, line: 0.5) { _ in fade(self.rgb(0.42, 0.64, 0.3)) }
            let seam = fade(rgb(0.84, 0.56, 0.04))   // 혀꽃 사이 금은 갈색 대신 짙은 금빛으로 (꽃이 덜 복슬해 보이게)
            func ligules(_ n: Int, len L0: CGFloat, w W: CGFloat, rot: CGFloat, _ color: NSColor, outline: Bool = false) {
                for i in 0..<n {
                    let L = L0 * (i % 2 == 0 ? 1 : 0.9)   // 길이가 들쭉날쭉해 가장자리가 삐죽하다
                    ctx.saveGState()
                    ctx.rotate(by: rot + CGFloat(i) / CGFloat(n) * 2 * .pi)
                    let p = CGMutablePath()   // 가는 띠 모양, 끝은 다섯 톱니
                    p.move(to: CGPoint(x: 0.5, y: -W * 0.35))
                    p.addLine(to: CGPoint(x: L * 0.9, y: -W / 2))
                    for t in 0...4 {
                        let y = -W / 2 + W * CGFloat(t) / 4
                        p.addLine(to: CGPoint(x: t % 2 == 0 ? L * 0.92 : L, y: y))
                    }
                    p.addLine(to: CGPoint(x: 0.5, y: W * 0.35))
                    p.closeSubpath()
                    if outline {   // 바깥 둘레용: 갈색 테만 굵게 (뒤에 깔고 위에 다시 칠한다)
                        ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.5)); ctx.addPath(p); ctx.strokePath()
                    } else {
                        ctx.setFillColor(color.cgColor); ctx.addPath(p); ctx.fillPath()
                        ctx.setStrokeColor(seam.cgColor); fine(ctx, 0.5); ctx.addPath(p); ctx.strokePath()
                    }
                    ctx.restoreGState()
                }
            }
            ligules(24, len: 12.5, w: 2.6, rot: spin, gold, outline: true)   // 꽃 둘레만 갈색 테
            ligules(24, len: 12.5, w: 2.6, rot: spin, gold)
            ligules(18, len: 9.4, w: 2.4, rot: 0.17 + spin, mid)
            ligules(12, len: 6.2, w: 2.2, rot: 0.05 + spin, gold)
            ligules(7, len: 3.4, w: 1.8, rot: 0.3 + spin, core)
        case .pansy:
            // 팬지: 뒤로 짙은 보라 꽃잎 둘, 양옆에 노란 속이 연보라로 번지는 꽃잎 둘, 아래로 넓은 노란 꽃잎 하나(보라 테두리).
            // 가운데 짙은 무늬에서 가는 줄이 수염처럼 퍼져 웃는 얼굴처럼 보인다
            let deepV = fade(rgb(0.3, 0.13, 0.52)), violet = fade(rgb(0.52, 0.32, 0.8)), lilac = fade(rgb(0.7, 0.56, 0.92))
            let yellow = fade(rgb(1, 0.86, 0.3)), cream = fade(rgb(1, 0.95, 0.62)), blotch = fade(rgb(0.24, 0.1, 0.36))
            func petal(_ deg: CGFloat, len L: CGFloat, width W: CGFloat, colors: [NSColor], stops: [CGFloat], whiskers: Int) {
                ctx.saveGState()
                ctx.rotate(by: deg * .pi / 180 + spin)
                let p = CGMutablePath()
                p.move(to: .zero)
                p.addCurve(to: CGPoint(x: L * 0.92, y: W * 0.55), control1: CGPoint(x: L * 0.12, y: W * 1.05), control2: CGPoint(x: L * 0.72, y: W * 1.05))
                p.addQuadCurve(to: CGPoint(x: L * 0.95, y: -W * 0.05), control: CGPoint(x: L * 1.12, y: W * 0.3))   // 끝이 살짝 물결
                p.addQuadCurve(to: CGPoint(x: L * 0.9, y: -W * 0.6), control: CGPoint(x: L * 1.12, y: -W * 0.35))
                p.addCurve(to: .zero, control1: CGPoint(x: L * 0.7, y: -W * 1.05), control2: CGPoint(x: L * 0.12, y: -W * 1.05))
                ctx.saveGState(); ctx.addPath(p); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { $0.cgColor } as CFArray, locations: stops) {
                    ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: L * 1.05, options: [.drawsAfterEndLocation])
                }
                ctx.setStrokeColor(blotch.withAlphaComponent(0.75).cgColor); fine(ctx, 0.6)   // 가는 줄무늬
                for k in 0..<whiskers {
                    let a = (CGFloat(k) - CGFloat(whiskers - 1) / 2) * 0.32
                    ctx.move(to: CGPoint(x: 1.2, y: 0)); ctx.addLine(to: CGPoint(x: cos(a) * L * 0.48, y: sin(a) * L * 0.48)); ctx.strokePath()
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(p); ctx.strokePath()
                ctx.restoreGState()
            }
            for (deg, L) in [(CGFloat(-125), CGFloat(13)), (-55, 12.5)] {   // 꽃 뒤로 둥근 톱니 잎 둘
                ctx.saveGState(); ctx.rotate(by: deg * .pi / 180)
                let lf = CGMutablePath()
                for j in 0...24 {
                    let t = CGFloat(j) / 24 * 2 * .pi
                    let saw: CGFloat = j % 2 == 1 && j > 2 && j < 22 && j != 12 ? 0.9 : 1
                    let pt = CGPoint(x: 4 + L / 2 - L / 2 * cos(t), y: L * 0.32 * sin(t) * saw)
                    if j == 0 { lf.move(to: pt) } else { lf.addLine(to: pt) }
                }
                lf.closeSubpath()
                fillRadial(ctx, lf, colors: [fade(rgb(0.3, 0.54, 0.26)), fade(rgb(0.46, 0.7, 0.36))], stops: [0.2, 1], center: CGPoint(x: 4, y: 0), radius: L, line: 1, lineColor: Config.leafLine)
                ctx.restoreGState()
            }
            petal(118, len: 12, width: 7.2, colors: [deepV, violet], stops: [0.2, 1], whiskers: 0)            // 뒤 꽃잎 둘
            petal(62, len: 12, width: 7.2, colors: [deepV, violet], stops: [0.2, 1], whiskers: 0)
            petal(188, len: 10.5, width: 6.2, colors: [yellow, lilac, violet], stops: [0.25, 0.6, 1], whiskers: 3)   // 옆 꽃잎 둘
            petal(-8, len: 10.5, width: 6.2, colors: [yellow, lilac, violet], stops: [0.25, 0.6, 1], whiskers: 3)
            petal(270, len: 12, width: 9, colors: [yellow, cream, yellow, violet], stops: [0.2, 0.45, 0.72, 0.9], whiskers: 5)   // 아래 큰 꽃잎
            // 가운데 짙은 무늬 (얼굴) + 흰 눈 + 주황 꽃술
            ctx.setFillColor(blotch.withAlphaComponent(0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: -3.6, y: -4.2, width: 7.2, height: 5.6))
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: -1.9, y: -0.9, width: 3.8, height: 2.6))
            dot(ctx, CGPoint(x: 0, y: -0.6), 0.95, fade(rgb(1, 0.6, 0.15)), line: false)
        case .rose:
            // 장미: 톱니 잎 둘 위로, 바깥 꽃잎은 넓게 벌어져 끝이 밝게 젖혀지고, 안쪽 꽃잎은 겹겹이 감싸며
            // 가운데는 꼭 오므린 속꽃잎이 소용돌이친다. 밑동은 짙고 끝으로 갈수록 밝다
            let leafG = fade(rgb(0.3, 0.55, 0.26))
            for (at, rot) in [(CGPoint(x: -7, y: -7), CGFloat(-2.55)), (CGPoint(x: 7, y: -8), -0.6)] {
                ctx.saveGState(); ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: rot)
                let L: CGFloat = 11, W: CGFloat = 4.6
                let lf = CGMutablePath()
                for j in 0...24 {
                    let t = CGFloat(j) / 24 * 2 * .pi
                    let saw: CGFloat = j % 2 == 1 && j > 2 && j < 22 && j != 12 ? 0.86 : 1
                    let pt = CGPoint(x: L / 2 - L / 2 * cos(t), y: W * sin(t) * (0.6 + 0.4 * sin(t / 2)) * saw)
                    if j == 0 { lf.move(to: pt) } else { lf.addLine(to: pt) }
                }
                lf.closeSubpath()
                ctx.setFillColor(leafG.cgColor); ctx.addPath(lf); ctx.fillPath()
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(lf); ctx.strokePath()
                ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.45).cgColor); fine(ctx, 0.6)
                ctx.move(to: CGPoint(x: 1, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.88, y: 0)); ctx.strokePath()
                ctx.restoreGState()
            }
            let core = fade(rgb(0.56, 0.04, 0.12)), red = fade(rgb(0.86, 0.14, 0.24)), edge = fade(rgb(0.99, 0.46, 0.5))
            func rosePetal(_ a: CGFloat, inner: CGFloat, len L: CGFloat, w W: CGFloat, dark: CGFloat) {
                ctx.saveGState(); ctx.rotate(by: a)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: inner, y: 0))
                p.addCurve(to: CGPoint(x: inner + L, y: W * 0.25), control1: CGPoint(x: inner + L * 0.1, y: W), control2: CGPoint(x: inner + L * 0.95, y: W * 1.05))
                p.addQuadCurve(to: CGPoint(x: inner + L, y: -W * 0.25), control: CGPoint(x: inner + L * 1.12, y: 0))   // 젖혀진 끝
                p.addCurve(to: CGPoint(x: inner, y: 0), control1: CGPoint(x: inner + L * 0.95, y: -W * 1.05), control2: CGPoint(x: inner + L * 0.1, y: -W))
                ctx.saveGState(); ctx.addPath(p); ctx.clip()
                let r2 = red.blended(withFraction: dark, of: .black) ?? red
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [core.cgColor, r2.cgColor, edge.cgColor] as CFArray, locations: [0.1, 0.6, 1]) {
                    ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: inner + L, options: [.drawsAfterEndLocation])
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(p); ctx.strokePath()
                ctx.restoreGState()
            }
            for i in 0..<5 { rosePetal(CGFloat(i) / 5 * 2 * .pi + spin, inner: 2, len: 10, w: 6.8, dark: 0) }
            for i in 0..<4 { rosePetal(0.6 + CGFloat(i) / 4 * 2 * .pi + spin, inner: 0.8, len: 7.2, w: 5.6, dark: 0.1) }
            // 꼭 오므린 속꽃잎: 짙은 단추 위로 밝은 꽃잎 테가 소용돌이친다
            dot(ctx, o, 4.4, fade(rgb(0.72, 0.08, 0.18)))
            let spiral = CGMutablePath()
            for k in 0...40 {
                let t = CGFloat(k) / 40
                let a = 0.4 + t * 2.3 * 2 * .pi + spin
                let r = 0.5 + t * 3.6
                let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
                if k == 0 { spiral.move(to: pt) } else { spiral.addLine(to: pt) }
            }
            ctx.setStrokeColor(rgb(0.4, 0.02, 0.08).cgColor); ctx.setLineWidth(1.5); ctx.addPath(spiral); ctx.strokePath()
            ctx.setStrokeColor(edge.cgColor); ctx.setLineWidth(potStyle ? 0.9 : 0.7); ctx.addPath(spiral); ctx.strokePath()
        case .lavender:
            // 라벤더: 은빛 도는 가는 잎 위로 꽃이삭 셋. 이삭은 마디마다 짙은 보라 꽃받침이 돌려 붙고 끝에 연보라 작은 꽃이 핀다.
            // 아래 마디는 띄엄띄엄, 위로 갈수록 촘촘하고 가늘어진다. 집중하는 동안 향기가 피어오른다
            let sage = fade(rgb(0.6, 0.72, 0.58)), calyx = fade(rgb(0.44, 0.28, 0.7)), bloomC = fade(rgb(0.74, 0.6, 0.96))
            for (dir, end, lift) in [(CGFloat(-1), CGFloat(12), CGFloat(-2)), (-1, 9, 5), (1, 12, -3), (1, 8.5, 4)] {   // 가는 잎: 밑동에서 위로 휘어 벌어진다
                let tip = CGPoint(x: dir * end, y: -12 + lift + 6)
                let ctl = CGPoint(x: dir * 2, y: -6 + lift)
                for (col, w) in [(Config.leafLine, CGFloat(2.4)), (sage, 1.2)] {
                    ctx.setStrokeColor(col.cgColor); ctx.setLineWidth(w)
                    ctx.move(to: CGPoint(x: 0, y: -13)); ctx.addQuadCurve(to: tip, control: ctl); ctx.strokePath()
                }
            }
            for (k, (lean, len)) in [(CGFloat(0.28), CGFloat(24)), (-0.02, 30), (-0.4, 22)].enumerated() {
                ctx.saveGState()
                ctx.rotate(by: -lean + sin(time * 1.3 + CGFloat(k)) * 0.04)
                ctx.setStrokeColor(rgb(0.45, 0.58, 0.42).cgColor); ctx.setLineWidth(1.3)
                ctx.move(to: CGPoint(x: 0, y: -9)); ctx.addLine(to: CGPoint(x: 0, y: len - 4)); ctx.strokePath()
                var nodes: [(CGFloat, CGFloat)] = [(len * 0.22, 1.05), (len * 0.4, 1.1)]   // 띄엄띄엄 아래 마디
                for i in 0..<7 { nodes.append((len * 0.52 + CGFloat(i) * len * 0.07, 1.15 - CGFloat(i) * 0.09)) }
                for (y, s) in nodes {
                    for (dx, r) in [(CGFloat(-1), CGFloat(0.55)), (1, -0.55), (0, 0)] {
                        ctx.saveGState(); ctx.translateBy(x: dx * 1.7 * s, y: y); ctx.rotate(by: r)
                        let cal = CGPath(ellipseIn: CGRect(x: -1.25 * s, y: -0.6, width: 2.5 * s, height: 3.8 * s), transform: nil)
                        ctx.setFillColor((dx == 0 ? calyx.blended(withFraction: 0.15, of: .white) ?? calyx : calyx).cgColor); ctx.addPath(cal); ctx.fillPath()
                        ctx.setStrokeColor(Config.potLine.withAlphaComponent(0.55).cgColor); fine(ctx, 0.45); ctx.addPath(cal); ctx.strokePath()
                        dot(ctx, CGPoint(x: 0, y: 3.4 * s), 0.95 * s, bloomC, line: false)   // 끝에 핀 작은 꽃
                        ctx.restoreGState()
                    }
                }
                ctx.restoreGState()
            }
            if focusEnd != nil {   // 집중하는 동안 향기가 피어오른다
                drawnMotion = true
                for k in 0..<4 {
                    let ph = (time * 0.35 + CGFloat(k) * 0.25).truncatingRemainder(dividingBy: 1)
                    dot(ctx, CGPoint(x: sin(ph * 6 + CGFloat(k)) * 7, y: 26 + ph * 30), 1.8,
                        rgb(0.7, 0.55, 0.95).withAlphaComponent((1 - ph) * 0.85), line: false)
                }
            }
        case .hydrangea:
            // 수국: 톱니 큰 잎 둘 위로 작은 네잎 꽃이 둥근 공처럼 모인다. 바깥 둘레는 짙고 가운데로 갈수록 밝아
            // 봉긋한 공처럼 보인다. 파랑에서 보라로 번지고, 비 오는 날엔 빛깔이 짙어지고 꽃 위에 빗방울이 맺힌다
            let rain = sc.sky == .rain
            let blue = rain ? rgb(0.3, 0.38, 0.88) : rgb(0.5, 0.64, 0.96)
            let violet = rain ? rgb(0.55, 0.3, 0.84) : rgb(0.74, 0.58, 0.94)
            let leafG = fade(rgb(0.4, 0.66, 0.32))
            for (at, rot) in [(CGPoint(x: -7, y: -6), CGFloat(-2.5)), (CGPoint(x: 7, y: -7), -0.6)] {   // 톱니 큰 잎
                ctx.saveGState(); ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: rot)
                let L: CGFloat = 15, W: CGFloat = 6.4
                let leaf = CGMutablePath()
                for j in 0...28 {
                    let t = CGFloat(j) / 28 * 2 * .pi
                    let saw: CGFloat = j % 2 == 1 && j > 2 && j < 26 && j != 14 ? 0.86 : 1
                    let pt = CGPoint(x: L / 2 - L / 2 * cos(t), y: W * sin(t) * (0.55 + 0.45 * sin(t / 2)) * saw)
                    if j == 0 { leaf.move(to: pt) } else { leaf.addLine(to: pt) }
                }
                leaf.closeSubpath()
                ctx.setFillColor(leafG.cgColor); ctx.addPath(leaf); ctx.fillPath()
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(leaf); ctx.strokePath()
                ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.45).cgColor); fine(ctx, 0.6)
                ctx.move(to: CGPoint(x: 1, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.9, y: 0)); ctx.strokePath()
                for k in 1...3 {
                    let x = L * CGFloat(k) * 0.2
                    for sd in [CGFloat(1), -1] { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x + 3, y: sd * W * 0.6)); ctx.strokePath() }
                }
                ctx.restoreGState()
            }
            // 꽃 공: 바깥 고리 → 가운데 고리 → 꼭대기 순으로 (뒤에서 앞으로)
            let ball = CGPoint(x: 0, y: 3)
            var florets: [(CGPoint, CGFloat, CGFloat)] = []   // 자리, 밝기, 모양 돌림
            for i in 0..<12 { let a = CGFloat(i) / 12 * 2 * .pi + 0.2; florets.append((CGPoint(x: cos(a) * 10.5, y: sin(a) * 9.5), 0, a)) }
            for i in 0..<7 { let a = CGFloat(i) / 7 * 2 * .pi + 0.6; florets.append((CGPoint(x: cos(a) * 5.6, y: sin(a) * 5.2 + 0.6), 0.5, a * 1.3)) }
            florets.append((CGPoint(x: -0.4, y: 1), 1, 0.3))
            for (i, f) in florets.enumerated() {
                let mixT = (sin(atan2(f.0.y, f.0.x) - 0.8) + 1) / 2   // 왼쪽 위는 파랑, 오른쪽 아래는 보라
                let base = blue.blended(withFraction: mixT, of: violet) ?? blue
                let shade = f.1 >= 1 ? base.blended(withFraction: 0.3, of: .white) ?? base
                    : f.1 > 0 ? base.blended(withFraction: 0.14, of: .white) ?? base
                    : base.blended(withFraction: 0.12, of: .black) ?? base
                let at = CGPoint(x: ball.x + f.0.x, y: ball.y + f.0.y)
                petalRing(ctx, at: at, n: 4, inner: 0.3, len: 4.1, width: 3.9, rot: f.2 + CGFloat(i) * 0.4, line: 0.55) { _ in fade(shade) }
                dot(ctx, at, 0.7, fade(rgb(0.98, 0.96, 0.85)), line: false)
            }
            if rain {   // 빗방울이 꽃 위에 맺혀 반짝
                for (k, d) in [CGPoint(x: -5, y: 9), CGPoint(x: 6, y: 6), CGPoint(x: 1, y: -2)].enumerated() {
                    dot(ctx, CGPoint(x: ball.x + d.x, y: ball.y + d.y), 1.1, NSColor(calibratedRed: 0.85, green: 0.94, blue: 1, alpha: 0.85), line: false)
                    dot(ctx, CGPoint(x: ball.x + d.x - 0.35, y: ball.y + d.y + 0.35), 0.4, NSColor.white.withAlphaComponent(0.4 + 0.5 * max(0, sin(time * 1.6 + CGFloat(k) * 2))), line: false)
                }
            }
        case .morningGlory:
            // 나팔꽃: 덩굴손이 말린 덩굴에 하트 잎. 아침엔 깔때기 꽃이 활짝 (가장자리 파랑 → 하얀 목, 다섯 줄 별무늬),
            // 오후엔 꽃잎이 나선으로 꼬여 오므린다
            let leafG = fade(rgb(0.44, 0.7, 0.34))
            func heartLeaf(_ at: CGPoint, _ rot: CGFloat, _ k: CGFloat) {
                ctx.saveGState(); ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: rot); ctx.scaleBy(x: k, y: k)
                let h = CGMutablePath()
                h.move(to: .zero)
                h.addCurve(to: CGPoint(x: 0, y: -11), control1: CGPoint(x: -9, y: 5), control2: CGPoint(x: -7, y: -6))
                h.addCurve(to: .zero, control1: CGPoint(x: 7, y: -6), control2: CGPoint(x: 9, y: 5))
                ctx.setFillColor(leafG.cgColor); ctx.addPath(h); ctx.fillPath()
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(h); ctx.strokePath()   // 잎은 잎 테두리 색으로
                ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.5).cgColor); fine(ctx, 0.6)
                ctx.move(to: CGPoint(x: 0, y: -1)); ctx.addLine(to: CGPoint(x: 0, y: -9)); ctx.strokePath()
                ctx.restoreGState()
            }
            // 덩굴손
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.9))
            let tendril = CGMutablePath()
            tendril.move(to: CGPoint(x: 4, y: -9))
            tendril.addCurve(to: CGPoint(x: 15, y: -6), control1: CGPoint(x: 9, y: -12), control2: CGPoint(x: 14, y: -11))
            tendril.addArc(center: CGPoint(x: 13, y: -5), radius: 2.2, startAngle: 0, endAngle: .pi * 1.6, clockwise: false)
            ctx.addPath(tendril); ctx.strokePath()
            heartLeaf(CGPoint(x: -3, y: -8), -0.9 + spin, 1.05)
            if (5..<13).contains(hour) {   // 아침에 피고 오후엔 오므린다
                ctx.saveGState(); ctx.rotate(by: spin)
                let rim = CGMutablePath()
                let R: CGFloat = 12.5
                for i in 0...5 {
                    let a = .pi / 2 + CGFloat(i) / 5 * 2 * .pi
                    let v = CGPoint(x: cos(a) * R, y: sin(a) * R)
                    if i == 0 { rim.move(to: v); continue }
                    let m = a - .pi / 5
                    rim.addQuadCurve(to: v, control: CGPoint(x: cos(m) * R * 1.14, y: sin(m) * R * 1.14))
                }
                rim.closeSubpath()
                ctx.saveGState(); ctx.addPath(rim); ctx.clip()
                let colors = [fade(.white), fade(rgb(0.86, 0.84, 1)), fade(rgb(0.45, 0.48, 0.96)), fade(rgb(0.3, 0.3, 0.82))]
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { $0.cgColor } as CFArray, locations: [0, 0.28, 0.62, 1]) {
                    ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: R * 1.1, options: [.drawsAfterEndLocation])
                }
                ctx.restoreGState()
                petalRing(ctx, n: 5, inner: 2.5, len: 10, width: 1.6, rot: .pi / 2, pointed: true, line: 0) { _ in NSColor.white.withAlphaComponent(0.55) }   // 별무늬
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(rim); ctx.strokePath()
                dot(ctx, o, 2.4, fade(rgb(1, 0.98, 0.9)), line: false)   // 하얀 목
                for k in 0..<3 {
                    let a = CGFloat(k) * 2.1 + 0.4
                    dot(ctx, CGPoint(x: cos(a) * 0.9, y: sin(a) * 0.9), 0.55, fade(rgb(1, 0.88, 0.4)), line: false)
                }
                ctx.restoreGState()
            } else {
                // 꼬여 오므린 꽃: 아래 초록 꽃받침에서 위로 가늘어지며, 꽃잎이 나선으로 감긴다
                let bud = CGMutablePath()
                bud.move(to: CGPoint(x: -3.2, y: -5))
                bud.addCurve(to: CGPoint(x: 0.6, y: 13), control1: CGPoint(x: -5, y: 3), control2: CGPoint(x: -1.6, y: 10))
                bud.addCurve(to: CGPoint(x: 3.2, y: -5), control1: CGPoint(x: 2.6, y: 10), control2: CGPoint(x: 5, y: 3))
                bud.closeSubpath()
                ctx.saveGState(); ctx.addPath(bud); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(0.9, 0.88, 1)).cgColor, fade(rgb(0.5, 0.46, 0.9)).cgColor, fade(rgb(0.36, 0.3, 0.78)).cgColor] as CFArray, locations: [0, 0.4, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: -5), end: CGPoint(x: 0, y: 13), options: [])
                }
                ctx.setStrokeColor(rgb(0.28, 0.22, 0.66).withAlphaComponent(0.6).cgColor); ctx.setLineWidth(0.8)
                for k in 0..<4 {   // 나선 주름
                    let y0 = -3 + CGFloat(k) * 4.2
                    ctx.move(to: CGPoint(x: -5, y: y0)); ctx.addQuadCurve(to: CGPoint(x: 5, y: y0 + 4.5), control: CGPoint(x: 0, y: y0 + 0.6)); ctx.strokePath()
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(bud); ctx.strokePath()
                petalRing(ctx, at: CGPoint(x: 0, y: -5), n: 5, inner: 0, len: 4.2, width: 1.6, rot: .pi / 2 + 0.3, pointed: true, line: 0.6) { _ in leafG }   // 꽃받침
            }
        case .lilyOfValley:
            // 은방울꽃: 넓은 잎 한 장 앞으로, 오른쪽으로 휘는 꽃대에 통통한 하얀 종이 줄지어 매달린다.
            // 종 끝은 여섯 갈래로 살짝 말려 나온다. 시각 알림 뒤 몇 초는 크게 흔들린다
            let since = chimedAt.map { CGFloat(clock().timeIntervalSince($0)) } ?? 99
            let ring = since < 6 ? sin(time * 10) * 0.55 * (1 - since / 6) : 0
            // 넓은 잎 (뒤)
            let leaf = CGMutablePath()
            leaf.move(to: CGPoint(x: -1, y: -10))
            leaf.addCurve(to: CGPoint(x: -6, y: 26), control1: CGPoint(x: -9, y: -2), control2: CGPoint(x: -11, y: 16))
            leaf.addCurve(to: CGPoint(x: -1, y: -10), control1: CGPoint(x: -1.5, y: 17), control2: CGPoint(x: 2, y: 2))
            ctx.saveGState(); ctx.addPath(leaf); ctx.clip()
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(0.34, 0.6, 0.3)).cgColor, fade(rgb(0.5, 0.76, 0.4)).cgColor] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: -1, y: -10), end: CGPoint(x: -6, y: 26), options: [])
            }
            ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.4).cgColor); fine(ctx, 0.6)
            for dx in [CGFloat(-2.5), 0, 2.5] {   // 나란히맥
                ctx.move(to: CGPoint(x: -1, y: -9)); ctx.addQuadCurve(to: CGPoint(x: -6, y: 25), control: CGPoint(x: -5 + dx * 1.2, y: 8)); ctx.strokePath()
            }
            ctx.restoreGState()
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(leaf); ctx.strokePath()
            let stalk = CGMutablePath()
            stalk.move(to: CGPoint(x: 0, y: -4))
            stalk.addQuadCurve(to: CGPoint(x: 27, y: 6), control: CGPoint(x: 7, y: 31))
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1.6)); ctx.addPath(stalk); ctx.strokePath()
            let bellLine = fade(rgb(0.5, 0.6, 0.44))
            for (i, t) in [CGFloat(0.4), 0.58, 0.74, 0.88, 0.99].enumerated() {
                let a = (1 - t) * (1 - t), bq = 2 * (1 - t) * t, cq = t * t
                let p = CGPoint(x: bq * 7 + cq * 27, y: a * -4 + bq * 31 + cq * 6)
                ctx.saveGState()
                ctx.translateBy(x: p.x, y: p.y)
                ctx.rotate(by: sin(time * 1.6 + CGFloat(i)) * 0.08 + ring)
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.9))
                ctx.move(to: .zero); ctx.addQuadCurve(to: CGPoint(x: 0, y: -4), control: CGPoint(x: 1.4, y: -1.4)); ctx.strokePath()
                let s = 0.98 - CGFloat(i) * 0.09
                if i == 4 {   // 맨 끝은 아직 동그란 봉오리
                    let bp = CGPath(ellipseIn: CGRect(x: -1.9, y: -7.6, width: 3.8, height: 4), transform: nil)
                    ctx.setFillColor(fade(rgb(0.9, 0.96, 0.84)).cgColor); ctx.addPath(bp); ctx.fillPath()
                    ctx.setStrokeColor(fade(rgb(0.5, 0.6, 0.44)).cgColor); ctx.setLineWidth(0.9); ctx.addPath(bp); ctx.strokePath()
                    ctx.restoreGState(); continue
                }
                ctx.translateBy(x: 0, y: -4); ctx.scaleBy(x: s, y: s)
                let bell = CGMutablePath()
                bell.move(to: CGPoint(x: 0, y: 0.6))
                bell.addCurve(to: CGPoint(x: -4.4, y: -6.4), control1: CGPoint(x: -3.4, y: 0.6), control2: CGPoint(x: -4.8, y: -3.2))
                bell.addQuadCurve(to: CGPoint(x: -5.6, y: -9.2), control: CGPoint(x: -4.2, y: -8.6))   // 말린 끝
                bell.addQuadCurve(to: CGPoint(x: -1.9, y: -8.4), control: CGPoint(x: -3.8, y: -10.2))
                bell.addQuadCurve(to: CGPoint(x: 1.9, y: -8.4), control: CGPoint(x: 0, y: -10.2))
                bell.addQuadCurve(to: CGPoint(x: 5.6, y: -9.2), control: CGPoint(x: 3.8, y: -10.2))
                bell.addQuadCurve(to: CGPoint(x: 4.4, y: -6.4), control: CGPoint(x: 4.2, y: -8.6))
                bell.addCurve(to: CGPoint(x: 0, y: 0.6), control1: CGPoint(x: 4.8, y: -3.2), control2: CGPoint(x: 3.4, y: 0.6))
                ctx.saveGState(); ctx.addPath(bell); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(0.88, 0.94, 0.82)).cgColor, fade(.white).cgColor, fade(rgb(0.97, 0.98, 0.95)).cgColor] as CFArray, locations: [0, 0.45, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0.6), end: CGPoint(x: 0, y: -9.5), options: [])
                }
                ctx.setFillColor(NSColor.white.cgColor)   // 볼록한 빛
                ctx.fillEllipse(in: CGRect(x: -3, y: -5.2, width: 1.6, height: 3.2))
                ctx.restoreGState()
                ctx.setStrokeColor(bellLine.cgColor); ctx.setLineWidth(0.95); ctx.addPath(bell); ctx.strokePath()
                ctx.restoreGState()
            }
        case .mugunghwa:
            // 무궁화: 넓은 꽃잎 다섯이 바람개비처럼 겹친다. 가운데 붉은 단심이 꽃잎으로 번지고 가는 결이 퍼진다.
            // 흰 암술대가 길게 솟고 끝에 노란 꽃가루와 다섯 갈래 암술머리. 빛깔은 날마다 새 꽃 (분홍·하양·보라)
            let day = Calendar.current.ordinality(of: .day, in: .year, for: clock()) ?? 0   // 날마다 새 꽃
            let petal = fade([rgb(0.96, 0.62, 0.78), rgb(0.98, 0.93, 0.95), rgb(0.78, 0.62, 0.92)][day % 3])
            let light = petal.blended(withFraction: 0.35, of: .white) ?? petal
            let heart = fade(rgb(0.76, 0.06, 0.22))
            for i in 0..<5 {
                ctx.saveGState(); ctx.rotate(by: CGFloat(day) * 0.7 + CGFloat(i) / 5 * 2 * .pi + spin)
                let L: CGFloat = 13, W: CGFloat = 7.4
                let pt = CGMutablePath()
                pt.move(to: CGPoint(x: 0.5, y: -0.6))
                pt.addCurve(to: CGPoint(x: L, y: W * 0.55), control1: CGPoint(x: L * 0.3, y: -W * 0.4), control2: CGPoint(x: L * 1.05, y: -W * 0.3))
                pt.addCurve(to: CGPoint(x: 0.5, y: 0.6), control1: CGPoint(x: L * 0.95, y: W * 1.25), control2: CGPoint(x: L * 0.3, y: W * 1.05))
                pt.closeSubpath()
                fillRadial(ctx, pt, colors: [heart, heart, petal, light], stops: [0, 0.3, 0.5, 1], radius: L, line: 1.1)
                ctx.saveGState(); ctx.addPath(pt); ctx.clip()
                ctx.setStrokeColor(heart.withAlphaComponent(0.3).cgColor); fine(ctx, 0.5)   // 단심에서 퍼지는 결
                for k in 0..<4 {
                    let a = -0.15 + CGFloat(k) * 0.24
                    ctx.move(to: CGPoint(x: 2, y: 0.4)); ctx.addLine(to: CGPoint(x: cos(a) * L * 0.9, y: sin(a) * L * 0.9 + 1)); ctx.strokePath()
                }
                ctx.restoreGState()
                ctx.restoreGState()
            }
            // 암술대: 흰 기둥 둘레에 노란 꽃밥, 끝에 붉은 암술머리 다섯
            ctx.setStrokeColor(rgb(0.98, 0.95, 0.85).cgColor); ctx.setLineWidth(1.6)
            ctx.move(to: o); ctx.addLine(to: CGPoint(x: 1.6, y: 8)); ctx.strokePath()
            for k in 0..<6 {
                let t = 0.35 + CGFloat(k) * 0.1
                dot(ctx, CGPoint(x: 1.6 * t + (k % 2 == 0 ? -0.9 : 0.9), y: 8 * t), 0.7, rgb(1, 0.88, 0.36), line: false)
            }
            for k in 0..<5 {
                let a = CGFloat(k) / 5 * 2 * .pi
                dot(ctx, CGPoint(x: 1.6 + cos(a) * 1.1, y: 8.6 + sin(a) * 1.1), 0.6, heart, line: false)
            }
        case .camellia:
            // 동백: 짙은 초록의 반질한 잎 둘 위로, 두툼하고 윤기 나는 붉은 꽃잎이 컵처럼 감싼다.
            // 가운데엔 노란 수술이 기둥처럼 모여 선다. 눈이 와도 피고, 꽃잎 위에 눈이 얹힌다
            let gloss = fade(rgb(0.18, 0.42, 0.22))
            for (at, rot) in [(CGPoint(x: -6, y: -7), CGFloat(-2.5)), (CGPoint(x: 6, y: -8), -0.65)] {
                ctx.saveGState(); ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: rot)
                let lf = CGMutablePath()
                lf.move(to: .zero)
                lf.addCurve(to: CGPoint(x: 14, y: 0), control1: CGPoint(x: 3, y: 6), control2: CGPoint(x: 11, y: 5))
                lf.addCurve(to: .zero, control1: CGPoint(x: 11, y: -5), control2: CGPoint(x: 3, y: -6))
                fillStroke(ctx, lf, gloss, width: 1)
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor); ctx.setLineWidth(1)   // 윤기
                ctx.move(to: CGPoint(x: 3, y: 2)); ctx.addQuadCurve(to: CGPoint(x: 10, y: 2.2), control: CGPoint(x: 6.5, y: 3.6)); ctx.strokePath()
                ctx.setStrokeColor(rgb(0.1, 0.28, 0.14).cgColor); fine(ctx, 0.6)
                ctx.move(to: CGPoint(x: 1, y: 0)); ctx.addLine(to: CGPoint(x: 12.5, y: 0)); ctx.strokePath()
                ctx.restoreGState()
            }
            let red = fade(rgb(0.88, 0.12, 0.2)), dark = fade(rgb(0.6, 0.04, 0.12)), bright = fade(rgb(0.98, 0.34, 0.38))
            func thickPetal(_ a: CGFloat, inner: CGFloat, len L: CGFloat, w W: CGFloat, _ base: NSColor) {
                ctx.saveGState(); ctx.rotate(by: a)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: inner, y: 0))
                p.addCurve(to: CGPoint(x: inner + L, y: 0), control1: CGPoint(x: inner, y: W * 1.1), control2: CGPoint(x: inner + L * 1.05, y: W * 0.9))
                p.addCurve(to: CGPoint(x: inner, y: 0), control1: CGPoint(x: inner + L * 1.05, y: -W * 0.9), control2: CGPoint(x: inner, y: -W * 1.1))
                ctx.saveGState(); ctx.addPath(p); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [dark.cgColor, base.cgColor, bright.cgColor] as CFArray, locations: [0, 0.55, 1]) {
                    ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: inner + L, options: [.drawsAfterEndLocation])
                }
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.4).cgColor); ctx.setLineWidth(0.9)   // 윤기
                ctx.move(to: CGPoint(x: inner + L * 0.55, y: W * 0.45)); ctx.addQuadCurve(to: CGPoint(x: inner + L * 0.85, y: -W * 0.1), control: CGPoint(x: inner + L * 0.85, y: W * 0.4)); ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(p); ctx.strokePath()
                ctx.restoreGState()
            }
            for i in 0..<6 { thickPetal(CGFloat(i) / 6 * 2 * .pi + spin, inner: 1.5, len: 10.5, w: 6.4, red) }
            for i in 0..<5 { thickPetal(0.35 + CGFloat(i) / 5 * 2 * .pi + spin, inner: 0.5, len: 7, w: 5, fade(rgb(0.8, 0.08, 0.16))) }
            // 노란 수술 기둥: 크림빛 수술대 둥치 위에 꽃밥이 소복
            dot(ctx, o, 3.6, fade(rgb(1, 0.95, 0.78)))
            for (r, n) in [(CGFloat(2.6), 9), (1.3, 5)] {
                for i in 0..<n {
                    let a = CGFloat(i) / CGFloat(n) * 2 * .pi + r
                    dot(ctx, CGPoint(x: cos(a) * r, y: sin(a) * r + 0.6), 0.85, fade(rgb(1, 0.82, 0.18)), line: false)
                }
            }
            dot(ctx, CGPoint(x: 0, y: 0.6), 0.8, fade(rgb(1, 0.86, 0.3)), line: false)
            if sc.sky == .snow || sc.snowCover {   // 눈이 와도 핀다: 꽃잎 위에 눈
                let cap = CGPath(ellipseIn: CGRect(x: -7, y: 8, width: 14, height: 4.5), transform: nil)
                ctx.setFillColor(NSColor.white.cgColor); ctx.addPath(cap); ctx.fillPath()
            }
        case .strawberry:
            // 딸기꽃: 꽃잎 사이로 초록 꽃받침 끝이 뾰족이, 동그란 흰 꽃잎 다섯, 가운데 노란 암술 단추를 수술이 둘러싼다.
            // 도감에선 톱니 세 잎과 옆 꽃자루에 매달린 빨간 딸기가 함께 선다 (화분에선 열매로 따로 맺힌다)
            if drawingIcon {
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(2))
                // 도감: 꽃이 주인공. 바로 아래 오른쪽에 통통한 딸기가 매달리고, 왼쪽에 톱니 세 잎이 받친다
                ctx.move(to: CGPoint(x: 0, y: -24)); ctx.addQuadCurve(to: CGPoint(x: 0, y: -4), control: CGPoint(x: -2, y: -14)); ctx.strokePath()
                ctx.move(to: CGPoint(x: 0, y: -24)); ctx.addQuadCurve(to: CGPoint(x: 11, y: -4), control: CGPoint(x: 10, y: -16)); ctx.strokePath()
                ctx.move(to: CGPoint(x: 0, y: -24)); ctx.addQuadCurve(to: CGPoint(x: -10, y: -13), control: CGPoint(x: -8, y: -22)); ctx.strokePath()
                // 톱니 세 잎
                for (k, deg) in [CGFloat(150), 95, 40].enumerated() {
                    let a = deg * .pi / 180
                    ctx.saveGState(); ctx.translateBy(x: -10, y: -13); ctx.rotate(by: a)
                    let L: CGFloat = k == 1 ? 11 : 9.5, W: CGFloat = k == 1 ? 5 : 4.4
                    let leaf = CGMutablePath()
                    for j in 0...24 {
                        let t = CGFloat(j) / 24 * 2 * .pi
                        let saw: CGFloat = (j % 2 == 0 || j < 3 || j > 21) ? 1 : 0.84
                        let pt = CGPoint(x: L / 2 + L / 2 * cos(t + .pi) * -1 * saw, y: W * sin(t) * saw)
                        if j == 0 { leaf.move(to: pt) } else { leaf.addLine(to: pt) }
                    }
                    leaf.closeSubpath()
                    fillStroke(ctx, leaf, fade(rgb(0.4, 0.66, 0.3)), width: 0.9)
                    ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.5).cgColor); fine(ctx, 0.6)
                    ctx.move(to: CGPoint(x: 1, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.85, y: 0)); ctx.strokePath()
                    ctx.restoreGState()
                }
            }
            petalRing(ctx, n: 5, inner: 2, len: 6.5, width: 3, rot: .pi / 5 + spin, pointed: true, line: 0.8) { _ in fade(self.rgb(0.45, 0.66, 0.36)) }
            petalRing(ctx, n: 5, inner: 1, len: 8.4, width: 8.4, rot: spin) { _ in fade(.white) }
            for i in 0..<10 {
                let a = CGFloat(i) / 10 * 2 * .pi + spin
                dot(ctx, CGPoint(x: cos(a) * 4.2, y: sin(a) * 4.2), 0.8, fade(rgb(0.95, 0.75, 0.2)), line: false)
            }
            dot(ctx, o, 3, fade(rgb(0.82, 0.86, 0.36)))
            for (x, y) in [(-1.0, 0.8), (1.0, 0.6), (0.0, -1.0), (-0.9, -0.8), (1.1, -0.9), (0.0, 1.6)] {
                dot(ctx, CGPoint(x: x, y: y), 0.35, fade(rgb(0.6, 0.66, 0.2)), line: false)
            }
            if drawingIcon {   // 딸기는 꽃 앞에 겹쳐 매단다
                // 매달린 딸기 (끝이 아래로)
                let bc = CGPoint(x: 12, y: -12)
                let berry = CGMutablePath()
                berry.move(to: CGPoint(x: bc.x - 7, y: bc.y + 5))
                berry.addQuadCurve(to: CGPoint(x: bc.x, y: bc.y - 10), control: CGPoint(x: bc.x - 7.5, y: bc.y - 5))
                berry.addQuadCurve(to: CGPoint(x: bc.x + 7, y: bc.y + 5), control: CGPoint(x: bc.x + 7.5, y: bc.y - 5))
                berry.addQuadCurve(to: CGPoint(x: bc.x - 7, y: bc.y + 5), control: CGPoint(x: bc.x, y: bc.y + 8.5))
                ctx.saveGState(); ctx.addPath(berry); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(1, 0.42, 0.4)).cgColor, fade(rgb(0.9, 0.14, 0.2)).cgColor] as CFArray, locations: [0, 1]) {
                    ctx.drawRadialGradient(g, startCenter: CGPoint(x: bc.x - 2.5, y: bc.y + 1), startRadius: 0, endCenter: CGPoint(x: bc.x, y: bc.y - 2), endRadius: 11, options: [.drawsAfterEndLocation])
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(berry); ctx.strokePath()
                for (x, y) in [(-3.5, 1.5), (0.0, 2.0), (3.5, 1.5), (-2.0, -2.5), (2.0, -2.5), (0.0, -6.0), (-4.5, -1.0), (4.5, -1.0)] {
                    dot(ctx, CGPoint(x: bc.x + x, y: bc.y + y), 0.6, rgb(1, 0.9, 0.5), line: false)
                }
                petalRing(ctx, at: CGPoint(x: bc.x, y: bc.y + 5.5), n: 5, inner: 0, len: 5, width: 1.8, rot: 0.3, pointed: true, line: 0.6) { _ in fade(self.rgb(0.36, 0.62, 0.3)) }
            }
        case .eveningPrimrose:
            if hour >= 18 || hour < 6 {   // 밤에만 핀다: 끝이 오목한 하트 꽃잎 넷, 가운데 열십자 암술, 달빛처럼 은은히 빛난다
                glow(ctx, at: o, radius: 28, color: rgb(1, 0.95, 0.55), alpha: (0.5 + 0.1 * sin(time * 1.5)) * aura)
                let lemon = fade(rgb(1, 0.95, 0.56)), heart = fade(rgb(1, 0.84, 0.3))
                for i in 0..<4 {
                    ctx.saveGState(); ctx.rotate(by: .pi / 4 + CGFloat(i) * .pi / 2 + spin)
                    let petal = CGMutablePath()
                    petal.move(to: CGPoint(x: 1, y: 0))
                    petal.addCurve(to: CGPoint(x: 13.4, y: 3.6), control1: CGPoint(x: 3, y: 8), control2: CGPoint(x: 11.5, y: 9.6))
                    petal.addQuadCurve(to: CGPoint(x: 11.4, y: 0), control: CGPoint(x: 13.6, y: 0.8))   // 끝이 오목
                    petal.addQuadCurve(to: CGPoint(x: 13.4, y: -3.6), control: CGPoint(x: 13.6, y: -0.8))
                    petal.addCurve(to: CGPoint(x: 1, y: 0), control1: CGPoint(x: 11.5, y: -9.6), control2: CGPoint(x: 3, y: -8))
                    ctx.saveGState(); ctx.addPath(petal); ctx.clip()
                    if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [heart.cgColor, lemon.cgColor] as CFArray, locations: [0.05, 0.6]) {
                        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 14, options: [])
                    }
                    ctx.restoreGState()
                    ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.2)); ctx.addPath(petal); ctx.strokePath()
                    ctx.setStrokeColor(heart.withAlphaComponent(0.7).cgColor); ctx.setLineWidth(0.6)   // 가는 꽃잎 줄무늬 (마음에 들어 한 달맞이꽃은 화분에서도 그대로)
                    for dy in [CGFloat(-3.2), 0, 3.2] { ctx.move(to: CGPoint(x: 3, y: dy * 0.3)); ctx.addLine(to: CGPoint(x: 9.5, y: dy)); ctx.strokePath() }
                    ctx.restoreGState()
                }
                ctx.setStrokeColor(fade(rgb(0.93, 0.78, 0.3)).cgColor); ctx.setLineWidth(0.7)   // 수술 여덟
                for i in 0..<8 {
                    let a = CGFloat(i) / 8 * 2 * .pi + 0.2
                    let tip = CGPoint(x: cos(a) * 4.6, y: sin(a) * 4.6)
                    ctx.move(to: .zero); ctx.addLine(to: tip); ctx.strokePath()
                    dot(ctx, tip, 0.7, fade(rgb(0.9, 0.66, 0.2)), line: false)
                }
                ctx.setStrokeColor(fade(rgb(0.99, 0.97, 0.8)).cgColor); ctx.setLineWidth(1.3)   // 열십자 암술머리
                for i in 0..<4 {
                    let a = CGFloat(i) * .pi / 2 + 0.3
                    ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: cos(a) * 3.6, y: sin(a) * 3.6)); ctx.strokePath()
                }
                dot(ctx, o, 1.1, fade(rgb(0.99, 0.97, 0.8)), line: false)
            } else {
                // 낮: 노란 꽃잎이 꼬인 채 오므린 길쭉한 꽃봉오리를 붉은 기 도는 초록 꽃받침이 감싸고, 곁에 희미한 낮달이 떠 있다 (밤을 기다린다)
                let moonAt = CGPoint(x: 14, y: 15 + sin(time * 0.7) * 1.2)
                glow(ctx, at: moonAt, radius: 10, color: rgb(1, 0.96, 0.7), alpha: 0.5 * aura)
                let moon = CGMutablePath()
                moon.addArc(center: moonAt, radius: 5.4, startAngle: .pi * 0.35, endAngle: .pi * 1.65, clockwise: false)
                moon.addArc(center: CGPoint(x: moonAt.x - 2.6, y: moonAt.y + 0.7), radius: 4.2, startAngle: .pi * 1.55, endAngle: .pi * 0.45, clockwise: true)
                moon.closeSubpath()
                ctx.setFillColor(rgb(1, 0.95, 0.66).withAlphaComponent(aura).cgColor); ctx.addPath(moon); ctx.fillPath()
                ctx.setStrokeColor(rgb(0.78, 0.64, 0.3).withAlphaComponent(aura).cgColor); ctx.setLineWidth(0.9); ctx.addPath(moon); ctx.strokePath()

                ctx.saveGState(); ctx.rotate(by: spin * 1.5); ctx.scaleBy(x: 1.2, y: 1.2)
                // 꽃잎 꼬투리: 아래는 통통, 위로 뾰족
                let bud = CGMutablePath()
                bud.move(to: CGPoint(x: 0, y: -5))
                bud.addCurve(to: CGPoint(x: 0.6, y: 15), control1: CGPoint(x: 6.2, y: -1), control2: CGPoint(x: 3.4, y: 10))
                bud.addCurve(to: CGPoint(x: 0, y: -5), control1: CGPoint(x: -3, y: 10), control2: CGPoint(x: -6.2, y: -1))
                ctx.saveGState(); ctx.addPath(bud); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(0.96, 0.78, 0.22)).cgColor, fade(rgb(1, 0.94, 0.55)).cgColor] as CFArray, locations: [0, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: -5), end: CGPoint(x: 0, y: 15), options: [])
                }
                // 꼬인 꽃잎 결: 비스듬한 나선 줄
                ctx.setStrokeColor(fade(rgb(0.86, 0.62, 0.12)).withAlphaComponent(0.8).cgColor); ctx.setLineWidth(0.8)
                for k in 0..<4 {
                    let y0 = -3 + CGFloat(k) * 4.5
                    ctx.move(to: CGPoint(x: -5, y: y0)); ctx.addQuadCurve(to: CGPoint(x: 5, y: y0 + 5.5), control: CGPoint(x: 0, y: y0 + 1)); ctx.strokePath()
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(bud); ctx.strokePath()
                // 꽃받침 둘: 아래쪽을 감싸 올라가고 가장자리가 붉다
                for side in [CGFloat(-1), 1] {
                    let sep = CGMutablePath()
                    sep.move(to: CGPoint(x: 0, y: -6))
                    sep.addCurve(to: CGPoint(x: side * 1.6, y: 9), control1: CGPoint(x: side * 6.4, y: -2), control2: CGPoint(x: side * 4.6, y: 6))
                    sep.addCurve(to: CGPoint(x: side * 0.4, y: -6), control1: CGPoint(x: side * 2.4, y: 4), control2: CGPoint(x: side * 2, y: -2))
                    fillStroke(ctx, sep, fade(rgb(0.55, 0.72, 0.36)), width: 1)
                    ctx.setStrokeColor(fade(rgb(0.84, 0.36, 0.3)).withAlphaComponent(0.75).cgColor); ctx.setLineWidth(0.8)
                    ctx.move(to: CGPoint(x: side * 3.6, y: 0)); ctx.addQuadCurve(to: CGPoint(x: side * 1.8, y: 8.2), control: CGPoint(x: side * 4, y: 5)); ctx.strokePath()
                }
                // 꽃받침 아래 통 (씨방)
                let tube = CGPath(roundedRect: CGRect(x: -1.8, y: -9, width: 3.6, height: 4.5), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
                fillStroke(ctx, tube, fade(rgb(0.5, 0.68, 0.34)), width: 1)
                ctx.restoreGState()
            }
        case .rainbow:
            // 무지개꽃: 꽃 뒤로 작은 무지개가 걸리고, 꽃잎마다 안쪽은 진주빛, 끝으로 갈수록 무지갯빛이 번져
            // 이웃 꽃잎 빛깔로 물든다. 빛깔은 천천히 돌며 흐르고, 가운데 진주가 반짝인다
            ctx.setLineWidth(1.7)
            for k in 0..<7 {
                let r = 21 - CGFloat(k) * 1.6
                ctx.setStrokeColor(fade(NSColor(calibratedHue: CGFloat(k) / 7 * 0.8, saturation: 0.55, brightness: 1, alpha: 1)).withAlphaComponent(0.55 * aura).cgColor)
                ctx.addArc(center: CGPoint(x: 0, y: -2), radius: r, startAngle: .pi * 0.12, endAngle: .pi * 0.88, clockwise: false); ctx.strokePath()
            }
            let flow = time * 0.05
            func hue(_ h: CGFloat, _ sat: CGFloat = 0.6) -> NSColor {
                fade(NSColor(calibratedHue: (h + flow).truncatingRemainder(dividingBy: 1), saturation: sat, brightness: 1, alpha: 1))
            }
            for i in 0..<7 {
                ctx.saveGState(); ctx.rotate(by: CGFloat(i) / 7 * 2 * .pi + spin)
                let L: CGFloat = 12.5, W: CGFloat = 4.6
                let pt = CGMutablePath()
                pt.move(to: CGPoint(x: 2, y: 0))
                pt.addCurve(to: CGPoint(x: L, y: 0), control1: CGPoint(x: L * 0.3, y: W * 1.2), control2: CGPoint(x: L * 1.02, y: W))
                pt.addCurve(to: CGPoint(x: 2, y: 0), control1: CGPoint(x: L * 1.02, y: -W), control2: CGPoint(x: L * 0.3, y: -W * 1.2))
                let h0 = CGFloat(i) / 7
                ctx.saveGState(); ctx.addPath(pt); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(1, 0.98, 0.96)).cgColor, hue(h0, 0.35).cgColor, hue(h0).cgColor, hue(h0 + 1 / 14, 0.7).cgColor] as CFArray, locations: [0, 0.3, 0.7, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 2, y: 0), end: CGPoint(x: L, y: 0), options: [])
                }
                ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor); ctx.setLineWidth(0.9)   // 진주빛 윤
                ctx.move(to: CGPoint(x: 4, y: W * 0.35)); ctx.addQuadCurve(to: CGPoint(x: L * 0.8, y: W * 0.3), control: CGPoint(x: L * 0.5, y: W * 0.75)); ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(pt); ctx.strokePath()
                ctx.restoreGState()
            }
            let pearl = CGPath(ellipseIn: CGRect(x: -3.8, y: -3.8, width: 7.6, height: 7.6), transform: nil)
            fillRadial(ctx, pearl, colors: [.white, fade(rgb(0.95, 0.93, 1)), hue(0.6, 0.15)], stops: [0, 0.5, 1], center: CGPoint(x: -1.2, y: 1.2), radius: 5, line: 1)
            sparkle(ctx, at: CGPoint(x: -1, y: 1), r: 1.6 + 0.6 * sin(time * 2.4), color: rgb(1, 0.96, 0.75))
        case .forsythia:
            // 가지 셋이 휘어 오르고, 가지마다 네 갈래 노란 꽃이 다닥다닥
            let yellow = fade(rgb(1, 0.82, 0.12)), twig = rgb(0.52, 0.4, 0.22)
            let start = CGPoint(x: 0, y: -6)
            for (k, end) in [CGPoint(x: -15, y: 16), CGPoint(x: 14, y: 19), CGPoint(x: 1, y: 26)].enumerated() {
                let ctrl = CGPoint(x: end.x * 0.2, y: end.y * 0.6)
                ctx.setStrokeColor(twig.cgColor); ctx.setLineWidth(1.6)
                ctx.move(to: start); ctx.addQuadCurve(to: end, control: ctrl); ctx.strokePath()
                // 가지 끝에 막 돋는 연두 새잎 한 쌍
                for sd in [CGFloat(-1), 1] {
                    ctx.saveGState(); ctx.translateBy(x: end.x, y: end.y); ctx.rotate(by: atan2(end.y - ctrl.y, end.x - ctrl.x) + sd * 0.6)
                    let lf = CGMutablePath()
                    lf.move(to: .zero); lf.addQuadCurve(to: CGPoint(x: 4.6, y: 0), control: CGPoint(x: 2.3, y: 1.8)); lf.addQuadCurve(to: .zero, control: CGPoint(x: 2.3, y: -1.8))
                    ctx.setFillColor(fade(rgb(0.62, 0.82, 0.38)).cgColor); ctx.addPath(lf); ctx.fillPath()
                    ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.6)); ctx.addPath(lf); ctx.strokePath()
                    ctx.restoreGState()
                }
                for t in [CGFloat(0.42), 0.7, 0.97] {
                    let u = 1 - t
                    let p = CGPoint(x: u * u * start.x + 2 * u * t * ctrl.x + t * t * end.x, y: u * u * start.y + 2 * u * t * ctrl.y + t * t * end.y)
                    for j in 0..<4 {   // 네 갈래 꽃잎: 밑동은 짙은 금빛, 끝으로 갈수록 밝고 살짝 비틀린다
                        ctx.saveGState(); ctx.translateBy(x: p.x, y: p.y); ctx.rotate(by: CGFloat(k) + t * 3 + spin + CGFloat(j) * .pi / 2)
                        let pt = CGMutablePath()
                        pt.move(to: CGPoint(x: 0.5, y: 0))
                        pt.addCurve(to: CGPoint(x: 6, y: 0.6), control1: CGPoint(x: 2, y: 2.8), control2: CGPoint(x: 5.2, y: 2.6))
                        pt.addCurve(to: CGPoint(x: 0.5, y: 0), control1: CGPoint(x: 6, y: -1.2), control2: CGPoint(x: 2.4, y: -2.2))
                        fillRadial(ctx, pt, colors: [fade(rgb(0.96, 0.62, 0.06)), yellow, fade(rgb(1, 0.92, 0.42))], stops: [0, 0.4, 1], radius: 6, line: 0.8)
                        ctx.restoreGState()
                    }
                    dot(ctx, p, 1.1, fade(rgb(0.9, 0.56, 0.08)), line: false)
                }
            }
        case .azalea:
            // 진달래: 깔때기 모양으로 벌어진 분홍 꽃 둘. 꽃잎 다섯은 끝이 둥글고 살짝 물결지며, 안쪽(목)이 짙다.
            // 윗꽃잎에 진한 점무늬, 긴 수술이 위로 휘어 나온다
            let pink = fade(rgb(0.95, 0.5, 0.76)), light = fade(rgb(1, 0.74, 0.88)), throat = fade(rgb(0.84, 0.24, 0.56)), deep = fade(rgb(0.72, 0.16, 0.46))
            for (c2, s2) in [(CGPoint(x: -9, y: -5), CGFloat(0.7)), (CGPoint(x: 2, y: 2), CGFloat(1))] {
                ctx.saveGState(); ctx.translateBy(x: c2.x, y: c2.y); ctx.scaleBy(x: s2, y: s2)
                for i in 0..<5 {
                    ctx.saveGState(); ctx.rotate(by: .pi / 2 + CGFloat(i) / 5 * 2 * .pi + spin)
                    let L: CGFloat = 11, W: CGFloat = 6.6
                    let pt = CGMutablePath()
                    pt.move(to: CGPoint(x: 0.5, y: 0))
                    pt.addCurve(to: CGPoint(x: L, y: W * 0.3), control1: CGPoint(x: L * 0.3, y: W * 0.95), control2: CGPoint(x: L * 0.95, y: W * 1.05))
                    pt.addQuadCurve(to: CGPoint(x: L * 0.98, y: -W * 0.3), control: CGPoint(x: L * 1.12, y: 0))
                    pt.addCurve(to: CGPoint(x: 0.5, y: 0), control1: CGPoint(x: L * 0.95, y: -W * 1.05), control2: CGPoint(x: L * 0.3, y: -W * 0.95))
                    ctx.saveGState(); ctx.addPath(pt); ctx.clip()
                    if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [throat.cgColor, pink.cgColor, light.cgColor] as CFArray, locations: [0.05, 0.45, 1]) {
                        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: L, options: [.drawsAfterEndLocation])
                    }
                    ctx.setStrokeColor(throat.withAlphaComponent(0.35).cgColor); fine(ctx, 0.5)   // 꽃잎 결
                    ctx.move(to: CGPoint(x: 2, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.85, y: 0)); ctx.strokePath()
                    if i == 0 {   // 윗꽃잎 점무늬
                        for (x, y) in [(3.2, 0.0), (4.4, 1.4), (4.4, -1.4), (5.8, 0.4), (5.6, -2.2), (3.4, 2.0)] {
                            ctx.setFillColor(deep.cgColor); ctx.fillEllipse(in: CGRect(x: x - 0.55, y: y - 0.55, width: 1.1, height: 1.1))
                        }
                    }
                    ctx.restoreGState()
                    ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(pt); ctx.strokePath()
                    ctx.restoreGState()
                }
                ctx.setStrokeColor(deep.cgColor); ctx.setLineWidth(0.8)
                for i in 0..<5 {
                    let e = CGPoint(x: -7 + CGFloat(i) * 3.5, y: 14 - CGFloat(abs(i - 2)) * 1.8)
                    ctx.move(to: .zero); ctx.addQuadCurve(to: e, control: CGPoint(x: e.x * 0.2, y: e.y * 0.75)); ctx.strokePath()
                    dot(ctx, e, 1, fade(rgb(0.55, 0.15, 0.35)), line: false)
                }
                ctx.restoreGState()
            }
        case .mossRose:
            // 채송화: 통통한 바늘 잎(끝이 발그레) 위로 비단 같은 꽃잎 다섯이 핀다. 꽃잎 끝은 살짝 파이고,
            // 가운데는 옅게 바래며 노란 수술이 소복하다. 해가 나면 열리고 흐리거나 밤이면 꼬여 닫힌다. 빛깔은 화분마다 하나
            let seed = (growth.born ?? "").unicodeScalars.reduce(growth.generation) { $0 + Int($1.value) }
            let color = fade([rgb(0.95, 0.25, 0.55), rgb(1, 0.5, 0.14), rgb(1, 0.82, 0.22)][seed % 3])
            let open = sc.sunny && (sc.part == .morning || sc.part == .day)
            // 다육질 바늘 잎
            for (k, deg) in [CGFloat(-175), -150, -125, -100, -78, -55, -30, -5].enumerated() {   // 꽃 아래로 삐져나오게
                let a = deg * .pi / 180, L: CGFloat = k % 2 == 0 ? 11 : 9
                ctx.saveGState(); ctx.translateBy(x: 1, y: -9); ctx.rotate(by: a)
                let nd = CGMutablePath()
                nd.move(to: CGPoint(x: 0, y: -1.1))
                nd.addQuadCurve(to: CGPoint(x: L, y: 0), control: CGPoint(x: L * 0.7, y: -1.9))
                nd.addQuadCurve(to: CGPoint(x: 0, y: 1.1), control: CGPoint(x: L * 0.7, y: 1.9))
                ctx.saveGState(); ctx.addPath(nd); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(0.42, 0.68, 0.3)).cgColor, fade(rgb(0.55, 0.74, 0.34)).cgColor, fade(rgb(0.82, 0.42, 0.38)).cgColor] as CFArray, locations: [0, 0.7, 1]) {
                    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: L, y: 0), options: [])
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.7)); ctx.addPath(nd); ctx.strokePath()
                ctx.restoreGState()
            }
            let pale = color.blended(withFraction: 0.5, of: .white) ?? color
            for (c2, s2) in [(CGPoint(x: 9, y: -5), CGFloat(0.62)), (CGPoint.zero, CGFloat(1))] {
                ctx.saveGState(); ctx.translateBy(x: c2.x, y: c2.y); ctx.scaleBy(x: s2, y: s2)
                if open {
                    for i in 0..<5 {
                        ctx.saveGState(); ctx.rotate(by: .pi / 2 + CGFloat(i) / 5 * 2 * .pi + spin)
                        let L: CGFloat = 10.5, W: CGFloat = 6.4
                        let pt = CGMutablePath()
                        pt.move(to: CGPoint(x: 0.5, y: 0))
                        pt.addCurve(to: CGPoint(x: L, y: W * 0.4), control1: CGPoint(x: L * 0.25, y: W * 1.05), control2: CGPoint(x: L * 0.85, y: W * 1.05))
                        pt.addQuadCurve(to: CGPoint(x: L * 0.86, y: 0), control: CGPoint(x: L * 1.02, y: W * 0.1))   // 끝이 살짝 파인다
                        pt.addQuadCurve(to: CGPoint(x: L, y: -W * 0.4), control: CGPoint(x: L * 1.02, y: -W * 0.1))
                        pt.addCurve(to: CGPoint(x: 0.5, y: 0), control1: CGPoint(x: L * 0.85, y: -W * 1.05), control2: CGPoint(x: L * 0.25, y: -W * 1.05))
                        ctx.saveGState(); ctx.addPath(pt); ctx.clip()
                        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [pale.cgColor, color.cgColor] as CFArray, locations: [0.15, 0.7]) {
                            ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: L, options: [.drawsAfterEndLocation])
                        }
                        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor); fine(ctx, 0.5)   // 비단결
                        for dy in [CGFloat(-2), 0, 2] { ctx.move(to: CGPoint(x: 3, y: dy * 0.4)); ctx.addLine(to: CGPoint(x: L * 0.8, y: dy)); ctx.strokePath() }
                        ctx.restoreGState()
                        ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(pt); ctx.strokePath()
                        ctx.restoreGState()
                    }
                    for i in 0..<12 {   // 소복한 수술
                        let a = CGFloat(i) / 12 * 2 * .pi
                        let r: CGFloat = i % 2 == 0 ? 2.7 : 2
                        dot(ctx, CGPoint(x: cos(a) * r, y: sin(a) * r), 0.75, fade(rgb(1, 0.86, 0.22)), line: false)
                    }
                    dot(ctx, o, 1.2, fade(rgb(0.95, 0.75, 0.2)), line: false)
                } else {
                    // 꼬여 닫힌 봉오리
                    let bud = CGMutablePath()
                    bud.move(to: CGPoint(x: -3.6, y: -3))
                    bud.addCurve(to: CGPoint(x: 0.8, y: 9), control1: CGPoint(x: -5.5, y: 3), control2: CGPoint(x: -2, y: 7.5))
                    bud.addCurve(to: CGPoint(x: 3.6, y: -3), control1: CGPoint(x: 3, y: 7.5), control2: CGPoint(x: 5.5, y: 3))
                    bud.closeSubpath()
                    fillStroke(ctx, bud, color, width: 1.1)
                    ctx.setStrokeColor(pale.withAlphaComponent(0.8).cgColor); ctx.setLineWidth(0.8)
                    for k in 0..<3 {
                        let y0 = -1 + CGFloat(k) * 3.2
                        ctx.move(to: CGPoint(x: -4, y: y0)); ctx.addQuadCurve(to: CGPoint(x: 3.5, y: y0 + 3.4), control: CGPoint(x: 0, y: y0 + 0.4)); ctx.strokePath()
                    }
                    petalRing(ctx, at: CGPoint(x: 0, y: -3), n: 2, inner: 0, len: 3.6, width: 2, rot: -0.6, pointed: true, line: 0.6) { _ in fade(self.rgb(0.45, 0.68, 0.32)) }
                }
                ctx.restoreGState()
            }
        case .babysBreath:
            // 안개꽃: 가는 꽃대가 두세 번씩 갈라지며 부채처럼 퍼지고, 가지 끝마다 아주 작은 하얀 꽃(다섯 잎)과 봉오리가 구름처럼 모인다
            let twig = fade(rgb(0.5, 0.64, 0.44))
            var tips: [CGPoint] = []
            func branch(_ from: CGPoint, _ ang: CGFloat, _ len: CGFloat, _ depth: Int, _ seed: Int) {
                let to = CGPoint(x: from.x + cos(ang) * len, y: from.y + sin(ang) * len)
                ctx.setStrokeColor(twig.cgColor); ctx.setLineWidth(depth == 0 ? 1.1 : 0.7)
                ctx.move(to: from); ctx.addLine(to: to); ctx.strokePath()
                if depth >= 2 { tips.append(to); return }
                let spread: CGFloat = depth == 0 ? 0.5 : 0.62
                for (k, d) in [-spread, spread * 0.15, spread].enumerated() where !(depth == 1 && k == 1 && seed % 2 == 0) {
                    branch(to, ang + d, len * 0.62, depth + 1, seed * 3 + k)
                }
            }
            for (k, (a, len)) in [(CGFloat(2.35), CGFloat(9)), (1.85, 12), (1.3, 11.5), (0.8, 8.5)].enumerated() { branch(CGPoint(x: 0, y: -6), a, len, 0, k + 1) }
            for (i, p) in tips.enumerated() {
                let r: CGFloat = 1.9
                for j in 0..<5 {   // 다섯 잎
                    let a = CGFloat(j) / 5 * 2 * .pi + CGFloat(i)
                    ctx.setFillColor(fade(.white).cgColor)
                    ctx.fillEllipse(in: CGRect(x: p.x + cos(a) * r * 0.6 - r * 0.55, y: p.y + sin(a) * r * 0.6 - r * 0.55, width: r * 1.1, height: r * 1.1))
                }
                ctx.setStrokeColor(rgb(0.72, 0.74, 0.7).withAlphaComponent(0.8).cgColor); fine(ctx, 0.4)
                ctx.addPath(CGPath(ellipseIn: CGRect(x: p.x - r * 1.15, y: p.y - r * 1.15, width: r * 2.3, height: r * 2.3), transform: nil)); ctx.strokePath()
                dot(ctx, p, 0.45, fade(rgb(0.86, 0.84, 0.62)), line: false)
                if i % 3 == 1 {   // 곁에 맺힌 봉오리
                    dot(ctx, CGPoint(x: p.x + 2.4, y: p.y + 1.6), 0.9, fade(rgb(0.92, 0.96, 0.86)), line: false)
                }
            }
        case .chrysanthemum:
            // 국화: 안으로 오목하게 말린 숟가락 꽃잎이 겹겹이 모여 공처럼 봉긋하다. 바깥은 밝은 금빛, 안으로 갈수록 짙은 주황,
            // 꽃잎마다 가운데 홈이 지고 끝이 둥글게 말린다
            func spoon(_ n: Int, inner: CGFloat, len L: CGFloat, w W: CGFloat, rot: CGFloat, _ base: NSColor, _ tip: NSColor) {
                for i in 0..<n {
                    ctx.saveGState(); ctx.rotate(by: rot + CGFloat(i) / CGFloat(n) * 2 * .pi)
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: inner, y: 0))
                    p.addCurve(to: CGPoint(x: inner + L, y: 0), control1: CGPoint(x: inner + L * 0.35, y: W * 0.62), control2: CGPoint(x: inner + L * 1.02, y: W * 0.7))
                    p.addCurve(to: CGPoint(x: inner, y: 0), control1: CGPoint(x: inner + L * 1.02, y: -W * 0.7), control2: CGPoint(x: inner + L * 0.35, y: -W * 0.62))
                    ctx.saveGState(); ctx.addPath(p); ctx.clip()
                    if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [base.cgColor, tip.cgColor] as CFArray, locations: [0.1, 0.9]) {
                        ctx.drawLinearGradient(g, start: CGPoint(x: inner, y: 0), end: CGPoint(x: inner + L, y: 0), options: [])
                    }
                    ctx.setStrokeColor(base.withAlphaComponent(0.8).cgColor); fine(ctx, 0.6)   // 가운데 홈
                    ctx.move(to: CGPoint(x: inner + 1, y: 0)); ctx.addLine(to: CGPoint(x: inner + L * 0.72, y: 0)); ctx.strokePath()
                    ctx.restoreGState()
                    ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(0.7)); ctx.addPath(p); ctx.strokePath()
                    ctx.restoreGState()
                }
            }
            spoon(20, inner: 3.5, len: 10.5, w: 3.2, rot: spin, fade(rgb(0.95, 0.62, 0.1)), fade(rgb(1, 0.86, 0.36)))
            spoon(16, inner: 2.5, len: 8, w: 3.1, rot: 0.16 + spin, fade(rgb(0.93, 0.56, 0.08)), fade(rgb(1, 0.8, 0.28)))
            spoon(12, inner: 1.5, len: 5.6, w: 2.9, rot: 0.05 + spin, fade(rgb(0.9, 0.48, 0.06)), fade(rgb(1, 0.72, 0.2)))
            spoon(7, inner: 0.4, len: 3.4, w: 2.5, rot: 0.4 + spin, fade(rgb(0.86, 0.42, 0.05)), fade(rgb(0.98, 0.64, 0.14)))
            dot(ctx, o, 1.1, fade(rgb(0.78, 0.36, 0.04)), line: false)
        case .daffodil:
            // 고개를 살짝 숙인 꽃: 연노랑 꽃잎 여섯, 가운데 주름진 진노랑 나팔
            ctx.saveGState(); ctx.rotate(by: -0.35 + spin)
            for i in 0..<6 {   // 꽃잎: 밑동은 크림빛, 끝으로 갈수록 연노랑, 가운데 결 한 줄
                ctx.saveGState(); ctx.rotate(by: .pi / 2 + CGFloat(i) / 6 * 2 * .pi)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 1, y: 0))
                p.addQuadCurve(to: CGPoint(x: 12, y: 0), control: CGPoint(x: 6.5, y: 7))
                p.addQuadCurve(to: CGPoint(x: 1, y: 0), control: CGPoint(x: 6.5, y: -7))
                fillRadial(ctx, p, colors: [fade(rgb(1, 0.98, 0.86)), fade(rgb(0.99, 0.94, 0.62)), fade(rgb(0.98, 0.88, 0.46))], stops: [0, 0.55, 1], radius: 12, line: 1.6)
                ctx.setStrokeColor(rgb(0.9, 0.8, 0.4).withAlphaComponent(0.6).cgColor); fine(ctx, 0.6)
                ctx.move(to: CGPoint(x: 3, y: 0)); ctx.addLine(to: CGPoint(x: 9.5, y: 0)); ctx.strokePath()
                ctx.restoreGState()
            }
            // 가운데 나팔: 가장자리가 주름진 진노랑 컵, 안쪽은 깊어 보이게 진하게, 수술 셋
            let rim = CGMutablePath()
            for k in 0...20 {
                let a = CGFloat(k) / 20 * 2 * .pi
                let r: CGFloat = k % 2 == 0 ? 6 : 5.1
                let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
                if k == 0 { rim.move(to: pt) } else { rim.addLine(to: pt) }
            }
            rim.closeSubpath()
            fillRadial(ctx, rim, colors: [fade(rgb(0.9, 0.46, 0.06)), fade(rgb(1, 0.66, 0.1)), fade(rgb(1, 0.82, 0.3))], stops: [0, 0.6, 1], radius: 6.2, line: 1.1)   // 나팔: 깊은 안쪽 → 밝은 주름 테
            dot(ctx, o, 3.9, fade(rgb(1, 0.6, 0.1)), line: false)
            dot(ctx, CGPoint(x: 0.4, y: -0.3), 2.6, fade(rgb(0.86, 0.44, 0.06)), line: false)
            for a in [CGFloat(0.6), 2.6, 4.6] { dot(ctx, CGPoint(x: cos(a) * 1.3, y: sin(a) * 1.3), 0.6, fade(rgb(1, 0.92, 0.55)), line: false) }
            ctx.restoreGState()
        case .balsam:
            // 봉숭아: 곧은 줄기에 톱니진 가는 잎이 어긋나고, 잎겨드랑이마다 꽃이 짧은 꽃자루에 매달린다.
            // 꽃은 둥근 고깔(윗꽃잎) 아래로 넓은 날개 꽃잎 둘이 하트처럼 벌어지고, 목은 하얗다. 뒤로 꿀주머니 꽁지가 말린다
            let colors = [fade(rgb(0.93, 0.22, 0.38)), fade(rgb(0.98, 0.5, 0.62)), fade(rgb(0.86, 0.16, 0.3))]
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(2.6))
            ctx.move(to: CGPoint(x: 0, y: -8)); ctx.addLine(to: CGPoint(x: 0, y: 15)); ctx.strokePath()
            ctx.setStrokeColor(fade(rgb(0.55, 0.75, 0.4)).cgColor); ctx.setLineWidth(1.4)
            ctx.move(to: CGPoint(x: 0, y: -8)); ctx.addLine(to: CGPoint(x: 0, y: 15)); ctx.strokePath()
            for (node, deg, L) in [(CGPoint(x: 0, y: -6), CGFloat(-28), CGFloat(13)), (CGPoint(x: 0, y: 6), 205, 12), (CGPoint(x: 0, y: 14), 28, 9)] {   // 톱니진 가는 잎
                ctx.saveGState(); ctx.translateBy(x: node.x, y: node.y); ctx.rotate(by: deg * .pi / 180)
                let W: CGFloat = L * 0.2
                let lf = CGMutablePath()
                for j in 0...22 {
                    let t = CGFloat(j) / 22 * 2 * .pi
                    let saw: CGFloat = j % 2 == 1 && j > 2 && j < 20 && j != 11 ? 0.8 : 1
                    let pt = CGPoint(x: L / 2 - L / 2 * cos(t), y: W * sin(t) * (0.55 + 0.45 * sin(t / 2)) * saw)
                    if j == 0 { lf.move(to: pt) } else { lf.addLine(to: pt) }
                }
                lf.closeSubpath()
                ctx.setFillColor(fade(rgb(0.42, 0.68, 0.32)).cgColor); ctx.addPath(lf); ctx.fillPath()
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.9)); ctx.addPath(lf); ctx.strokePath()
                ctx.setStrokeColor(Config.leafLine.withAlphaComponent(0.4).cgColor); fine(ctx, 0.5)
                ctx.move(to: CGPoint(x: 1, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.85, y: 0)); ctx.strokePath()
                ctx.restoreGState()
            }
            for (i, (node, at)) in [(CGPoint(x: 0, y: -2), CGPoint(x: -8, y: -3)), (CGPoint(x: 0, y: 3), CGPoint(x: 8.5, y: 1)), (CGPoint(x: 0, y: 12), CGPoint(x: -4, y: 12.5))].enumerated() {
                let col = colors[i], side: CGFloat = at.x < 0 ? -1 : 1
                let deep = col.blended(withFraction: 0.25, of: .black) ?? col, pale = col.blended(withFraction: 0.4, of: .white) ?? col
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.9))   // 꽃자루
                ctx.move(to: node); ctx.addQuadCurve(to: CGPoint(x: at.x - side * 1.5, y: at.y + 3), control: CGPoint(x: (node.x + at.x) / 2, y: node.y + 3)); ctx.strokePath()
                ctx.saveGState(); ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: side * -0.15 + spin); ctx.scaleBy(x: i == 2 ? 0.85 : 1, y: i == 2 ? 0.85 : 1)
                let spur = CGMutablePath()   // 꿀주머니 꽁지
                spur.move(to: CGPoint(x: -side * 1, y: 3.5)); spur.addQuadCurve(to: CGPoint(x: -side * 6.5, y: 6.4), control: CGPoint(x: -side * 5.5, y: 3))
                spur.addQuadCurve(to: CGPoint(x: -side * 5, y: 8), control: CGPoint(x: -side * 7.4, y: 8.4))
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(2.4)); ctx.addPath(spur); ctx.strokePath()
                ctx.setStrokeColor(deep.cgColor); ctx.setLineWidth(1.2); ctx.addPath(spur); ctx.strokePath()
                // 고깔 윗꽃잎
                let hood = CGMutablePath()
                hood.move(to: CGPoint(x: -4.2, y: 0.5))
                hood.addCurve(to: CGPoint(x: 4.2, y: 0.5), control1: CGPoint(x: -4.6, y: 6.8), control2: CGPoint(x: 4.6, y: 6.8))
                hood.closeSubpath()
                fillRadial(ctx, hood, colors: [col, deep], stops: [0.2, 1], center: CGPoint(x: -1, y: 3.5), radius: 6, line: 1)
                // 하트처럼 벌어진 날개 꽃잎 둘
                for sx in [CGFloat(-1), 1] {
                    let wing = CGMutablePath()
                    wing.move(to: CGPoint(x: 0, y: 0.8))
                    wing.addCurve(to: CGPoint(x: sx * 1, y: -8.2), control1: CGPoint(x: sx * 7.8, y: 2.4), control2: CGPoint(x: sx * 7.4, y: -6.8))
                    wing.addQuadCurve(to: CGPoint(x: 0, y: 0.8), control: CGPoint(x: sx * 0.2, y: -4))
                    fillRadial(ctx, wing, colors: [pale, col, deep], stops: [0, 0.5, 1], center: CGPoint(x: 0, y: -0.5), radius: 9, line: 1)
                    ctx.setStrokeColor(deep.withAlphaComponent(0.45).cgColor); fine(ctx, 0.5)   // 꽃잎 결
                    ctx.move(to: CGPoint(x: sx * 0.6, y: -0.5)); ctx.addQuadCurve(to: CGPoint(x: sx * 3.6, y: -6.4), control: CGPoint(x: sx * 3.6, y: -1.6)); ctx.strokePath()
                }
                dot(ctx, CGPoint(x: 0, y: 0.2), 1.6, fade(rgb(1, 0.94, 0.9)), line: false)   // 하얀 목
                dot(ctx, CGPoint(x: 0, y: 0.1), 0.6, fade(rgb(0.95, 0.72, 0.25)), line: false)
                ctx.restoreGState()
            }
        case .forgetMeNot:
            let blue = fade(rgb(0.45, 0.65, 0.98))
            let spots = [CGPoint(x: 0, y: 2), CGPoint(x: -8, y: -2), CGPoint(x: 8, y: 0), CGPoint(x: -4, y: 9),
                         CGPoint(x: 5, y: 9), CGPoint(x: -11, y: 6), CGPoint(x: 11, y: 7)]
            for (i, p) in spots.enumerated() {
                let s2: CGFloat = i == 0 ? 1 : 0.8
                petalRing(ctx, at: p, n: 5, inner: 0.6, len: 4.4 * s2, width: 4.4 * s2, rot: CGFloat(i) * 0.7 + spin, line: 0.7) { _ in blue }
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [NSColor.white.withAlphaComponent(0.7).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0.3, 1]) {
                    ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: 3.6 * s2, options: [])   // 가운데로 갈수록 하얗게
                }
                dot(ctx, p, 1.5 * s2, fade(rgb(1, 0.96, 0.75)), line: false)
                dot(ctx, p, 0.7 * s2, fade(rgb(1, 0.75, 0.2)), line: false)
            }
            for (q, r) in [(CGPoint(x: 13, y: 12), CGFloat(1.6)), (CGPoint(x: 10.6, y: 14), 1.2), (CGPoint(x: 14.4, y: 9.2), 1.1)] {   // 말린 끝의 분홍 봉오리
                dot(ctx, q, r, fade(rgb(0.92, 0.58, 0.78)))
            }
        case .lotus:
            // 둥근 연잎 위에 핀다. 비 오면 잎 위로 물방울이 굴러간다
            let pad = CGPath(ellipseIn: CGRect(x: -17, y: -12, width: 34, height: 9), transform: nil)
            fillRadial(ctx, pad, colors: [fade(rgb(0.5, 0.76, 0.44)), fade(rgb(0.32, 0.58, 0.32))], stops: [0, 1], center: CGPoint(x: 0, y: -7.5), radius: 17, line: 1.3)
            ctx.setStrokeColor(rgb(0.25, 0.48, 0.27).cgColor); ctx.setLineWidth(0.8)
            for x in [CGFloat(-10), -4, 4, 10] { ctx.move(to: CGPoint(x: 0, y: -7.5)); ctx.addLine(to: CGPoint(x: x, y: -10.5)); ctx.strokePath() }
            if sc.rainy {
                let roll = (time * 0.4).truncatingRemainder(dividingBy: 1)
                dot(ctx, CGPoint(x: -13 + roll * 26, y: -7), 1.7, rgb(0.78, 0.92, 1))
            }
            let pale = fade(rgb(0.99, 0.84, 0.9)), pink = fade(rgb(0.94, 0.48, 0.66))
            for (a, len) in [(CGFloat(-1.15), CGFloat(15)), (1.15, 15), (-0.65, 18), (0.65, 18), (-0.25, 20), (0.25, 20), (0, 21)] {
                ctx.saveGState(); ctx.translateBy(x: 0, y: -6); ctx.rotate(by: a)
                let pt = CGMutablePath()
                pt.move(to: .zero)
                pt.addQuadCurve(to: CGPoint(x: 0, y: len), control: CGPoint(x: 8, y: len * 0.45))
                pt.addQuadCurve(to: .zero, control: CGPoint(x: -8, y: len * 0.45))
                ctx.saveGState(); ctx.addPath(pt); ctx.clip()   // 밑동은 하얗고 끝으로 갈수록 분홍이 번진다
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(1, 0.97, 0.97)).cgColor, pale.cgColor, pink.cgColor] as CFArray, locations: [0, 0.45, 0.95]) {
                    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: len), options: [])
                }
                ctx.setStrokeColor(pink.withAlphaComponent(0.35).cgColor); fine(ctx, 0.5)   // 꽃잎 결
                for dx in [CGFloat(-1.6), 0, 1.6] { ctx.move(to: CGPoint(x: dx * 0.3, y: 1)); ctx.addLine(to: CGPoint(x: dx, y: len * 0.85)); ctx.strokePath() }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(pt); ctx.strokePath()
                ctx.restoreGState()
            }
        case .peony:
            // 모란: 가장자리가 물결치는 큰 꽃잎이 세 겹으로 넉넉히 펼쳐진다. 밑동은 진분홍, 끝으로 갈수록 연해지고,
            // 가운데엔 금빛 수술이 소복하다
            let crease = fade(rgb(0.72, 0.2, 0.42))   // 안쪽 겹은 갈색 대신 짙은 분홍 테로 (덜 답답하게)
            func ruffled(_ n: Int, R: CGFloat, half: CGFloat, rot: CGFloat, base: NSColor, edge: NSColor, line: CGFloat, lineColor: NSColor = Config.potLine) {
                for i in 0..<n {
                    let a0 = rot + CGFloat(i) / CGFloat(n) * 2 * .pi + spin
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: cos(a0) * 1.2, y: sin(a0) * 1.2))
                    let m = 20
                    for k in 0...m {
                        let t = CGFloat(k) / CGFloat(m)
                        let a = a0 - half + 2 * half * t
                        let r = R * (0.84 + 0.16 * sin(t * .pi)) * (1 + 0.035 * sin(t * 2 * 2 * .pi + CGFloat(i)))   // 완만한 물결 가장자리
                        p.addLine(to: CGPoint(x: cos(a) * r, y: sin(a) * r))
                    }
                    p.closeSubpath()
                    fillRadial(ctx, p, colors: [base, base, edge], stops: [0, 0.3, 1], radius: R, line: line, lineColor: lineColor)
                }
            }
            ruffled(7, R: 13.5, half: 0.56, rot: 0.1, base: fade(rgb(0.82, 0.22, 0.48)), edge: fade(rgb(0.98, 0.6, 0.76)), line: 1)
            ruffled(6, R: 10.5, half: 0.62, rot: 0.55, base: fade(rgb(0.86, 0.28, 0.54)), edge: fade(rgb(1, 0.7, 0.84)), line: 0.8, lineColor: crease)
            ruffled(5, R: 7.4, half: 0.7, rot: 1.0, base: fade(rgb(0.9, 0.38, 0.6)), edge: fade(rgb(1, 0.82, 0.9)), line: 0.7, lineColor: crease)
            for (r, n) in [(CGFloat(3.2), 13), (2, 8)] {   // 금빛 수술
                for i in 0..<n {
                    let a = CGFloat(i) / CGFloat(n) * 2 * .pi + r
                    dot(ctx, CGPoint(x: cos(a) * r, y: sin(a) * r), 0.85, fade(rgb(1, 0.82, 0.24)), line: false)
                }
            }
            dot(ctx, o, 1.4, fade(rgb(0.96, 0.62, 0.7)), line: false)   // 가운데 암술
        case .carnation:
            // 카네이션: 가늘고 긴 초록 꽃받침 통 위로, 끝이 톱니처럼 잘게 갈라진 주름 꽃잎이 겹겹이 소복하게 솟는다
            let calyx = CGMutablePath()
            calyx.move(to: CGPoint(x: -2.6, y: -12))
            calyx.addLine(to: CGPoint(x: -3.6, y: -2)); calyx.addLine(to: CGPoint(x: -2.4, y: -0.2)); calyx.addLine(to: CGPoint(x: -1.2, y: -2))
            calyx.addLine(to: CGPoint(x: 0, y: -0.2)); calyx.addLine(to: CGPoint(x: 1.2, y: -2)); calyx.addLine(to: CGPoint(x: 2.4, y: -0.2))
            calyx.addLine(to: CGPoint(x: 3.6, y: -2)); calyx.addLine(to: CGPoint(x: 2.6, y: -12)); calyx.closeSubpath()
            ctx.saveGState(); ctx.addPath(calyx); ctx.clip()   // 꽃받침 통: 가운데가 밝아 둥글게 보인다
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [fade(rgb(0.36, 0.56, 0.34)).cgColor, fade(rgb(0.56, 0.76, 0.5)).cgColor, fade(rgb(0.36, 0.56, 0.34)).cgColor] as CFArray, locations: [0, 0.45, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: -3.6, y: 0), end: CGPoint(x: 3.6, y: 0), options: [])
            }
            ctx.restoreGState()
            ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(calyx); ctx.strokePath()
            ctx.setStrokeColor(rgb(0.36, 0.54, 0.34).cgColor); fine(ctx, 0.6)
            for x in [CGFloat(-1.2), 1.2] { ctx.move(to: CGPoint(x: x * 0.8, y: -11)); ctx.addLine(to: CGPoint(x: x, y: -3)); ctx.strokePath() }
            for side in [CGFloat(-1), 1] {   // 밑동의 작은 턱잎
                let br = CGMutablePath()
                br.move(to: CGPoint(x: side * 2.4, y: -11)); br.addQuadCurve(to: CGPoint(x: side * 5.4, y: -9), control: CGPoint(x: side * 4.4, y: -11.6))
                br.addQuadCurve(to: CGPoint(x: side * 2.6, y: -9.4), control: CGPoint(x: side * 4, y: -9.2))
                fillStroke(ctx, br, fade(rgb(0.46, 0.66, 0.42)), width: 0.8)
            }
            // 꽃잎: 끝이 잘게 갈라진 부채꼴 꽃잎들이 꽃받침 끝에서 겹겹이 펼쳐져 둥근 송이가 된다
            func fringed(_ a: CGFloat, spread: CGFloat, r: CGFloat, base: CGPoint, color: NSColor) {
                let p = CGMutablePath()
                p.move(to: base)
                let n = 9
                for t in 0...n {
                    let aa = a - spread / 2 + spread * CGFloat(t) / CGFloat(n)
                    let rr = r * (t % 2 == 0 ? 1 : 0.86)
                    p.addLine(to: CGPoint(x: base.x + cos(aa) * rr, y: base.y + sin(aa) * rr))
                }
                p.closeSubpath()
                let deep = color.blended(withFraction: 0.25, of: .black) ?? color, tip = color.blended(withFraction: 0.35, of: .white) ?? color
                fillRadial(ctx, p, colors: [fade(deep), fade(color), fade(tip)], stops: [0, 0.55, 1], center: base, radius: r, line: 0.7)   // 밑동 짙고 톱니 끝은 밝게
            }
            let back = rgb(0.84, 0.16, 0.3), midC = rgb(0.92, 0.27, 0.4), front = rgb(0.97, 0.4, 0.52)
            for k in 0..<6 { fringed(0.35 + CGFloat(k) / 5 * (.pi - 0.7), spread: 0.72, r: 12, base: CGPoint(x: 0, y: -1.5), color: back) }
            for k in 0..<5 { fringed(0.6 + CGFloat(k) / 4 * (.pi - 1.2), spread: 0.75, r: 10, base: CGPoint(x: 0, y: 0.5), color: midC) }
            for k in 0..<3 { fringed(.pi / 2 - 0.6 + CGFloat(k) * 0.6, spread: 0.8, r: 7.5, base: CGPoint(x: 0, y: 2.5), color: front) }
        case .edelweiss:
            // 에델바이스: 솜털 덮인 두툼한 별 모양 포엽 (가운데는 눈처럼 희고 끝은 회녹빛), 가운데 크림빛 꽃머리가 송이송이.
            // 아래로 보송한 회녹 잎 둘. 눈 오면 솜털이 반짝인다
            let felt = fade(rgb(0.99, 0.99, 0.97)), sage = fade(rgb(0.72, 0.8, 0.68)), edge = fade(rgb(0.5, 0.58, 0.48))
            for dir in [CGFloat(-1), 1] {   // 보송한 잎
                ctx.saveGState(); ctx.translateBy(x: 0, y: -12); ctx.rotate(by: dir > 0 ? -0.35 : .pi + 0.35)
                let lf = CGMutablePath()
                lf.move(to: .zero)
                lf.addQuadCurve(to: CGPoint(x: 12, y: 0), control: CGPoint(x: 6, y: 3.4))
                lf.addQuadCurve(to: .zero, control: CGPoint(x: 6, y: -3.4))
                ctx.setFillColor(sage.cgColor); ctx.addPath(lf); ctx.fillPath()
                ctx.setStrokeColor(edge.cgColor); ctx.setLineWidth(0.9); ctx.addPath(lf); ctx.strokePath()
                ctx.restoreGState()
            }
            let lens: [CGFloat] = [17, 13.5, 16, 12.5, 17.5, 13, 15.5, 12, 14.5]
            for (i, L) in lens.enumerated() {
                let a = CGFloat(i) / CGFloat(lens.count) * 2 * .pi + spin + .pi / 2
                ctx.saveGState(); ctx.rotate(by: a)
                let w: CGFloat = 3.6 + L * 0.07
                let bract = CGMutablePath()
                bract.move(to: CGPoint(x: 2, y: 0))
                bract.addCurve(to: CGPoint(x: L, y: 0), control1: CGPoint(x: L * 0.3, y: w * 1.3), control2: CGPoint(x: L * 0.75, y: w * 0.9))
                bract.addCurve(to: CGPoint(x: 2, y: 0), control1: CGPoint(x: L * 0.75, y: -w * 0.9), control2: CGPoint(x: L * 0.3, y: -w * 1.3))
                ctx.saveGState(); ctx.addPath(bract); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [felt.cgColor, felt.cgColor, sage.cgColor] as CFArray, locations: [0, 0.5, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 2, y: 0), end: CGPoint(x: L, y: 0), options: [])
                }
                ctx.setFillColor(NSColor(white: 0.86, alpha: 0.6).cgColor)   // 솜털 결 (옅은 그늘 점)
                for j in 0..<6 { ctx.fillEllipse(in: CGRect(x: 3.6 + CGFloat(j) * L * 0.13, y: (j % 2 == 0 ? 0.7 : -1.7), width: 1, height: 1)) }
                ctx.restoreGState()
                ctx.setStrokeColor(edge.cgColor); ctx.setLineWidth(1); ctx.addPath(bract); ctx.strokePath()
                ctx.restoreGState()
            }
            let heads: [(CGFloat, CGFloat)] = [(0, 0), (-3.4, 2.1), (3.4, 1.9), (-2.3, -3), (2.6, -2.8), (0, 3.8), (-4, -0.6), (4, -0.8)]
            for (x, y) in heads {   // 작은 꽃머리: 크림빛 단추에 오톨도톨한 점
                dot(ctx, CGPoint(x: x, y: y), 2.3, fade(rgb(0.96, 0.88, 0.52)))
                dot(ctx, CGPoint(x: x - 0.7, y: y + 0.5), 0.5, fade(rgb(0.72, 0.58, 0.24)), line: false)
                dot(ctx, CGPoint(x: x + 0.7, y: y - 0.4), 0.5, fade(rgb(0.72, 0.58, 0.24)), line: false)
            }
            if sc.sky == .snow || sc.snowCover {
                for i in 0..<4 {   // 포엽 끝 솜털이 차례로 반짝
                    let k = sin(time * 1.4 + CGFloat(i) * 1.6)
                    let a = CGFloat(i * 2) / CGFloat(lens.count) * 2 * .pi + spin + .pi / 2
                    if k > 0.3 { sparkle(ctx, at: CGPoint(x: cos(a) * 15, y: sin(a) * 15), r: 3 * (k - 0.3) / 0.7, color: rgb(0.85, 0.94, 1)) }
                }
            }
        case .ghost:
            // 유령꽃(수정난풀): 밀랍처럼 희고 반투명한 꽃대가 지팡이처럼 휘고, 끝에 종 꽃이 고개를 숙인다.
            // 꽃대엔 뾰족한 비늘잎, 종 안쪽은 푸르스름하게 어둡다. 뒤로 작은 꽃대가 하나 더 있고, 희미하게 빛이 일렁인다
            let flicker = 0.78 + 0.14 * sin(time * 1.7)
            glow(ctx, at: CGPoint(x: 6, y: 6), radius: 26, color: rgb(0.85, 0.92, 1), alpha: 0.4 * flicker)
            let wax = rgb(0.97, 0.98, 1), shade = rgb(0.8, 0.85, 0.94), rim = rgb(0.6, 0.66, 0.8)
            func ghostStem(from a: CGPoint, ctl: CGPoint, to b: CGPoint, bellScale k: CGFloat, tilt: CGFloat) {
                let stalk = CGMutablePath()
                stalk.move(to: a); stalk.addQuadCurve(to: b, control: ctl)
                ctx.setStrokeColor(rim.cgColor); ctx.setLineWidth(4 * k); ctx.addPath(stalk); ctx.strokePath()
                ctx.setStrokeColor(wax.cgColor); ctx.setLineWidth(2.6 * k); ctx.addPath(stalk); ctx.strokePath()
                ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(0.8 * k); ctx.addPath(stalk); ctx.strokePath()   // 밀랍 윤기
                for t in [CGFloat(0.2), 0.42] {   // 작은 비늘잎 (꽃대 아래쪽에 바짝 붙는다)
                    let u = 1 - t
                    let p = CGPoint(x: u * u * a.x + 2 * u * t * ctl.x + t * t * b.x, y: u * u * a.y + 2 * u * t * ctl.y + t * t * b.y)
                    let scale = CGMutablePath()
                    scale.move(to: p)
                    scale.addQuadCurve(to: CGPoint(x: p.x - 1.8 * k, y: p.y + 2.6 * k), control: CGPoint(x: p.x - 1.9 * k, y: p.y + 0.6 * k))
                    scale.addQuadCurve(to: CGPoint(x: p.x + 0.2 * k, y: p.y + 1.2 * k), control: CGPoint(x: p.x - 0.4 * k, y: p.y + 2.4 * k))
                    ctx.setFillColor(wax.cgColor); ctx.addPath(scale); ctx.fillPath()
                    ctx.setStrokeColor(rim.cgColor); fine(ctx, 0.7); ctx.addPath(scale); ctx.strokePath()
                }
                ctx.saveGState(); ctx.translateBy(x: b.x, y: b.y); ctx.rotate(by: tilt + spin); ctx.scaleBy(x: k, y: k)
                let bell = CGMutablePath()
                bell.move(to: CGPoint(x: 0, y: 0.5))
                bell.addCurve(to: CGPoint(x: -5.4, y: -11), control1: CGPoint(x: -4.4, y: 0.5), control2: CGPoint(x: -6, y: -6))
                bell.addQuadCurve(to: CGPoint(x: -2.2, y: -12.4), control: CGPoint(x: -4, y: -13))   // 다섯 갈래 끝
                bell.addQuadCurve(to: CGPoint(x: 2.2, y: -12.4), control: CGPoint(x: 0, y: -13.6))
                bell.addQuadCurve(to: CGPoint(x: 5.4, y: -11), control: CGPoint(x: 4, y: -13))
                bell.addCurve(to: CGPoint(x: 0, y: 0.5), control1: CGPoint(x: 6, y: -6), control2: CGPoint(x: 4.4, y: 0.5))
                ctx.saveGState(); ctx.addPath(bell); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [wax.cgColor, wax.cgColor, shade.cgColor] as CFArray, locations: [0, 0.5, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0.5), end: CGPoint(x: 0, y: -12.5), options: [])
                }
                ctx.setStrokeColor(shade.cgColor); fine(ctx, 0.6)   // 꽃잎 결
                for x in [CGFloat(-2.6), 0, 2.6] { ctx.move(to: CGPoint(x: x * 0.3, y: -1.5)); ctx.addLine(to: CGPoint(x: x, y: -11.5)); ctx.strokePath() }
                ctx.setFillColor(NSColor.white.cgColor); ctx.fillEllipse(in: CGRect(x: -3.6, y: -7, width: 1.5, height: 4.4))   // 윤기
                ctx.restoreGState()
                ctx.setStrokeColor(rim.cgColor); ctx.setLineWidth(1); ctx.addPath(bell); ctx.strokePath()
                ctx.setFillColor(rgb(0.42, 0.46, 0.6).withAlphaComponent(0.85).cgColor)   // 종 안쪽 그늘과 암술
                ctx.fillEllipse(in: CGRect(x: -2.6, y: -13.4, width: 5.2, height: 1.6))
                ctx.restoreGState()
            }
            // 두 꽃대는 한 밑동에서 함께 솟는다 (화분에선 줄기 끝에, 도감에선 낙엽 덮인 흙더미에 뿌리내린다)
            let root = CGPoint(x: -1, y: -15)
            ctx.saveGState(); ctx.setAlpha(flicker * 0.85)
            ghostStem(from: CGPoint(x: root.x - 1, y: root.y), ctl: CGPoint(x: -4, y: 6), to: CGPoint(x: -10, y: 5), bellScale: 0.7, tilt: 0.55)
            ctx.restoreGState()
            ctx.saveGState(); ctx.setAlpha(0.55 + 0.45 * flicker)
            ghostStem(from: root, ctl: CGPoint(x: -1, y: 20), to: CGPoint(x: 9, y: 15), bellScale: 1, tilt: -0.45)
            ctx.restoreGState()
            if drawingIcon {   // 숲 바닥: 이끼 낀 흙더미에 낙엽 몇 장
                let mound = CGMutablePath()
                mound.move(to: CGPoint(x: root.x - 13, y: root.y - 3))
                mound.addQuadCurve(to: CGPoint(x: root.x + 13, y: root.y - 3), control: CGPoint(x: root.x, y: root.y + 7))
                mound.closeSubpath()
                fillStroke(ctx, mound, rgb(0.42, 0.32, 0.24), width: 1)
                ctx.setFillColor(rgb(0.4, 0.58, 0.32).cgColor)   // 이끼
                for (x, y, r) in [(-8.0, -1.2, 2.2), (-3.5, 0.6, 2.6), (3.0, 0.4, 2.4), (8.5, -1.4, 2)] {
                    ctx.fillEllipse(in: CGRect(x: root.x + x - r, y: root.y + y - r * 0.6, width: r * 2, height: r * 1.2))
                }
                for (x, y, a, c) in [(-6.0, -1.5, 0.4, rgb(0.82, 0.52, 0.22)), (6.0, -1.8, -0.5, rgb(0.72, 0.4, 0.2))] {   // 낙엽
                    ctx.saveGState(); ctx.translateBy(x: root.x + x, y: root.y + y); ctx.rotate(by: a)
                    fillStroke(ctx, CGPath(ellipseIn: CGRect(x: -3.4, y: -1.4, width: 6.8, height: 2.8), transform: nil), c, width: 0.7)
                    ctx.restoreGState()
                }
            }
        case .trumpetCreeper:
            // 능소화: 꽃대 끝에서 덩굴이 오른쪽으로 휘어 늘어지고, 주황 나팔꽃 네 송이가 고개 숙여 줄줄이 달린다.
            // 능소화는 시들기 전에 꽃이 통째로 떨어진다: 14초마다 맨 끝 송이가 툭 떨어졌다가 다시 핀다
            // 덩굴: 위로 올라가다 오른쪽으로 둥글게 휘어 아래로 늘어진다
            let p0 = CGPoint(x: 0, y: -6), c1 = CGPoint(x: 1, y: 22), c2 = CGPoint(x: 24, y: 24), p3 = CGPoint(x: 28, y: 2)
            func onVine(_ t: CGFloat) -> CGPoint {
                let u = 1 - t
                return CGPoint(x: u * u * u * p0.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p3.x,
                               y: u * u * u * p0.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p3.y)
            }
            let vine = CGMutablePath()
            vine.move(to: p0); vine.addCurve(to: p3, control1: c1, control2: c2)
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(2.8)); ctx.addPath(vine); ctx.strokePath()
            ctx.setStrokeColor(fade(rgb(0.6, 0.52, 0.32)).cgColor); ctx.setLineWidth(1.4); ctx.addPath(vine); ctx.strokePath()
            // 덩굴 잎: 작은 잎이 마주 난다
            for (k, t) in [CGFloat(0.25), 0.58].enumerated() {
                let at = onVine(t)
                drawLeaf(ctx, at: at, angle: 1.9 + CGFloat(k) * 0.2 + spin, length: 7, color: fade(Config.leafColor))
                drawLeaf(ctx, at: at, angle: 0.5 - CGFloat(k) * 0.3 + spin, length: 6.5, color: fade(Config.leafColor))
            }
            let orange = fade(rgb(0.98, 0.52, 0.2)), deep = fade(rgb(0.86, 0.3, 0.12)), throat = fade(rgb(1, 0.8, 0.36))
            func trumpet(at: CGPoint, angle: CGFloat, s: CGFloat) {
                ctx.saveGState()
                ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: angle); ctx.scaleBy(x: s, y: s)
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1))
                ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: 0, y: -2.5)); ctx.strokePath()   // 꽃자루
                ctx.translateBy(x: 0, y: -2.5)
                // 꽃통: 아래로 갈수록 벌어진다 (위는 짙은 주홍)
                let tube = CGMutablePath()
                tube.move(to: CGPoint(x: -1.3, y: 0)); tube.addLine(to: CGPoint(x: 1.3, y: 0))
                tube.addQuadCurve(to: CGPoint(x: 3.2, y: -8), control: CGPoint(x: 1.5, y: -5))
                tube.addLine(to: CGPoint(x: -3.2, y: -8))
                tube.addQuadCurve(to: CGPoint(x: -1.3, y: 0), control: CGPoint(x: -1.5, y: -5))
                tube.closeSubpath()
                ctx.saveGState(); ctx.addPath(tube); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [deep.cgColor, orange.cgColor] as CFArray, locations: [0, 1]) {
                    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: -8), options: [])
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1)); ctx.addPath(tube); ctx.strokePath()
                // 입: 둥근 꽃잎 다섯 갈래가 벌어진 나팔 (조금 아래에서 올려다본 모습)
                ctx.translateBy(x: 0, y: -9.6); ctx.scaleBy(x: 1, y: 0.66)
                let mouth = CGMutablePath()
                for k in 0..<5 {
                    let a = CGFloat(k) / 5 * 2 * .pi + .pi / 2
                    mouth.addEllipse(in: CGRect(x: cos(a) * 2.9 - 3, y: sin(a) * 2.9 - 3, width: 6, height: 6))
                }
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(2)); ctx.addPath(mouth); ctx.strokePath()
                ctx.setFillColor(orange.cgColor); ctx.addPath(mouth); ctx.fillPath()
                ctx.setFillColor(throat.cgColor); ctx.fillEllipse(in: CGRect(x: -2.3, y: -2.3, width: 4.6, height: 4.6))
                ctx.setStrokeColor(deep.cgColor); fine(ctx, 0.7)   // 목에 붉은 줄
                for k in 0..<5 {
                    let a = CGFloat(k) / 5 * 2 * .pi + .pi / 2
                    ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: cos(a) * 3.4, y: sin(a) * 3.4)); ctx.strokePath()
                }
                ctx.restoreGState()
            }
            let phase = time.truncatingRemainder(dividingBy: 14)
            for (i, t) in [CGFloat(0.36), 0.58, 0.8, 1].enumerated() {
                var at = onVine(t)
                var angle = sin(time * 1.2 + CGFloat(i)) * 0.1 + CGFloat(i) * 0.08
                var s: CGFloat = 0.9 + CGFloat(i) * 0.05, alpha: CGFloat = 1
                if i == 3 {
                    if phase >= 10, phase < 11.2 {             // 툭 떨어진다
                        drawnMotion = true
                        let k = (phase - 10) / 1.2
                        at.y -= k * k * 34; at.x += k * 3; angle += k * 1.3
                        alpha = 1 - max(0, (k - 0.55) / 0.45)
                    } else if phase >= 11.2 {                  // 그 자리에 새 꽃이 핀다
                        s *= 0.25 + 0.75 * min(1, (phase - 11.2) / 2.8)
                    }
                }
                ctx.saveGState(); ctx.setAlpha(alpha)
                trumpet(at: at, angle: angle, s: s)
                ctx.restoreGState()
            }
            dot(ctx, onVine(0.9), 1.5, fade(rgb(0.9, 0.6, 0.3)))   // 덩굴 아래쪽 꽃봉오리
        case .bleedingHeart:
            // 금낭화: 휘어진 꽃대에 주머니 꽃이 줄줄이 매달린다. 바깥 꽃잎은 끝이 뒤로 말리고, 아래로 하얀 속꽃잎이 이슬처럼 나온다
            let p0 = CGPoint(x: -6, y: -6), p1 = CGPoint(x: 4, y: 26), p2 = CGPoint(x: 30, y: 10)
            let arch = CGMutablePath()
            arch.move(to: p0); arch.addQuadCurve(to: p2, control: p1)
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(2.4)); ctx.addPath(arch); ctx.strokePath()
            ctx.setStrokeColor(rgb(0.62, 0.5, 0.46).cgColor); ctx.setLineWidth(1.2); ctx.addPath(arch); ctx.strokePath()
            let pink = fade(rgb(0.95, 0.36, 0.58)), deep = fade(rgb(0.82, 0.2, 0.44)), light = fade(rgb(1, 0.62, 0.76))
            for (i, t) in [CGFloat(0.3), 0.5, 0.68, 0.84].enumerated() {
                let u = 1 - t
                let at = CGPoint(x: u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x, y: u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y)
                let s = 1.1 - CGFloat(i) * 0.15
                let swing = sin(time * 1.5 + CGFloat(i) * 0.9) * 0.08
                ctx.saveGState()
                ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: swing)
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(0.9))
                ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: 0, y: -3 * s)); ctx.strokePath()   // 꽃자루
                ctx.translateBy(x: 0, y: -3 * s); ctx.scaleBy(x: s, y: s)
                // 주머니: 위가 두 갈래로 볼록하고 아래로 모인다
                let sac = CGMutablePath()
                sac.move(to: CGPoint(x: 0, y: -1))
                sac.addCurve(to: CGPoint(x: 0, y: -11), control1: CGPoint(x: 7.5, y: 3), control2: CGPoint(x: 6, y: -7))
                sac.addCurve(to: CGPoint(x: 0, y: -1), control1: CGPoint(x: -6, y: -7), control2: CGPoint(x: -7.5, y: 3))
                ctx.saveGState(); ctx.addPath(sac); ctx.clip()
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [light.cgColor, pink.cgColor, deep.cgColor] as CFArray, locations: [0, 0.45, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: -3, y: 1), end: CGPoint(x: 2, y: -11), options: [])
                }
                ctx.restoreGState()
                ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(ow(1.1)); ctx.addPath(sac); ctx.strokePath()
                ctx.setStrokeColor(deep.withAlphaComponent(0.7).cgColor); fine(ctx, 0.7)   // 가운데 접힌 금
                ctx.move(to: CGPoint(x: 0, y: -1.5)); ctx.addLine(to: CGPoint(x: 0, y: -8)); ctx.strokePath()
                // 뒤로 말린 바깥 꽃잎 끝
                for side in [CGFloat(-1), 1] {
                    let curl = CGMutablePath()
                    curl.move(to: CGPoint(x: side * 4.6, y: -7.2))
                    curl.addQuadCurve(to: CGPoint(x: side * 7.2, y: -5.6), control: CGPoint(x: side * 6.8, y: -8.6))
                    curl.addQuadCurve(to: CGPoint(x: side * 5.2, y: -5.2), control: CGPoint(x: side * 6.2, y: -5))
                    fillStroke(ctx, curl, pink, width: 0.8)
                }
                // 하얀 속꽃잎 (이슬 모양)
                let drop = CGMutablePath()
                drop.move(to: CGPoint(x: 0, y: -9.5))
                drop.addQuadCurve(to: CGPoint(x: 0, y: -15.5), control: CGPoint(x: 3.4, y: -13.5))
                drop.addQuadCurve(to: CGPoint(x: 0, y: -9.5), control: CGPoint(x: -3.4, y: -13.5))
                fillStroke(ctx, drop, fade(rgb(0.99, 0.97, 0.98)), width: 0.8)
                dot(ctx, CGPoint(x: 0, y: -15), 0.8, deep, line: false)
                ctx.restoreGState()
            }
            dot(ctx, p2, 1.3, fade(rgb(0.6, 0.78, 0.45)))   // 꽃대 끝 봉오리
        case .bud:
            // 히든 꽃봉오리: 진화를 기다리던 반짝이는 봉오리 그대로
            drawBud(ctx, at: o)
        case .poinsettia:
            // 붉은 잎이 별처럼 두 겹, 가운데 작은 노란 꽃. 저녁·밤엔 금빛이 반짝인다
            // 붉은 포엽 아래로 짙은 초록 잎이 몇 장 비친다
            for deg in [CGFloat(-60), -120, 200] {
                ctx.saveGState(); ctx.rotate(by: deg * .pi / 180)
                let lf = CGMutablePath()
                lf.move(to: CGPoint(x: 4, y: 0)); lf.addQuadCurve(to: CGPoint(x: 17, y: 0), control: CGPoint(x: 10, y: 5.6)); lf.addQuadCurve(to: CGPoint(x: 4, y: 0), control: CGPoint(x: 10, y: -5.6))
                fillRadial(ctx, lf, colors: [fade(rgb(0.16, 0.4, 0.2)), fade(rgb(0.3, 0.56, 0.28))], stops: [0.2, 1], radius: 17, line: 1)
                ctx.restoreGState()
            }
            func bract(_ a: CGFloat, len L: CGFloat, w W: CGFloat, base: NSColor, tip: NSColor) {
                ctx.saveGState(); ctx.rotate(by: a)
                let pt = CGMutablePath()
                pt.move(to: CGPoint(x: 1, y: 0))
                pt.addQuadCurve(to: CGPoint(x: L, y: 0), control: CGPoint(x: L * 0.45, y: W))
                pt.addQuadCurve(to: CGPoint(x: 1, y: 0), control: CGPoint(x: L * 0.45, y: -W))
                fillRadial(ctx, pt, colors: [base, tip], stops: [0.15, 1], radius: L, line: 1.2)
                ctx.setStrokeColor(rgb(0.6, 0.04, 0.1).withAlphaComponent(0.45).cgColor); fine(ctx, 0.6)   // 잎맥
                ctx.move(to: CGPoint(x: 2, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.85, y: 0)); ctx.strokePath()
                for k in 1...2 {
                    let x = L * CGFloat(k) * 0.28
                    for sd in [CGFloat(1), -1] { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x + 2.6, y: sd * W * 0.32)); ctx.strokePath() }
                }
                ctx.restoreGState()
            }
            for i in 0..<6 { bract(.pi / 2 + CGFloat(i) / 6 * 2 * .pi + spin, len: 14, w: 8, base: fade(rgb(0.68, 0.06, 0.12)), tip: fade(rgb(0.9, 0.14, 0.18))) }
            for i in 0..<6 { bract(.pi / 2 + .pi / 6 + CGFloat(i) / 6 * 2 * .pi + spin, len: 9.5, w: 6.5, base: fade(rgb(0.8, 0.12, 0.16)), tip: fade(rgb(0.98, 0.32, 0.32))) }
            for (x, y) in [(0.0, 0.0), (-2.2, 1.4), (2.2, 1.2), (0.0, -2.3), (-1.2, 2.8), (1.6, -1.6)] {   // 가운데 작은 꽃: 초록 단지에 노란 꿀샘, 붉은 수술
                dot(ctx, CGPoint(x: x, y: y), 1.3, fade(rgb(0.56, 0.7, 0.24)))
                dot(ctx, CGPoint(x: x + 0.4, y: y + 0.4), 0.55, fade(rgb(1, 0.86, 0.24)), line: false)
            }
            dot(ctx, CGPoint(x: -0.6, y: 0.2), 0.45, fade(rgb(0.86, 0.12, 0.16)), line: false)
            if sc.part == .evening || sc.part == .night {
                for i in 0..<3 {
                    let a = CGFloat(i) * 2.1 + 0.6
                    sparkle(ctx, at: CGPoint(x: cos(a) * 17, y: sin(a) * 15), r: 1.6 + 1.4 * max(0, sin(time * 2.2 + CGFloat(i) * 1.7)), color: rgb(1, 0.88, 0.45))
                }
            }
        case .ivy:
            // 마지막 잎새: 창밖 벽돌담을 타고 오른 앙상한 담쟁이 덩굴에 잎이 딱 한 장 남아 있다.
            // 잎은 가운데가 짙은 초록, 톱니 가장자리가 누렇게 바랬다. 다른 잎은 가끔 떨어져 내리지만 이 잎은 비바람에 흔들려도 버틴다
            // 벽돌담 (가장자리로 갈수록 옅어져 창밖 풍경처럼)
            let brickA = fade(rgb(0.7, 0.34, 0.24)), brickB = fade(rgb(0.78, 0.44, 0.3))
            let rowH: CGFloat = 6.4, brickW: CGFloat = 12.8
            for row in 0..<4 {   // 식물 잎을 가리지 않게 꽃대 끝 위로만
                let y = -2 + CGFloat(row) * rowH
                let shift: CGFloat = row % 2 == 0 ? 0 : brickW / 2
                for col in -2...2 {
                    let x = CGFloat(col) * brickW - shift
                    let mid = CGPoint(x: x + brickW / 2, y: y + rowH / 2)
                    let d = hypot(mid.x, (mid.y - 11) * 1.3)
                    let a = max(0, min(1, (23 - d) / 6))
                    guard a > 0 else { continue }
                    let color = (row * 7 + col * 3) % 3 == 0 ? brickB : brickA
                    ctx.setFillColor(color.withAlphaComponent(a * 0.7).cgColor)   // 잎이 돋보이게 벽은 조금 옅게
                    ctx.addPath(CGPath(roundedRect: CGRect(x: x + 0.6, y: y + 0.6, width: brickW - 1.2, height: rowH - 1.2), cornerWidth: 1, cornerHeight: 1, transform: nil))
                    ctx.fillPath()
                }
            }
            // 잎이 다 떨어진 덩굴: 구불구불 벽을 타고 오른다. 잎 떨어진 자리마다 마디, 끝에는 덩굴손
            let bark = fade(rgb(0.42, 0.28, 0.2))
            let vine = CGMutablePath()
            vine.move(to: CGPoint(x: 0, y: -7))
            vine.addCurve(to: CGPoint(x: -6, y: 8), control1: CGPoint(x: -7, y: -2), control2: CGPoint(x: -2, y: 3))
            vine.addCurve(to: CGPoint(x: -7, y: 22), control1: CGPoint(x: -10, y: 13), control2: CGPoint(x: -3, y: 17))
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(3.2)); ctx.addPath(vine); ctx.strokePath()
            ctx.setStrokeColor(bark.cgColor); ctx.setLineWidth(1.8); ctx.addPath(vine); ctx.strokePath()
            ctx.setStrokeColor(bark.cgColor); ctx.setLineWidth(1.1)
            for (from, to) in [(CGPoint(x: -3.4, y: 1.5), CGPoint(x: -8.6, y: 0.6)), (CGPoint(x: -4.2, y: 5), CGPoint(x: -0.4, y: 7.4)),
                               (CGPoint(x: -7.6, y: 12), CGPoint(x: -12.4, y: 13.6)), (CGPoint(x: -5.8, y: 18), CGPoint(x: -1.6, y: 20.4))] {
                ctx.move(to: from); ctx.addLine(to: to); ctx.strokePath()
                dot(ctx, to, 0.7, bark, line: false)   // 벽에 붙은 흡착 마디
            }
            let curl = CGMutablePath()   // 덩굴손
            curl.move(to: CGPoint(x: -7, y: 22))
            curl.addCurve(to: CGPoint(x: -10.6, y: 24.4), control1: CGPoint(x: -8, y: 25.4), control2: CGPoint(x: -11.4, y: 26))
            curl.addCurve(to: CGPoint(x: -9.2, y: 23.4), control1: CGPoint(x: -10, y: 23.2), control2: CGPoint(x: -9.2, y: 23.4))
            ctx.setLineWidth(0.9); ctx.addPath(curl); ctx.strokePath()
            // 다른 잎은 이따금 떨어져 내린다
            let ph = (time / 8.5).truncatingRemainder(dividingBy: 1)
            if ph < 0.72 {
                drawnMotion = true   // 떨어지는 잎이 뱅글 돌며 초당 15pt 넘게 움직인다
                let t = ph / 0.72
                let at = CGPoint(x: -4 + t * 10 + sin(t * 9) * 4, y: 24 - t * 40)
                ctx.saveGState()
                ctx.translateBy(x: at.x, y: at.y); ctx.rotate(by: t * 7)
                ctx.setFillColor(rgb(0.78, 0.55, 0.25).withAlphaComponent((1 - t) * 0.85).cgColor)
                ctx.fillEllipse(in: CGRect(x: -2.4, y: -1.4, width: 4.8, height: 2.8))
                ctx.restoreGState()
            }
            // 마지막 잎새: 짧은 잎자루에 매달려 흔들린다 (비·눈 오는 날엔 세차게, 그래도 떨어지지 않는다)
            let stormy = sc.sky == .rain || sc.sky == .snow
            if stormy { drawnMotion = true }   // 세차게 흔들리는 잎 끝이 초당 30pt 넘게 움직인다
            let sway = stormy ? sin(time * 4.2) * 0.2 + sin(time * 9.7) * 0.06 : sin(time * 1.2) * 0.08
            let node = CGPoint(x: -7.2, y: 13.5), hang = CGPoint(x: 2.6, y: 15.2)
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1.3))
            ctx.move(to: node); ctx.addQuadCurve(to: hang, control: CGPoint(x: -2, y: 18.6)); ctx.strokePath()
            ctx.saveGState()
            ctx.translateBy(x: hang.x, y: hang.y); ctx.rotate(by: 0.18 + sway); ctx.scaleBy(x: 1.25, y: 1.25)   // 마지막 잎새가 주인공: 크게
            // 세 갈래 잎 (아래로 늘어지고, 밑동은 오목, 가장자리는 톱니)
            let leaf = CGMutablePath()
            leaf.move(to: .zero)
            let n = 44
            for k in 0...n {
                let th = (-102 + 204 * CGFloat(k) / CGFloat(n)) * .pi / 180
                let c3 = cos(1.5 * th)
                var r = 12 * (0.58 + 0.42 * c3 * c3)
                r *= k % 2 == 0 ? 1.05 : 0.95   // 톱니
                leaf.addLine(to: CGPoint(x: sin(th) * r, y: -cos(th) * r))
            }
            leaf.closeSubpath()
            let heart = fade(rgb(0.16, 0.42, 0.18)), green = fade(rgb(0.34, 0.6, 0.26)), sere = fade(rgb(0.94, 0.68, 0.22))
            ctx.saveGState(); ctx.addPath(leaf); ctx.clip()
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [heart.cgColor, green.cgColor, sere.cgColor] as CFArray, locations: [0, 0.5, 0.95]) {
                ctx.drawRadialGradient(g, startCenter: CGPoint(x: 0, y: -1), startRadius: 0, endCenter: CGPoint(x: 0, y: -1), endRadius: 12.5, options: [])
            }
            ctx.restoreGState()
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(ow(1.2)); ctx.addPath(leaf); ctx.strokePath()
            ctx.setStrokeColor(rgb(0.86, 0.9, 0.6).withAlphaComponent(0.8).cgColor); fine(ctx, 0.7)   // 잎맥
            for deg in [CGFloat(-60), 0, 60] {
                let a = deg * .pi / 180
                ctx.move(to: CGPoint(x: 0, y: -0.5)); ctx.addLine(to: CGPoint(x: sin(a) * 9.6, y: -cos(a) * 9.6)); ctx.strokePath()
            }
            ctx.restoreGState()
            if sin(time * 0.7) > 0.8 {   // 오래 버틴 잎이 가끔 반짝인다
                let k = (sin(time * 0.7) - 0.8) / 0.2
                sparkle(ctx, at: CGPoint(x: 14, y: 7), r: 4.5 * k, color: rgb(1, 0.95, 0.6))
            }
        case .golden:
            // 황금꽃: 금속처럼 빛이 도는 금빛 꽃잎 세 겹, 가운데 깎은 호박 보석. 꽃잎 끝이 차례로 반짝이고
            // 금가루가 천천히 흘러내린다 (시들어도 빛깔은 그대로)
            glow(ctx, at: o, radius: 30, color: rgb(1, 0.85, 0.35), alpha: 0.5 + 0.12 * sin(time * 1.8))
            for k in 0..<7 {   // 흘러내리는 금가루
                let ph = (time * 0.22 + CGFloat(k) * 0.143).truncatingRemainder(dividingBy: 1)
                let x = sin(CGFloat(k) * 2.3) * 11 + sin(time * 1.3 + CGFloat(k)) * 1.6
                dot(ctx, CGPoint(x: x, y: -6 - ph * 24), 0.9 - ph * 0.4, rgb(1, 0.82, 0.3).withAlphaComponent(1 - ph), line: false)
            }
            func goldPetal(_ rot: CGFloat, len L: CGFloat, w W: CGFloat, lift: CGFloat) {
                ctx.saveGState(); ctx.rotate(by: rot)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 1, y: 0))
                p.addCurve(to: CGPoint(x: L, y: 0), control1: CGPoint(x: L * 0.3, y: W), control2: CGPoint(x: L * 0.8, y: W * 0.7))
                p.addCurve(to: CGPoint(x: 1, y: 0), control1: CGPoint(x: L * 0.8, y: -W * 0.7), control2: CGPoint(x: L * 0.3, y: -W))
                ctx.saveGState(); ctx.addPath(p); ctx.clip()
                let dark = rgb(0.76 + lift, 0.5 + lift, 0.06), bright = rgb(1, 0.95, 0.62), mid = rgb(0.98, 0.74 + lift * 0.5, 0.16)
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [dark.cgColor, mid.cgColor, bright.cgColor, mid.cgColor, dark.cgColor] as CFArray, locations: [0, 0.3, 0.45, 0.7, 1]) {
                    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: W), end: CGPoint(x: 0, y: -W), options: [])
                }
                ctx.restoreGState()
                ctx.setStrokeColor(rgb(0.6, 0.38, 0.05).cgColor); ctx.setLineWidth(0.8); ctx.addPath(p); ctx.strokePath()
                ctx.setStrokeColor(rgb(1, 0.98, 0.8).withAlphaComponent(0.7).cgColor); fine(ctx, 0.5)   // 가운데 결
                ctx.move(to: CGPoint(x: 3, y: 0)); ctx.addLine(to: CGPoint(x: L * 0.75, y: 0)); ctx.strokePath()
                ctx.restoreGState()
            }
            for i in 0..<8 { goldPetal(.pi / 2 + CGFloat(i) / 8 * 2 * .pi + spin, len: 16.5, w: 4.6, lift: 0) }
            for i in 0..<8 { goldPetal(.pi / 2 + .pi / 8 + CGFloat(i) / 8 * 2 * .pi + spin, len: 12, w: 4.2, lift: 0.08) }
            for i in 0..<5 { goldPetal(.pi / 2 + CGFloat(i) / 5 * 2 * .pi - spin, len: 7.4, w: 3.8, lift: 0.16) }
            // 가운데 보석: 여섯 모로 깎은 호박빛, 면마다 빛이 갈린다
            let gem = CGMutablePath()
            for j in 0..<6 {
                let a = CGFloat(j) / 6 * 2 * .pi + .pi / 6
                let v = CGPoint(x: cos(a) * 3.8, y: sin(a) * 3.8)
                if j == 0 { gem.move(to: v) } else { gem.addLine(to: v) }
            }
            gem.closeSubpath()
            fillStroke(ctx, gem, rgb(1, 0.66, 0.12), width: 0.8)
            let facet = CGMutablePath()
            for j in 0..<6 {
                let a = CGFloat(j) / 6 * 2 * .pi + .pi / 6
                let v = CGPoint(x: cos(a) * 1.9, y: sin(a) * 1.9)
                if j == 0 { facet.move(to: v) } else { facet.addLine(to: v) }
            }
            facet.closeSubpath()
            ctx.setFillColor(rgb(1, 0.9, 0.55).cgColor); ctx.addPath(facet); ctx.fillPath()
            sparkle(ctx, at: CGPoint(x: -1, y: 1), r: 2.2, color: .white)
            // 꽃잎 끝이 차례로 반짝 (반짝이가 0.77초마다 크게 피었다 진다)
            drawnMotion = true
            let beat = time * 1.3
            let tip = Int(beat) % 8, k = beat - floor(beat)
            let ta = .pi / 2 + CGFloat(tip) / 8 * 2 * .pi + spin
            sparkle(ctx, at: CGPoint(x: cos(ta) * 15.5, y: sin(ta) * 15.5), r: 3.4 * sin(k * .pi), color: rgb(1, 0.98, 0.75))
        }
        ctx.restoreGState()
    }

    /// 도감에서 곧은 꽃대 없이 그리는 꽃: 덩굴·휘어진 꽃줄기·제 가지·잎이 있어 꽃대가 덧붙은 것처럼 보이는 꽃
    static let stemlessIcons: Set<Bloom> = [.trumpetCreeper, .bleedingHeart, .lilyOfValley, .ivy, .ghost, .forgetMeNot, .balsam, .forsythia, .lotus, .dandelion, .strawberry]
    static var bloomBoxCache: [Bloom: CGRect] = [:]
    /// 도감 아이콘을 그리는 중 (민들레·딸기는 홀씨 공·열매를 곁들여 그린다)
    var drawingIcon = false

    /// 꽃 그림이 실제로 차지하는 범위 (꽃 가운데 기준, 크기 1). 한 번 그려 보고 진하게 칠해진 픽셀만 잰다 (옅은 후광은 빼고)
    func bloomBox(_ b: Bloom, sc: Scene) -> CGRect? {
        if let box = Pet.bloomBoxCache[b] { return box }
        let px = 240, k: CGFloat = 2
        guard let probe = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: px * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = probe.data else { return nil }
        probe.translateBy(x: CGFloat(px) / 2, y: CGFloat(px) / 2); probe.scaleBy(x: k, y: k)
        probe.setLineCap(.round); probe.setLineJoin(.round)
        drawBloom(probe, b, at: .zero, scale: 1, sc: sc, wilt: 0)
        let bytes = data.bindMemory(to: UInt8.self, capacity: px * px * 4)
        var minX = px, maxX = -1, minY = px, maxY = -1
        for y in 0..<px { for x in 0..<px where bytes[(y * px + x) * 4 + 3] > 90 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX >= minX else { return nil }
        // 비트맵 메모리는 위쪽 줄부터라 y 를 뒤집는다
        let box = CGRect(x: (CGFloat(minX) - CGFloat(px) / 2) / k, y: (CGFloat(px) / 2 - CGFloat(maxY + 1)) / k,
                         width: CGFloat(maxX - minX + 1) / k, height: CGFloat(maxY - minY + 1) / k)
        Pet.bloomBoxCache[b] = box
        return box
    }

    /// 도감 칸에 넣을 꽃 그림 (화분에 피는 진화 그림 그대로, 짧은 꽃대와 함께)
    func bloomIcon(_ b: Bloom, size: CGFloat = 80) -> NSImage {
        let px = Int(size * 2)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let gc = NSGraphicsContext(bitmapImageRep: rep) else { return NSImage() }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        let ctx = gc.cgContext
        ctx.scaleBy(x: 2, y: 2)
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        // 도감은 늘 활짝 핀 모습: 맑은 봄날 오전 10시 (달맞이꽃은 밤 9시)
        let night = b == .eveningPrimrose
        var sc = Scene(); sc.part = night ? .night : .day
        var at = DateComponents(); at.year = 2026; at.month = 4; at.day = 15; at.hour = night ? 21 : 10; at.minute = 10
        let fixed = Calendar.current.date(from: at) ?? Date()
        let realClock = clock, realTime = time
        clock = { fixed }; time = 2; drawingIcon = true   // 움직이는 꽃(능소화 낙화 등)도 도감엔 늘 같은 순간으로
        defer { clock = realClock; time = realTime; drawingIcon = false }
        let tall = b.tall
        let glows = b == .ghost || b == .bud   // 빛이 번지는 꽃은 그림 밖으로 안 나가게 작게
        // 덩굴·휘어진 꽃줄기·제 가지가 있는 꽃은 곧은 꽃대 없이, 그림이 차지하는 범위를 재서 칸 가운데에 맞춘다
        if Pet.stemlessIcons.contains(b), let box = bloomBox(b, sc: sc) {
            let fit = min(2, size * 0.86 / max(box.width, box.height))
            drawBloom(ctx, b, at: CGPoint(x: size / 2 - box.midX * fit, y: size / 2 - box.midY * fit), scale: fit, sc: sc, wilt: 0)
            NSGraphicsContext.restoreGraphicsState()
            let image = NSImage(size: NSSize(width: size, height: size))
            image.addRepresentation(rep)
            return image
        }
        let scale: CGFloat = glows ? 1.25 : b.rarity == .legend || b == .golden ? 1.5 : b == .ivy ? 1.4 : tall ? 1.55 : 2   // 전설은 후광까지 들어오게   // 담쟁이는 벽돌담까지 들어오게
        let c = CGPoint(x: size / 2, y: tall ? size * 0.34 : size * 0.5)
        let clover = b == .clover || b == .luckyClover
        let stemTop = clover ? size * 0.42 : c.y - 6 * scale
        ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(3.4)
        ctx.move(to: CGPoint(x: c.x, y: 2)); ctx.addLine(to: CGPoint(x: c.x, y: stemTop)); ctx.strokePath()
        ctx.setStrokeColor((b.leafColor ?? Config.leafColor).cgColor); ctx.setLineWidth(1.8)
        ctx.move(to: CGPoint(x: c.x, y: 2)); ctx.addLine(to: CGPoint(x: c.x, y: stemTop)); ctx.strokePath()
        if clover {
            // 클로버는 잎이 주인공: 잎 뭉치 위로 짧은 꽃대와 꽃
            let leafAt = CGPoint(x: c.x, y: size * 0.42)
            ctx.saveGState(); ctx.translateBy(x: leafAt.x, y: leafAt.y); ctx.scaleBy(x: 1.3, y: 1.3)
            drawCloverLeaves(ctx, at: .zero, four: b == .luckyClover, color: b.leafColor ?? Config.leafColor, droop: 0)
            ctx.restoreGState()
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.8)
            ctx.move(to: leafAt); ctx.addLine(to: CGPoint(x: leafAt.x + 5, y: leafAt.y + 21)); ctx.strokePath()
            drawBloom(ctx, b, at: CGPoint(x: leafAt.x + 5, y: leafAt.y + 25), scale: 1.4, sc: sc, wilt: 0)
        } else {
            drawBloom(ctx, b, at: c, scale: scale, sc: sc, wilt: 0)
        }
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: size, height: size))
        img.addRepresentation(rep)
        return img
    }

    /// 완성체 열매: 딸기·민들레 홀씨·장미 열매 (나머지는 꼬투리)
    func drawBloomFruit(_ ctx: CGContext, _ b: Bloom, along onStem: (CGFloat) -> CGPoint, wilt: CGFloat) {
        switch b {
        case .strawberry:
            let spots = [onStem(0.58), onStem(0.74), onStem(0.45)]
            let offsets = [CGPoint(x: 15, y: -10), CGPoint(x: -15, y: -9), CGPoint(x: -14, y: -10)]
            for i in 0..<min(growth.fruit, 3) {
                let c = CGPoint(x: spots[i].x + offsets[i].x, y: spots[i].y + offsets[i].y)
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.4)
                ctx.move(to: CGPoint(x: c.x, y: c.y + 5)); ctx.addLine(to: CGPoint(x: c.x + 1, y: c.y + 11)); ctx.strokePath()
                let berry = CGMutablePath()
                berry.move(to: CGPoint(x: c.x - 6, y: c.y + 4))
                berry.addQuadCurve(to: CGPoint(x: c.x, y: c.y - 8), control: CGPoint(x: c.x - 6, y: c.y - 4))
                berry.addQuadCurve(to: CGPoint(x: c.x + 6, y: c.y + 4), control: CGPoint(x: c.x + 6, y: c.y - 4))
                berry.addQuadCurve(to: CGPoint(x: c.x - 6, y: c.y + 4), control: CGPoint(x: c.x, y: c.y + 7))
                let red = rgb(0.92, 0.18, 0.24)
                fillStroke(ctx, berry, red.blended(withFraction: wilt * 0.5, of: Config.witheredColor) ?? red, width: 1.3)
                for (x, y) in [(-2.5, 0.0), (2.5, 0.0), (0.0, -3.5), (-1.0, 3.0), (2.0, 2.8)] {
                    dot(ctx, CGPoint(x: c.x + x, y: c.y + y), 0.7, rgb(1, 0.9, 0.5), line: false)
                }
                petalRing(ctx, at: CGPoint(x: c.x, y: c.y + 5), n: 4, inner: 0, len: 4, width: 2.4, rot: 0.4, pointed: true, line: 0.6) { _ in self.rgb(0.36, 0.62, 0.3) }
            }
        case .dandelion:
            let from = onStem(0.55)
            let c = CGPoint(x: from.x - 16, y: from.y + 22)
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.4)
            ctx.move(to: from); ctx.addQuadCurve(to: c, control: CGPoint(x: from.x - 14, y: from.y + 6)); ctx.strokePath()
            ctx.setStrokeColor(NSColor(white: 0.62, alpha: 0.9).cgColor); ctx.setLineWidth(0.8)
            for i in 0..<16 {
                let a = CGFloat(i) / 16 * 2 * .pi + sin(time * 0.7) * 0.05
                let e = CGPoint(x: c.x + cos(a) * 10, y: c.y + sin(a) * 10)
                ctx.move(to: c); ctx.addLine(to: e); ctx.strokePath()
                dot(ctx, e, 1.6, NSColor(white: 1, alpha: 0.95), line: false)
            }
            dot(ctx, c, 2, rgb(0.75, 0.68, 0.45), line: false)
        case .rose:
            let from = onStem(0.6)
            let c = CGPoint(x: from.x + 13, y: from.y - 6)
            ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.4)
            ctx.move(to: from); ctx.addLine(to: CGPoint(x: c.x, y: c.y + 5)); ctx.strokePath()
            fillStroke(ctx, CGPath(ellipseIn: CGRect(x: c.x - 4, y: c.y - 5, width: 8, height: 10), transform: nil), rgb(0.93, 0.38, 0.16), width: 1.2)
            petalRing(ctx, at: CGPoint(x: c.x, y: c.y + 5), n: 4, inner: 0, len: 3.5, width: 1.8, rot: .pi / 4, pointed: true, line: 0.5) { _ in self.rgb(0.36, 0.55, 0.28) }
        default:
            drawPod(ctx, from: onStem(0.6))
        }
    }

    /// 해바라기 머리: 봉오리 → 노란 꽃 → 씨앗이 여문 꽃
    func drawSunflowerHead(_ ctx: CGContext, at c: CGPoint, angle: CGFloat, open: Bool, seeds: Bool, wilt: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: angle)
        let center = CGPoint(x: 0, y: 12)
        if !open {
            let bud = CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)
            for i in 0..<6 {   // 꽃받침
                let a = CGFloat(i) / 6 * 2 * .pi
                let tri = CGMutablePath()
                tri.move(to: CGPoint(x: center.x + cos(a - 0.3) * 7, y: center.y + sin(a - 0.3) * 7))
                tri.addLine(to: CGPoint(x: center.x + cos(a) * 12, y: center.y + sin(a) * 12))
                tri.addLine(to: CGPoint(x: center.x + cos(a + 0.3) * 7, y: center.y + sin(a + 0.3) * 7))
                tri.closeSubpath()
                fillStroke(ctx, tri, NSColor(calibratedRed: 0.4, green: 0.62, blue: 0.28, alpha: 1), width: 1.2)
            }
            fillStroke(ctx, CGPath(ellipseIn: bud, transform: nil), NSColor(calibratedRed: 0.5, green: 0.72, blue: 0.32, alpha: 1), width: 1.6)
            ctx.restoreGState()
            return
        }
        let petal = NSColor(calibratedRed: 1, green: 0.8, blue: 0.16, alpha: 1)
        let petalColor = petal.blended(withFraction: wilt * 0.6 + (seeds ? 0.25 : 0), of: Config.witheredColor) ?? petal
        let petalLine = NSColor(calibratedRed: 0.72, green: 0.48, blue: 0.08, alpha: 1)
        for i in 0..<14 {
            let a = CGFloat(i) / 14 * 2 * .pi
            ctx.saveGState()
            ctx.translateBy(x: center.x, y: center.y)
            ctx.rotate(by: a)
            let p = CGPath(ellipseIn: CGRect(x: 7, y: -3.2, width: 13 - wilt * 3, height: 6.4), transform: nil)
            ctx.setFillColor(petalColor.cgColor); ctx.addPath(p); ctx.fillPath()
            ctx.setStrokeColor(petalLine.cgColor); ctx.setLineWidth(1); ctx.addPath(p); ctx.strokePath()
            ctx.restoreGState()
        }
        let disk = CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20)
        fillStroke(ctx, CGPath(ellipseIn: disk, transform: nil), NSColor(calibratedRed: 0.45, green: 0.28, blue: 0.12, alpha: 1), width: 1.4)
        // 씨앗이 여물면 촘촘한 씨앗 무늬
        ctx.setFillColor((seeds ? NSColor(calibratedRed: 0.9, green: 0.82, blue: 0.62, alpha: 1)
                                : NSColor(calibratedRed: 0.32, green: 0.19, blue: 0.08, alpha: 1)).cgColor)
        let count = seeds ? 13 : 6
        for i in 0..<count {
            let a = CGFloat(i) * 2.4, r = 2.4 * sqrt(CGFloat(i) + 0.6)
            ctx.fillEllipse(in: CGRect(x: center.x + cos(a) * r - 1.1, y: center.y + sin(a) * r - 1.1, width: 2.2, height: 2.2))
        }
        ctx.restoreGState()
    }

    /// 새싹 열매: 줄기에 매달린 콩 꼬투리
    func drawPod(_ ctx: CGContext, from p: CGPoint) {
        ctx.saveGState()
        ctx.translateBy(x: p.x + 4, y: p.y - 2)
        ctx.rotate(by: -1.0 + sin(time * 1.3) * 0.06)
        ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.5)
        ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: 5, y: 0)); ctx.strokePath()
        let pod = CGPath(roundedRect: CGRect(x: 4, y: -3.5, width: 20, height: 7), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        fillStroke(ctx, pod, NSColor(calibratedRed: 0.6, green: 0.74, blue: 0.36, alpha: 1), width: 1.4)
        ctx.setFillColor(NSColor(calibratedRed: 0.42, green: 0.58, blue: 0.24, alpha: 1).cgColor)
        for x in [CGFloat(8), 13, 18] { ctx.fillEllipse(in: CGRect(x: x - 2, y: -2, width: 4, height: 4)) }
        ctx.restoreGState()
    }

    /// 선인장: 몸통 하나에 가지(잎 수만큼)가 붙고, 마르면 쪼그라들고 가지가 처진다
    func drawCactus(_ ctx: CGContext, _ f: PlantPose) -> PlantShape {
        let n = f.n
        let h = (42 + CGFloat(n) * 8) * (1 + 0.12 * f.stature)
        let w = 30 * (1 - 0.1 * f.stature) * (1 - f.wilt * 0.15) * (1 - f.thirst * 0.06)
        let lean = -(f.sway * 0.25 + f.bend * 0.45) - f.droop * 0.12
        let color = f.tint(NSColor(calibratedRed: 0.38, green: 0.64, blue: 0.42, alpha: 1))
        let line = Config.leafLine.blended(withFraction: f.wilt * 0.6, of: Config.potLine) ?? Config.leafLine
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 55)
        ctx.rotate(by: lean)
        // 가지: 몸통 뒤에서 옆으로 나와 위로 솟는다
        let arms: [(side: CGFloat, y: CGFloat, out: CGFloat, up: CGFloat)] = [(1, 0.42, 11, 18), (-1, 0.3, 10, 15), (1, 0.7, 9, 12), (-1, 0.6, 8, 11)]
        for (i, arm) in arms.enumerated() where n >= i + 2 {
            let y = h * arm.y
            let up = arm.up * (1 - f.wilt * 1.4) - f.droop * 6
            let path = CGMutablePath()
            path.move(to: CGPoint(x: arm.side * w * 0.3, y: y))
            path.addLine(to: CGPoint(x: arm.side * (w / 2 + arm.out), y: y))
            path.addLine(to: CGPoint(x: arm.side * (w / 2 + arm.out), y: y + up))
            ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(14); ctx.addPath(path); ctx.strokePath()
            ctx.setStrokeColor(color.cgColor); ctx.setLineWidth(10); ctx.addPath(path); ctx.strokePath()
        }
        let body = CGPath(roundedRect: CGRect(x: -w / 2, y: 0, width: w, height: h), cornerWidth: w / 2, cornerHeight: w / 2, transform: nil)
        ctx.setFillColor(color.cgColor); ctx.addPath(body); ctx.fillPath()
        ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(2); ctx.addPath(body); ctx.strokePath()
        // 골과 가시
        ctx.setStrokeColor(line.withAlphaComponent(0.35).cgColor); ctx.setLineWidth(1.2)
        for x in [-w * 0.22, w * 0.22] {
            ctx.move(to: CGPoint(x: x, y: 7)); ctx.addLine(to: CGPoint(x: x, y: h - 9)); ctx.strokePath()
        }
        ctx.setStrokeColor(NSColor(calibratedRed: 0.97, green: 0.95, blue: 0.82, alpha: 1).cgColor); ctx.setLineWidth(1.1)
        for y in stride(from: CGFloat(10), to: h - 6, by: 11) {
            for side in [CGFloat(-1), 1] {
                ctx.move(to: CGPoint(x: side * w / 2, y: y)); ctx.addLine(to: CGPoint(x: side * (w / 2 + 3.5), y: y + 1.5)); ctx.strokePath()
            }
            ctx.move(to: CGPoint(x: -1.5, y: y + 4)); ctx.addLine(to: CGPoint(x: 1.5, y: y + 6)); ctx.strokePath()
        }
        if growth.flower { drawFlower(ctx, at: CGPoint(x: 0, y: h + 3)) }
        for i in 0..<min(growth.fruit, 2) {
            let r = CGRect(x: (i == 0 ? -12 : 4), y: h - 10, width: 8, height: 10)
            fillStroke(ctx, CGPath(ellipseIn: r, transform: nil), NSColor(calibratedRed: 0.9, green: 0.27, blue: 0.47, alpha: 1), width: 1.3)
        }
        ctx.restoreGState()
        let dir = CGPoint(x: -sin(lean), y: cos(lean))
        let along: (CGFloat) -> CGPoint = { t in CGPoint(x: dir.x * h * t, y: 55 + dir.y * h * t) }
        return PlantShape(tip: along(1), top: 55 + h + (growth.flower ? 12 : 4), along: along)
    }

    /// 지금 식물을 어느 철 모습으로 그릴지 (화분 메뉴에서 고정할 수 있다)
    func plantSeason(_ sc: Scene) -> PlantSeason {
        PlantSeason.resolve(pinned: growth.pinnedSeason, season: sc.season,
                            month: Calendar.current.component(.month, from: clock()), decorOn: look.decorOn)
    }

    /// 벚나무: 비틀린 검붉은 고목 줄기에서 세 갈래 가지가 뻗는다.
    /// 4월(또는 꽃 핀 뒤)엔 잎 없이 V자 꽃잎 벚꽃 송이만 달리고, 흙에 꽃잎이 쌓이며 봄 내내 꽃잎이 휘날린다.
    /// 여름엔 그 자리에 초록 잎뭉치, 가을엔 주황 단풍, 겨울엔 빈 가지에 꽃눈
    func drawCherry(_ ctx: CGContext, _ f: PlantPose, sc: Scene) -> PlantShape {
        let n = f.n
        let grow = 1 + 0.1 * f.stature
        let ps = plantSeason(sc)
        let month = ps.month, decor = ps.on
        let lean = f.sway + f.bend
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: CGRect(x: -200, y: 57.5, width: 400, height: 400))

        let bare = decor && (month == 12 || month <= 3)
        // 고정했으면 그 철 모습만 (봄 = 만개), 따라가기면 꽃이 핀 뒤로는 늘 꽃
        let bloom = ps.pinned ? ps.season == .spring : growth.flower || (decor && month == 4)
        let autumn = decor && ps.season == .autumn
        let droop = f.droop * 6

        let trunk = bez(CGPoint(x: 3, y: 55), CGPoint(x: -16, y: 80), CGPoint(x: 30 + lean * 6, y: 92 * grow),
                        CGPoint(x: -6 + lean * 14, y: 55 + 63 * grow - droop))
        func along(_ t: CGFloat) -> CGPoint { trunk[min(trunk.count - 1, max(0, Int((t * CGFloat(trunk.count - 1)).rounded())))] }
        let shift = CGPoint(x: lean * 12, y: -droop)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * grow + shift.x, y: 55 + (y - 55) * grow + shift.y) }
        let arms: [[CGPoint]] = [
            bez(trunk[7], at(-20, 86), at(-38, 92), at(-52, 104), 10),
            bez(trunk[12], at(22, 100), at(38, 108), at(50, 120), 10),
            bez(trunk.last!, at(-10, 130), at(4, 140), at(14, 150), 10),
        ]
        let wiltBark = f.wilt * 0.4
        barkTrunk(ctx, trunk, w0: 17, w1: 7, fade: wiltBark)
        for a in arms { barkTrunk(ctx, a, w0: 6, w1: 3, fade: wiltBark) }

        // 잔가지: 큰 가지 중간에서 위로 짧게 갈라진다
        let twigs: [[CGPoint]] = [
            bez(arms[0][4], at(-30, 104), at(-34, 112), at(-36, 120), 6),
            bez(arms[1][4], at(30, 116), at(28, 124), at(26, 132), 6),
            bez(trunk[14], at(-22, 118), at(-28, 126), at(-30, 134), 6),
        ]
        for t in twigs { barkTrunk(ctx, t, w0: 3.5, w1: 2, fade: wiltBark) }
        // 송이 자리: 가지가 늘수록 늘어난다 (가지 끝 → 잔가지 끝 → 가지 중간)
        let spots = [arms[2][10], arms[0][10], arms[1][10], twigs[0][6], twigs[1][6], twigs[2][6],
                     arms[2][6], arms[0][6], arms[1][6], arms[0][3], arms[1][3], trunk[15]]
        let shown = Array(spots.prefix(min(spots.count, 2 + n * 2)))
        if bare {
            // 겨울: 가지 끝에 동그란 꽃눈
            let bud = NSColor(calibratedRed: 0.62, green: 0.3, blue: 0.3, alpha: 1)
            for c in shown {
                for k in 0..<3 {
                    let a = -CGFloat.pi / 2 + (CGFloat(k) - 1) * 0.7
                    fillStroke(ctx, CGPath(ellipseIn: CGRect(x: c.x + cos(a) * 5 - 2, y: c.y + 6 + sin(a) * 3 - 2, width: 4, height: 5), transform: nil), bud, width: 0.8)
                }
            }
        } else if bloom {
            // 송이마다 꽃 여덟 송이를 동그란 다발로: 뒤에 연분홍 그늘을 깔고 바깥 고리 → 안쪽 순으로
            for (i, c) in shown.enumerated() {
                let wither = i == shown.count - 1 && shown.count > 2 ? f.wilt : 0
                let r = 5 * (1 - f.wilt * 0.15)
                let center = CGPoint(x: c.x + sin(time * 0.9 + CGFloat(i)) * 0.8, y: c.y + 3 - f.droop * 4)
                // 송이 모양은 바람에 흔들려도 그대로라, 한 번 그려 둔 그림을 옮겨 붙인다 (꽃잎 수백 장을 매 프레임 다시 그리지 않도록)
                let box = Pet.sakuraClusterBox
                if let image = sakuraCluster(ctx, i: i, r: r, wither: wither) {
                    ctx.draw(image, in: box.offsetBy(dx: center.x, dy: center.y))
                } else {
                    drawSakuraCluster(ctx, at: center, i: i, r: r, wither: wither)
                }
            }
        } else {
            // 잎뭉치: 동그란 덩어리 다섯이 겹친 송이
            let leafBase = autumn ? NSColor(calibratedRed: 0.95, green: 0.55, blue: 0.28, alpha: 1)
                                  : NSColor(calibratedRed: 0.4, green: 0.64, blue: 0.34, alpha: 1)
            for (i, c) in shown.enumerated() {
                var color = f.tint(leafBase)
                if i == shown.count - 1 && shown.count > 2 { color = color.blended(withFraction: f.wilt * 0.7, of: Config.witheredColor) ?? color }
                let puff = CGMutablePath()
                for k in 0..<5 {
                    let a = CGFloat(k) / 5 * 2 * .pi + CGFloat(i)
                    let x = c.x + cos(a) * 7, y = c.y + 4 + sin(a) * 4.5 - f.droop * 4
                    puff.addEllipse(in: CGRect(x: x - 7.5, y: y - 6, width: 15, height: 12))
                }
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(3); ctx.addPath(puff); ctx.strokePath()
                ctx.setFillColor(color.cgColor); ctx.addPath(puff); ctx.fillPath()
                ctx.endTransparencyLayer()
            }
        }
        // 버찌: 송이 아래에 꼭지 하나로 두 알씩
        if !bare {
            for i in 0..<min(growth.fruit, min(3, shown.count)) {
                let c = shown[i]
                let p = CGPoint(x: c.x + (i % 2 == 0 ? 6 : -6), y: c.y - 6)
                ctx.setStrokeColor(NSColor(calibratedRed: 0.4, green: 0.5, blue: 0.25, alpha: 1).cgColor); ctx.setLineWidth(1.1)
                for side in [CGFloat(-1), 1] {
                    ctx.move(to: CGPoint(x: p.x, y: p.y + 6)); ctx.addLine(to: CGPoint(x: p.x + side * 3.5, y: p.y)); ctx.strokePath()
                }
                for side in [CGFloat(-1), 1] {
                    let berry = CGPath(ellipseIn: CGRect(x: p.x + side * 3.5 - 3.5, y: p.y - 6, width: 7, height: 7), transform: nil)
                    fillStroke(ctx, berry, NSColor(calibratedRed: 0.62, green: 0.1, blue: 0.2, alpha: 1), width: 1.1)
                }
            }
        }
        // 흙 위 꽃잎과 흩날리는 꽃잎은 봄에만 (꽃이 핀 뒤 여름·가을까지 송이를 달고 있어도 꽃잎은 날리지 않는다)
        let spring = decor && ps.season == .spring && !bare
        if spring {
            petalCarpet(ctx)
            // 봄바람에 휘날리는 벚꽃잎: 오른쪽으로 비스듬히 흘러가며 뱅글뱅글 돈다 (초당 40pt 가까이)
            drawnMotion = true
            for k in 0..<12 {
                let speed = 0.16 + CGFloat(k % 4) * 0.03
                let phase = (time * speed + CGFloat(k) * 0.37).truncatingRemainder(dividingBy: 1)
                let x = -95 + CGFloat((k * 53) % 110) + phase * 70 + sin(time * 1.5 + CGFloat(k)) * 7
                sakuraPetal(ctx, at: CGPoint(x: x, y: 175 - phase * 115), rot: time * 2 + CGFloat(k))
            }
        }
        let tip = shown.max(by: { $0.y < $1.y }) ?? trunk.last!
        return PlantShape(tip: tip, top: tip.y + (bloom ? 22 : 16), along: along)
    }

    /// 벚꽃 송이 하나: 연분홍 그늘 위에 꽃 여덟 송이 (바깥 고리 여섯 → 안쪽 둘)
    func drawSakuraCluster(_ ctx: CGContext, at center: CGPoint, i: Int, r: CGFloat, wither: CGFloat) {
        let shade = NSColor(calibratedRed: 1, green: 0.74, blue: 0.83, alpha: 0.9)
        ctx.setFillColor((shade.blended(withFraction: wither * 0.6, of: Config.witheredColor) ?? shade).cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - 11, y: center.y - 8, width: 22, height: 16))
        for k in 0..<6 {
            let a = CGFloat(k) / 6 * 2 * .pi + CGFloat(i)
            drawSakura(ctx, at: CGPoint(x: center.x + cos(a) * 8.5, y: center.y + sin(a) * 6), r: r,
                       rot: CGFloat(i * 6 + k), deep: (i + k) % 3 == 0, wither: wither)
        }
        drawSakura(ctx, at: CGPoint(x: center.x - 2.5, y: center.y + 1), r: r * 1.05, rot: CGFloat(i), wither: wither)
        drawSakura(ctx, at: CGPoint(x: center.x + 3, y: center.y - 1.5), r: r, rot: CGFloat(i + 2), deep: true, wither: wither)
    }

    /// 송이 그림이 들어가는 칸 (송이 가운데 기준)
    static let sakuraClusterBox = CGRect(x: -20, y: -18, width: 40, height: 36)

    /// 송이 그림을 화면 해상도의 비트맵으로 한 번 그려 두고 다시 쓴다. 시든 정도·크기는 잘게 나눠 열쇠로 삼는다.
    /// (CGLayer 는 창에 그릴 때 그리기 명령으로 남아 매 프레임 다시 칠해지므로 픽셀로 굳힌 CGImage 를 쓴다)
    func sakuraCluster(_ ctx: CGContext, i: Int, r: CGFloat, wither: CGFloat) -> CGImage? {
        let m = ctx.userSpaceToDeviceSpaceTransform
        let scale = (max(1, hypot(m.a, m.b)) * 4).rounded(.up) / 4
        let rq = (r * 20).rounded() / 20, wq = (wither * 20).rounded() / 20
        let key = "\(i)|\(rq)|\(wq)|\(scale)"
        if let layer = sakuraClusterCache[key] { return layer }
        let box = Pet.sakuraClusterBox
        guard let lc = CGContext(data: nil, width: Int((box.width * scale).rounded(.up)), height: Int((box.height * scale).rounded(.up)),
                                 bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        lc.scaleBy(x: scale, y: scale)
        lc.translateBy(x: -box.minX, y: -box.minY)
        drawSakuraCluster(lc, at: .zero, i: i, r: rq, wither: wq)
        guard let image = lc.makeImage() else { return nil }
        if sakuraClusterCache.count >= 64 { sakuraClusterCache.removeAll() }
        sakuraClusterCache[key] = image
        return image
    }

    /// 벚꽃 한 송이: 끝이 V자로 갈라진 꽃잎 다섯 장. wither(0~1)만큼 시든 빛이 돈다
    func drawSakura(_ ctx: CGContext, at c: CGPoint, r: CGFloat, rot: CGFloat = 0, deep: Bool = false, wither: CGFloat = 0) {
        let base = deep ? NSColor(calibratedRed: 0.99, green: 0.66, blue: 0.78, alpha: 1) : NSColor(calibratedRed: 1, green: 0.82, blue: 0.88, alpha: 1)
        let petal = base.blended(withFraction: wither * 0.6, of: Config.witheredColor) ?? base
        let line = NSColor(calibratedRed: 0.86, green: 0.45, blue: 0.6, alpha: 1)
        ctx.saveGState(); ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: rot)
        for i in 0..<5 {
            ctx.saveGState(); ctx.rotate(by: CGFloat(i) / 5 * 2 * .pi)
            let p = CGMutablePath()
            p.move(to: .zero)
            p.addQuadCurve(to: CGPoint(x: -r * 0.42, y: r), control: CGPoint(x: -r * 0.62, y: r * 0.45))
            p.addLine(to: CGPoint(x: 0, y: r * 0.78))
            p.addLine(to: CGPoint(x: r * 0.42, y: r))
            p.addQuadCurve(to: .zero, control: CGPoint(x: r * 0.62, y: r * 0.45))
            ctx.addPath(p); ctx.setFillColor(petal.cgColor); ctx.fillPath()
            ctx.addPath(p); ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(0.7); ctx.strokePath()
            ctx.restoreGState()
        }
        ctx.setFillColor(NSColor(calibratedRed: 0.93, green: 0.35, blue: 0.5, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: -r * 0.22, y: -r * 0.22, width: r * 0.44, height: r * 0.44))
        ctx.restoreGState()
    }

    /// 떨어진 벚꽃잎 한 장 (끝이 살짝 갈라진 모양)
    func sakuraPetal(_ ctx: CGContext, at p: CGPoint, rot: CGFloat, s: CGFloat = 1) {
        ctx.saveGState(); ctx.translateBy(x: p.x, y: p.y); ctx.rotate(by: rot)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -3.4 * s, y: 0))
        path.addQuadCurve(to: CGPoint(x: 3.4 * s, y: 0.8 * s), control: CGPoint(x: 0, y: 3.6 * s))
        path.addLine(to: CGPoint(x: 2.2 * s, y: 0))
        path.addLine(to: CGPoint(x: 3.4 * s, y: -0.8 * s))
        path.addQuadCurve(to: CGPoint(x: -3.4 * s, y: 0), control: CGPoint(x: 0, y: -3.6 * s))
        ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.76, blue: 0.85, alpha: 0.95).cgColor); ctx.addPath(path); ctx.fillPath()
        ctx.restoreGState()
    }

    /// 흙 위에 쌓인 꽃잎
    func petalCarpet(_ ctx: CGContext) {
        for k in 0..<9 {
            let x = -26 + CGFloat(k) * 6.5 + CGFloat((k * 37) % 5) - 2
            sakuraPetal(ctx, at: CGPoint(x: x, y: 59.5 + CGFloat(k % 2)), rot: CGFloat(k) * 1.3, s: 0.85)
        }
    }

    /// 벚나무 껍질: 검붉은 줄기에 가로 피목(皮目) 줄. fade만큼 잿빛으로 바랜다
    func barkTrunk(_ ctx: CGContext, _ pts: [CGPoint], w0: CGFloat, w1: CGFloat, fade: CGFloat = 0) {
        let barkBase = NSColor(calibratedRed: 0.42, green: 0.24, blue: 0.22, alpha: 1)
        let bark = barkBase.blended(withFraction: fade, of: NSColor(calibratedWhite: 0.55, alpha: 1)) ?? barkBase
        let line = NSColor(calibratedRed: 0.25, green: 0.13, blue: 0.12, alpha: 1)
        guard pts.count > 1 else { return }
        // 점마다 굵기가 다른 줄기를 선 조각 여럿이 아니라 외곽선 하나로 만들어 한 번에 칠한다 (테두리 한 번, 껍질 한 번)
        let last = pts.count - 1
        func width(_ i: Int) -> CGFloat { w0 + (w1 - w0) * CGFloat(min(i, last - 1)) / CGFloat(last) }
        let normals: [CGPoint] = (0...last).map { i in
            let a = pts[max(0, i - 1)], b = pts[min(last, i + 1)]
            let dx = b.x - a.x, dy = b.y - a.y, len = max(0.0001, hypot(dx, dy))
            return CGPoint(x: -dy / len, y: dx / len)
        }
        for pass in 0..<2 {
            let extra: CGFloat = pass == 0 ? 3 : 0
            let outline = CGMutablePath()
            for i in 0...last {
                let h = (width(i) + extra) / 2
                let p = CGPoint(x: pts[i].x + normals[i].x * h, y: pts[i].y + normals[i].y * h)
                if i == 0 { outline.move(to: p) } else { outline.addLine(to: p) }
            }
            let endAngle = atan2(normals[last].y, normals[last].x)
            outline.addArc(center: pts[last], radius: (width(last) + extra) / 2, startAngle: endAngle, endAngle: endAngle - .pi, clockwise: true)
            for i in stride(from: last, through: 0, by: -1) {
                let h = (width(i) + extra) / 2
                outline.addLine(to: CGPoint(x: pts[i].x - normals[i].x * h, y: pts[i].y - normals[i].y * h))
            }
            let startAngle = atan2(-normals[0].y, -normals[0].x)
            outline.addArc(center: pts[0], radius: (width(0) + extra) / 2, startAngle: startAngle, endAngle: startAngle - .pi, clockwise: true)
            outline.closeSubpath()
            ctx.setFillColor((pass == 0 ? line : bark).cgColor); ctx.addPath(outline); ctx.fillPath()
        }
        // 가로 피목 줄도 한 번에
        let marks = CGMutablePath()
        for i in stride(from: 1, to: last, by: 2) {
            let t = CGFloat(i) / CGFloat(last), half = (w0 + (w1 - w0) * t) * 0.3
            marks.move(to: CGPoint(x: pts[i].x - half, y: pts[i].y)); marks.addLine(to: CGPoint(x: pts[i].x + half, y: pts[i].y))
        }
        ctx.setLineCap(.round)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.8, green: 0.64, blue: 0.58, alpha: 0.85).cgColor); ctx.setLineWidth(1.1)
        ctx.addPath(marks); ctx.strokePath()
    }

    /// 3차 베지어 곡선을 n등분한 점들
    func bez(_ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p3: CGPoint, _ n: Int = 18) -> [CGPoint] {
        (0...n).map { i in
            let t = CGFloat(i) / CGFloat(n), u = 1 - t
            return CGPoint(x: u * u * u * p0.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p3.x,
                           y: u * u * u * p0.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p3.y)
        }
    }

    /// 줄기 끝에 피는 꽃: 분홍 꽃잎 다섯 장
    func drawFlower(_ ctx: CGContext, at c: CGPoint) {
        let petal = NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.72, alpha: 1)
        for i in 0..<5 {
            let a = CGFloat(i) / 5 * 2 * .pi + time * 0.3
            let r = CGRect(x: c.x + cos(a) * 6 - 5, y: c.y + sin(a) * 6 - 5, width: 10, height: 10)
            ctx.setFillColor(petal.cgColor); ctx.fillEllipse(in: r)
            ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(1.2); ctx.strokeEllipse(in: r)
        }
        let center = CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.85, blue: 0.3, alpha: 1).cgColor); ctx.fillEllipse(in: center)
    }

    /// 야근 커피잔: 토분과 같은 갈색 테두리의 작은 머그, 김이 모락모락
    func drawMug(_ ctx: CGContext, at base: CGPoint) {
        let w: CGFloat = 15, h: CGFloat = 14
        let body = CGRect(x: base.x - w / 2, y: base.y, width: w, height: h)
        ctx.saveGState()
        ctx.setLineWidth(2); ctx.setLineJoin(.round); ctx.setLineCap(.round)
        ctx.setStrokeColor(Config.lineColor.cgColor)
        // 손잡이
        let handle = CGRect(x: body.maxX - 3, y: base.y + 3, width: 8, height: 7.5)
        ctx.strokeEllipse(in: handle)
        // 몸통: 아래가 둥근 컵
        let cup = CGMutablePath()
        cup.move(to: CGPoint(x: body.minX, y: body.maxY))
        cup.addLine(to: CGPoint(x: body.minX, y: body.minY + 4))
        cup.addQuadCurve(to: CGPoint(x: body.minX + 4, y: body.minY), control: CGPoint(x: body.minX, y: body.minY))
        cup.addLine(to: CGPoint(x: body.maxX - 4, y: body.minY))
        cup.addQuadCurve(to: CGPoint(x: body.maxX, y: body.minY + 4), control: CGPoint(x: body.maxX, y: body.minY))
        cup.addLine(to: CGPoint(x: body.maxX, y: body.maxY))
        cup.closeSubpath()
        ctx.setFillColor(NSColor(calibratedRed: 0.97, green: 0.95, blue: 0.90, alpha: 1).cgColor)
        ctx.addPath(cup); ctx.fillPath()
        // 띠 무늬
        ctx.setFillColor(Config.potColor.withAlphaComponent(0.8).cgColor)
        ctx.fill(CGRect(x: body.minX, y: base.y + 5, width: w, height: 3))
        ctx.addPath(cup); ctx.strokePath()
        // 커피
        ctx.setFillColor(NSColor(calibratedRed: 0.42, green: 0.26, blue: 0.14, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: body.minX + 1.5, y: body.maxY - 2.2, width: w - 3, height: 3.4))
        // 김: 천천히 피어오르는 두 줄
        ctx.setLineWidth(1.6)
        for (i, dx) in [CGFloat(-3), 3].enumerated() {
            let phase = time * 1.6 + CGFloat(i) * 1.7
            let a = 0.35 + 0.25 * sin(phase)
            ctx.setStrokeColor(NSColor(calibratedWhite: 0.6, alpha: a).cgColor)
            let x0 = base.x + dx, y0 = body.maxY + 3
            ctx.move(to: CGPoint(x: x0, y: y0))
            ctx.addCurve(to: CGPoint(x: x0, y: y0 + 10),
                         control1: CGPoint(x: x0 + 3 + sin(phase), y: y0 + 3), control2: CGPoint(x: x0 - 3, y: y0 + 7))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    func drawText(_ s: String, at p: CGPoint, size: CGFloat, color: NSColor) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let t = texts.line(s, bold: size)
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: p.x - t.size.width / 2, y: p.y - t.size.height / 2 + t.descent)
        CTLineDraw(t.line, ctx)
        ctx.restoreGState()
    }

    /// roof: 화면 위 끝(메뉴 막대 바로 밑)의 그림 좌표. 말풍선이 그 위로 넘치면 아래로 내려 식물에 겹쳐 띄운다
    func drawBubble(_ text: String, ctx: CGContext, top: CGFloat, roof: CGFloat = .greatestFiniteMagnitude) {
        let isMeeting = pendingMeeting != nil
        let (str, sz) = texts.laid("bubble|" + text) {
            let para = NSMutableParagraphStyle()
            para.alignment = text.split(separator: "\n").count >= 3 ? .left : .center   // 목록은 왼쪽 정렬
            para.lineSpacing = 2
            return NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1),
                .paragraphStyle: para])
        }
        let w = min(Config.windowSize.width - 8, sz.width + 28), h = sz.height + 16
        let rect = CGRect(x: cx - w / 2, y: max(gy + 16, min(top + 10, roof - 6 - h)), width: w, height: h)
        bubbleRect = rect.insetBy(dx: -4, dy: -4).union(CGRect(x: rect.minX, y: rect.minY - 12, width: rect.width, height: 12))
        let alpha = min(1, messageTimer * 4) * (1 - 0.8 * bubbleFade)   // 마우스가 올라가면 비쳐 보이게
        let border = isMeeting ? Config.alertColor : Config.lineColor

        // 말풍선과 꼬리를 한 윤곽선으로: 아래 변 가운데에서 꼬리가 이어져 나온다
        let r: CGFloat = 12
        let tx = min(rect.maxX - r - 9, max(rect.minX + r + 9, cx))
        let tipPoint = CGPoint(x: tx + facing * 3, y: rect.minY - 11)
        let bubble = CGMutablePath()
        bubble.move(to: CGPoint(x: tx + 8, y: rect.minY))
        bubble.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: r)
        bubble.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
        bubble.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: r)
        bubble.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
        bubble.addLine(to: CGPoint(x: tx - 8, y: rect.minY))
        bubble.addQuadCurve(to: tipPoint, control: CGPoint(x: tx - 3, y: rect.minY - 3))
        bubble.addQuadCurve(to: CGPoint(x: tx + 8, y: rect.minY), control: CGPoint(x: tx + 3, y: rect.minY - 4))
        bubble.closeSubpath()
        ctx.setAlpha(alpha)
        ctx.setFillColor(.white); ctx.addPath(bubble); ctx.fillPath()
        ctx.setStrokeColor(border.cgColor); ctx.setLineWidth(isMeeting ? 2.2 : 1.8); ctx.setLineJoin(.round)
        ctx.addPath(bubble); ctx.strokePath()
        str.draw(in: CGRect(x: rect.minX + 14, y: rect.minY + 8, width: rect.width - 28, height: sz.height))
        ctx.setAlpha(1)
    }
}

// MARK: - 캘린더

/// 캘린더를 주기적으로 확인해 회의 시작 `leadMinutes()` 분 전에 한 번씩 알린다
final class MeetingWatcher {
    private let store = EKEventStore()
    private var alerted = Set<String>()
    private var timer: Timer?
    private var wasAuthorized = false
    /// 캘린더 권한. 처음 창에서 거절했다가 시스템 설정에서 켜도 바로 따라가도록 그때그때 읽는다
    var accessStatus: () -> EKAuthorizationStatus = { EKEventStore.authorizationStatus(for: .event) }   // 시험에서 바꿔 끼운다
    var authorized: Bool {
        let status = accessStatus()
        if #available(macOS 14.0, *) { return status == .fullAccess }
        return ![.notDetermined, .restricted, .denied].contains(status)   // 13: 남은 건 허용뿐
    }
    var onAlert: ((EKEvent) -> Void)?
    var leadMinutes: () -> Int = { 5 }   // 몇 분 전에 알릴지
    var hidden: Set<String> = []   // 알림에서 뺀 캘린더 id

    /// 일정 캘린더 전부 (계정 이름 → 캘린더 이름 순)
    func eventCalendars() -> [EKCalendar] {
        guard authorized else { return [] }
        return store.calendars(for: .event).sorted {
            ($0.source?.title ?? "", $0.title) < ($1.source?.title ?? "", $1.title)
        }
    }
    /// 일정을 찾을 캘린더: 뺀 게 없으면 nil(전부), 다 뺐으면 빈 배열
    func activeCalendars() -> [EKCalendar]? {
        hidden.isEmpty ? nil : eventCalendars().filter { !hidden.contains($0.calendarIdentifier) }
    }

    func start() {
        let handler: (Bool, Error?) -> Void = { [weak self] _, _ in
            DispatchQueue.main.async { self?.check() }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: handler)
        } else {
            store.requestAccess(to: .event, completion: handler)
        }
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.check() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.check()
        }
    }

    /// 지금부터 `seconds` 안에 시작하는 시간 지정 일정 (종일·취소·내가 거절한 일정 제외)
    func upcoming(within seconds: TimeInterval) -> [EKEvent] {
        guard authorized else { return [] }
        let now = Date()
        let cals = activeCalendars()
        if cals?.isEmpty == true { return [] }
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(seconds), calendars: cals)
        return store.events(matching: predicate)
            .filter { e in
                !e.isAllDay && e.startDate > now && e.status != .canceled
                    && e.attendees?.first(where: { $0.isCurrentUser })?.participantStatus != .declined
            }
            .sorted { $0.startDate < $1.startDate }
    }

    /// 오늘 아직 끝나지 않은 일정 (진행 중 포함). 권한이 없으면 nil
    func todayRemaining(now: Date = Date()) -> [(start: Date, title: String)]? {
        guard authorized else { return nil }
        let endOfDay = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600)
        let cals = activeCalendars()
        if cals?.isEmpty == true { return [] }
        let predicate = store.predicateForEvents(withStart: now, end: endOfDay, calendars: cals)
        return store.events(matching: predicate)
            .filter { e in
                !e.isAllDay && e.endDate > now && e.status != .canceled
                    && e.attendees?.first(where: { $0.isCurrentUser })?.participantStatus != .declined
            }
            .sorted { $0.startDate < $1.startDate }
            .map { (start: $0.startDate, title: $0.title ?? "회의") }
    }

    func check() {
        let ok = authorized
        if ok, !wasAuthorized { store.reset() }   // 나중에 허용되면 권한 없이 읽어 둔 캘린더 목록을 버리고 다시 읽는다
        wasAuthorized = ok
        for e in upcoming(within: TimeInterval(leadMinutes() * 60)) {
            let key = "\(e.eventIdentifier ?? e.title ?? "")@\(e.startDate.timeIntervalSince1970)"
            guard !alerted.contains(key) else { continue }
            alerted.insert(key)
            onAlert?(e)
        }
    }
}

// MARK: - 예전 연결 정리

/// 한때 있던 Jira·슬랙 연결이 키체인에 남긴 토큰을 지운다 (없으면 아무 일도 없다)
enum LegacyTokens {
    static let services = ["local.desktoppet.lastleaf.jira", "local.desktoppet.lastleaf.slack"]
    static func purge() {
        for svc in services {
            let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: svc]
            SecItemDelete(q as CFDictionary)
        }
    }
}

// MARK: - 전역 단축키

/// Carbon 전역 단축키 (손쉬운 사용 권한 없이 동작)
final class HotKey {
    private var ref: EventHotKeyRef?
    private static var action: (() -> Void)?

    init(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        HotKey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKey.action?() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x4C454146), id: 1)   // 'LEAF'
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &ref)
    }
}


// MARK: - 발표·화면 공유 감지

/// 창 목록(이름은 보지 않고 위치·층·주인 앱만)으로 발표·전체화면·화면 공유를, 디스플레이 설정으로 미러링을 알아챈다. 화면 기록 권한이 필요 없다
enum PresentationDetector {
    /// 화면 공유 중에 화면 전체를 테두리로 덮는 앱들
    static let sharingApps = ["zoom.us", "Microsoft Teams", "Slack", "Webex", "Cisco Webex Meetings", "Discord", "Around", "Tuple", "Pop"]
    /// 늘 화면 전체를 덮는 시스템 창은 빼고 본다
    static let systemOwners: Set<String> = ["Window Server", "Dock", "WindowManager", "Control Center", "Notification Center",
                                            "SystemUIServer", "Spotlight", "loginwindow", "screencaptureui", "TextInputMenuAgent"]

    /// topInset: 노치 줄 높이. 노치 있는 MacBook 에선 전체화면 창이 노치 아래부터 화면 끝까지만 덮는다
    static func isPresenting(windows: [[String: Any]], screen: CGRect, topInset: CGFloat = 0, ownPID: pid_t, frontPID: pid_t?) -> Bool {
        let belowNotch = CGRect(x: screen.minX, y: screen.minY + topInset, width: screen.width, height: screen.height - topInset)
        func covers(_ b: CGRect, _ area: CGRect) -> Bool {
            abs(b.minX - area.minX) <= 2 && abs(b.minY - area.minY) <= 2 && abs(b.width - area.width) <= 2 && abs(b.height - area.height) <= 2
        }
        for w in windows {
            guard let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != ownPID,
                  let owner = w[kCGWindowOwnerName as String] as? String, !systemOwners.contains(owner),
                  let layer = (w[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            let alpha = (w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            guard alpha > 0, covers(bounds, screen) || (topInset > 0 && covers(bounds, belowNotch)) else { continue }
            if layer == 0, pid == frontPID { return true }                               // 전체화면 앱·발표·영상
            if layer > 0, sharingApps.contains(where: { owner.hasPrefix($0) }) { return true }   // 화면 공유 테두리
        }
        return false
    }

    /// 잎새가 있는 화면을 CG 좌표(왼쪽 위 원점)로
    static func cgFrame(of screen: NSScreen) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let f = screen.frame
        return CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height)
    }

    /// 화면 미러링 중인지: 프로젝터·TV에 HDMI 로 같은 화면을 띄우거나 AirPlay 로 미러링하면 그 화면이 미러 묶음에 든다
    static func isMirrored(_ screen: NSScreen) -> Bool {
        guard let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else { return false }
        return CGDisplayIsInMirrorSet(id) != 0
    }

    static func check(petCenter: CGPoint) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(petCenter) }) ?? NSScreen.main,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        if isMirrored(screen) { return true }
        return isPresenting(windows: list, screen: cgFrame(of: screen), topInset: screen.safeAreaInsets.top,
                            ownPID: ProcessInfo.processInfo.processIdentifier,
                            frontPID: NSWorkspace.shared.frontmostApplication?.processIdentifier)
    }
}

// MARK: - 슬랙 배지 (Dock)

/// Dock 의 슬랙 아이콘 배지를 손쉬운 사용 API 로 읽는다 (권한 필요)
enum SlackBadge {
    static var trusted: Bool { AXIsProcessTrusted() }

    static func askPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// nil: 슬랙이 없거나 배지 없음, "": 점만, "3": 숫자
    static func read() -> String? {
        guard trusted, NSRunningApplication.runningApplications(withBundleIdentifier: "com.tinyspeck.slackmacgap").first != nil,
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        for list in children(app) where role(list) == kAXListRole as String {
            for item in children(list) {
                var title: CFTypeRef?
                AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &title)
                guard (title as? String) == "Slack" else { continue }
                var label: CFTypeRef?
                AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &label)
                guard let text = label as? String else { return nil }
                return text.allSatisfy(\.isNumber) ? text : ""
            }
        }
        return nil
    }

    private static func children(_ e: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &value)
        return value as? [AXUIElement] ?? []
    }
    private static func role(_ e: AXUIElement) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &value)
        return value as? String
    }
}

// MARK: - 배터리·CPU

enum PowerMeter {
    /// 내장 배터리 (데스크톱 맥이면 nil)
    static func battery() -> (level: Int, onAC: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (cur * 100 / max, d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

/// 직전 측정 이후 CPU 사용률 (0…1)
final class CPUMeter {
    private var last: [UInt32]?

    func sample() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let now = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]   // user, system, idle, nice
        defer { last = now }
        guard let last else { return nil }
        let d = zip(now, last).map { Double($0 &- $1) }
        let total = d.reduce(0, +)
        return total > 0 ? 1 - d[2] / total : nil
    }
}

// MARK: - leaf 명령 (터미널·Claude Code)

/// `leaf say|done|fail "말"`, `leaf run 명령…` — 실행 중인 잎새에게 알림을 보낸다
enum LeafCLI {
    static let notification = Notification.Name("local.desktoppet.lastleaf.say")
    static let commands: Set<String> = ["say", "done", "fail", "run", "help", "-h", "--help"]

    static func post(_ kind: String, _ text: String) {
        let payload = (try? JSONSerialization.data(withJSONObject: ["kind": kind, "text": text])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        DistributedNotificationCenter.default().postNotificationName(notification, object: payload, userInfo: nil, deliverImmediately: true)
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    }

    static func decode(_ object: Any?) -> (kind: String, text: String)? {
        guard let s = object as? String, let data = s.data(using: .utf8),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: String], let kind = d["kind"] else { return nil }
        return (kind, d["text"] ?? "")
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        return s < 60 ? "\(s)초" : s % 60 == 0 ? "\(s / 60)분" : "\(s / 60)분 \(s % 60)초"
    }

    static func run(_ args: [String]) -> Int32 {
        let cmd = args.first ?? "help"
        let rest = Array(args.dropFirst())
        switch cmd {
        case "say", "done", "fail":
            post(cmd, rest.joined(separator: " "))
            return 0
        case "run":
            guard !rest.isEmpty else { print("사용법: leaf run <명령> [인자…]"); return 2 }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            p.arguments = rest
            let start = Date()
            do { try p.run() } catch { print("실행 못 함: \(error.localizedDescription)"); post("fail", "\(rest[0]) 실행 못 함"); return 127 }
            p.waitUntilExit()
            let took = duration(Date().timeIntervalSince(start))
            let name = rest.prefix(3).joined(separator: " ")
            if p.terminationStatus == 0 {
                post("done", "\(name) 끝 (\(took))")
            } else {
                post("fail", "\(name) 실패 (코드 \(p.terminationStatus), \(took))")
            }
            return p.terminationStatus
        default:
            print("""
            잎새에게 알리기
              leaf say  "말"        말풍선으로 말하기
              leaf done "말"        ✅ 끝났다고 기뻐하기
              leaf fail "말"        ❌ 실패했다고 시무룩
              leaf run  명령 …      명령을 실행하고 끝나면 성공/실패와 걸린 시간을 알려 주기
            """)
            return 0
        }
    }
}

// MARK: - 앱

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var pet: Pet!
    var statusItem: NSStatusItem!
    var sleepItem: NSMenuItem!
    var termSource: DispatchSourceSignal?
    var nextMeetingItem: NSMenuItem!
    var paydayItem: NSMenuItem!
    var todayItem: NSMenuItem!
    var workItem: NSMenuItem!
    var focusItem: NSMenuItem!
    var hideItem: NSMenuItem!
    var growthItem: NSMenuItem!
    var waterItem: NSMenuItem!
    var hotKey: HotKey?
    // 하위 메뉴는 내 화분(돌보기) 하나. 메뉴를 열 때마다 새로 채운다. 나머지 설정은 설정 창에서
    let potMenu = NSMenu()
    lazy var settings = SettingsModel(app: self)
    var settingsWindow: NSWindow?
    var dexWindow: NSWindow?
    var uninstalling = false   // 지우는 중이면 끌 때 상태를 다시 저장하지 않는다
    let meetings = MeetingWatcher()
    let weather = WeatherService()
    let cpu = CPUMeter()
    var cpuBusyCount = 0
    var monitorTimer: Timer?
    let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        pet = Pet()

        let menu = buildMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🌿"
        statusItem.menu = menu
        pet.menu = menu

        // launchctl·pkill 의 SIGTERM 으로 꺼질 때도 저장
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        termSource = source

        meetings.onAlert = { [weak self] event in
            guard self?.pet.offDuty == false else { return }   // 쉬는 날·출근 모드 끔이면 회의 알림도 쉰다
            self?.pet.announceMeeting(title: event.title ?? "회의", start: event.startDate)
        }
        meetings.hidden = pet.look.calendarsOff
        meetings.leadMinutes = { [weak self] in self?.pet.look.meetingLead ?? 5 }
        meetings.start()
        LegacyTokens.purge()
        // DMG 로 처음 깔았으면 로그인할 때 같이 켜지게 해 둔다 (설정에서 끌 수 있다)
        if !pet.look.loginSetUp, Bundle.main.bundleIdentifier != nil {
            pet.look.loginSetUp = true
            pet.look.save()
            if !LoginLaunch.viaAgent, LoginLaunch.available, LoginLaunch.set(true) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                    self?.pet.say("🚀 Mac을 켜면 저도 같이 켜질게요\n(⚙️ 설정에서 끌 수 있어요)", duration: 7)
                }
            }
        }
        pet.todaySchedule = { [weak self] in self?.meetings.todayRemaining() }
        pet.onHiddenAlert = { [weak self] alerted in
            self?.statusItem.button?.title = alerted ? "🌿📅" : "🌿"
        }

        // 예전 '서울'(시청 기준)을 고른 사람은 '서울 강남'으로 옮긴다
        if pet.look.city == "서울", let p = WeatherService.presets.first(where: { $0.name == "서울 강남" }) {
            pet.look.city = p.name
            pet.look.lat = p.lat
            pet.look.lon = p.lon
            pet.look.save()
        }
        weather.lat = pet.look.lat
        weather.lon = pet.look.lon
        weather.onUpdate = { [weak self] w in
            guard let self else { return }
            self.pet.weatherNow = w
            self.pet.updateScene(Date())
        }
        weather.start()

        // 발표 감지는 잎새가 1초마다 묻는다
        pet.presenting = { [weak self] in
            guard let self else { return false }
            let p = self.pet!
            return PresentationDetector.check(petCenter: p.petCenter)
        }
        // leaf 명령 받기
        DistributedNotificationCenter.default().addObserver(forName: LeafCLI.notification, object: nil, queue: .main) { [weak self] note in
            guard let msg = LeafCLI.decode(note.object) else { return }
            self?.pet.external(kind: msg.kind, text: msg.text)
        }
        // 슬랙·배터리·CPU 는 5초마다
        monitor()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.monitor() }
        RunLoop.main.add(t, forMode: .common)
        monitorTimer = t

        // ⌥⌘L: 어디서든 숨기기/보이기
        hotKey = HotKey(keyCode: kVK_ANSI_L, modifiers: cmdKey | optionKey) { [weak self] in self?.toggleHidden() }
    }

    /// 메뉴바 메뉴: 상태 한 줄 → 자주 하는 일 → 일정 → 내 화분 · 설정 창 → 종료
    func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false   // 상태 줄·'다음 회의' 줄을 직접 켜고 끈다
        growthItem = menu.addItem(withTitle: "🌱", action: nil, keyEquivalent: "")
        growthItem.isEnabled = false    // 지금 식물 상태 (누를 수 없음)
        waterItem = menu.addItem(withTitle: "💧 물 주기", action: #selector(feed), keyEquivalent: "f")
        waterItem.target = self
        sleepItem = menu.addItem(withTitle: "💤 재우기", action: #selector(toggleSleep), keyEquivalent: "s")
        sleepItem.target = self
        menu.addItem(withTitle: "✨ 이리 와!", action: #selector(comeHere), keyEquivalent: "").target = self
        hideItem = menu.addItem(withTitle: "🙈 잠깐 숨기기 (⌥⌘L)", action: #selector(toggleHidden), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(.separator())
        focusItem = menu.addItem(withTitle: "🎯 집중 25분", action: #selector(toggleFocus), keyEquivalent: "")
        focusItem.target = self
        workItem = menu.addItem(withTitle: "💼 출근 모드", action: #selector(toggleWork), keyEquivalent: "")
        workItem.target = self
        todayItem = menu.addItem(withTitle: "📋 오늘 일정 보기 (더블클릭)", action: #selector(showToday), keyEquivalent: "")
        todayItem.target = self
        nextMeetingItem = menu.addItem(withTitle: "📅 다음 회의", action: #selector(openCalendarSettings), keyEquivalent: "")
        nextMeetingItem.target = self
        paydayItem = menu.addItem(withTitle: "💰 월급날", action: nil, keyEquivalent: "")
        paydayItem.isEnabled = false
        menu.addItem(.separator())
        potMenu.autoenablesItems = false
        menu.addItem(withTitle: "🪴 내 화분", action: nil, keyEquivalent: "").submenu = potMenu
        menu.addItem(withTitle: "⚙️ 설정…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "잎새 보내기 (종료)", action: #selector(quit), keyEquivalent: "q").target = self
        return menu
    }

    func monitor() {
        pet.updateSlack(pet.look.slackOn && pet.look.workOn ? SlackBadge.read() : nil)
        pet.updateBattery(PowerMeter.battery())
        // CPU 가 85% 넘게 10초 이상 이어지면 바쁘다
        if let use = cpu.sample() {
            cpuBusyCount = use > 0.85 ? cpuBusyCount + 1 : 0
            pet.cpuBusy = cpuBusyCount >= 2
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        sleepItem.title = pet.state == .sleeping ? "☀️ 깨우기" : "💤 재우기"
        hideItem.title = pet.isHidden ? "🌿 다시 보이기 (⌥⌘L)" : "🙈 잠깐 숨기기 (⌥⌘L)"
        if let left = pet.focusMinutesLeft {
            focusItem.title = "🎯 집중 끝내기 (\(left)분 남음)"
        } else {
            let m = Pet.focusStep(pet.look.focusMinutes)
            focusItem.title = "🎯 집중 \(m)분 · 끝나면 ☀️ 햇빛 \(m / 25)개"
        }
        growthItem.title = AppDelegate.growthLine(pet.growth)
        waterItem.title = AppDelegate.waterTitle(hunger: pet.hunger, rate: pet.growth.species.thirstRate,
                                                 restDay: pet.restDay, neglect: pet.growth.neglect)
        rebuildPotMenu()
        workItem.state = pet.look.workOn ? .on : .off
        todayItem.isHidden = !pet.look.workOn
        nextMeetingItem.isHidden = !pet.look.workOn
        let payLeft = pet.look.daysToPayday(from: pet.clock())
        paydayItem.isHidden = payLeft == nil
        paydayItem.title = AppDelegate.paydayLine(payLeft ?? 0)
        if !meetings.authorized {
            nextMeetingItem.title = "📅 캘린더 접근 허용하기…"
            nextMeetingItem.isEnabled = true
        } else if let next = meetings.upcoming(within: 12 * 3600).first {
            nextMeetingItem.title = "📅 다음 회의 \(timeFormat.string(from: next.startDate)) \(next.title ?? "")"
            nextMeetingItem.isEnabled = false
        } else {
            nextMeetingItem.title = "📅 12시간 안에 회의 없음"
            nextMeetingItem.isEnabled = false
        }
    }

    /// "💰 오늘은 월급날!" · "💰 월급까지 D-5"
    static func paydayLine(_ days: Int) -> String { days == 0 ? "💰 오늘은 월급날!" : "💰 월급까지 D-\(days)" }

    /// "약 20분" · "약 3시간" · "약 2일"
    static func roughly(_ secs: Double) -> String {
        let mins = max(1, Int((secs / 60).rounded()))
        if mins >= 36 * 60 { return "약 \(Int((Double(mins) / 1440).rounded()))일" }
        if mins >= 60 { return "약 \(Int((Double(mins) / 60).rounded()))시간" }
        return "약 \(mins)분"
    }

    /// 물 주기 메뉴 줄: 남은 물 게이지와 지금 상태, 다음 단계까지 남은 시간
    static func waterTitle(hunger: CGFloat, rate: CGFloat, restDay: Bool, neglect: TimeInterval) -> String {
        let h = min(1, max(0, hunger))
        let filled = Int(((1 - h) * 5).rounded(.up))
        let gauge = String(repeating: "▰", count: filled) + String(repeating: "▱", count: 5 - filled)
        let perSec = Double(Config.hungerPerSecond * max(rate, 0.01))
        let until = { (level: CGFloat) in roughly(Double(level - h) / perSec) }
        let state: String
        if h >= 1 {
            let leafIn = Config.neglectPerLeaf - neglect.truncatingRemainder(dividingBy: Config.neglectPerLeaf)
            state = (neglect > 0 ? "🥀 시들고 있어요!" : "🏜️ 바싹 말랐어요!") + " · \(roughly(leafIn)) 뒤 잎이 져요"
        } else if h > 0.75 {
            state = "🥵 목말라요" + (restDay ? "" : " · \(until(1)) 뒤 바싹 마름")
        } else if restDay {
            state = "☕ 쉬는 날이라 목마르지 않아요"
        } else if h >= 0.5 {
            state = "조금 말랐어요 · \(until(0.75)) 뒤 목마름"
        } else {
            state = "촉촉해요 · \(until(0.75)) 뒤 목마름"
        }
        return "💧 물 주기 · \(gauge) \(state)"
    }

    /// growthLine 에 보여 줄, 쉬고 있는 원래 식물 (꺼낸 도감 꽃이 있을 때)
    static var keptForLine: Growth? { (NSApp.delegate as? AppDelegate)?.pet?.kept }

    /// "🌵 선인장 2대째 · 가지 4개 · 🌸 · 🧺 열매 2 · 연속 5일 · ☀️ 집중 1/4 · 💧 과습"
    static func growthLine(_ g: Growth) -> String {
        var parts = ["\(g.emoji) \(g.title)\(g.generation > 1 ? " \(g.generation)대째" : "")"]
        let branchy = g.species == .cactus || g.species.isBonsai
        parts.append("\(branchy ? "가지" : "잎") \(g.leaves)\(branchy ? "개" : "장")")
        if g.isBud { parts.append("✨ 꽃봉오리") } else if g.flower { parts.append("🌸") }
        if let k = AppDelegate.keptForLine { parts.append("🌱 \(k.title) 쉬는 중") }
        if g.species == .sprout, g.bloom == nil, !g.flower {   // 꽃봉오리까지 물 준 날: 5일이면 꽃봉오리
            parts.append("🌼 꽃봉오리까지 \(g.budDays)/5")
        }
        if g.fruit > 0 { parts.append("🧺 열매 \(g.fruit)") }
        parts.append("연속 \(g.streak)일")
        let sproutSunDone = g.species == .sprout && g.bloom == nil && !g.flower && !g.canSunBoost(today: Pet.dayFormat.string(from: Date()))
        parts.append(sproutSunDone ? "☀️ 오늘 앞당김 끝" : "☀️ 집중 \(g.sun % 4)/4")
        if g.soggy >= 0.4 { parts.append("💧 과습") }
        return parts.joined(separator: " · ")
    }

    /// 내 화분: 열매 따기 · 새로 심기 → 다른 식물 키우기 (식물 목록은 하위 메뉴)
    func rebuildPotMenu() {
        potMenu.removeAllItems()
        let g = pet.growth
        if let k = pet.kept {
            potMenu.addItem(withTitle: "🌱 키우던 \(k.emoji) \(k.title)\(Korean.hasBatchim(k.title) ? "으로" : "로") 돌아가기 · \(g.title)\(Korean.hasBatchim(g.title) ? "은" : "는") 도감에 그대로",
                            action: #selector(restoreKept), keyEquivalent: "").target = self
            potMenu.addItem(.separator())
        }
        if g.isBud {
            potMenu.addItem(withTitle: "✨ 진화하기 · 꽃봉오리가 터질 것 같아요", action: #selector(evolve), keyEquivalent: "").target = self
            potMenu.addItem(.separator())
        }
        let fruit = potMenu.addItem(withTitle: g.fruit > 0 ? "🧺 열매 따기 · \(g.fruit)개 (잎새를 눌러도 돼요)" : "🧺 딸 열매 없음",
                                    action: #selector(harvest), keyEquivalent: "")
        fruit.target = self
        fruit.isEnabled = g.fruit > 0
        let sproutBud = g.species == .sprout && g.bloom == nil && !g.flower
        let sunNext = sproutBud ? (g.canSunBoost(today: pet.dayString(Date())) ? "4개 모이면 꽃봉오리가 하루 당겨져요" : "오늘은 다 당겼어요 (키만 커요)")
            : g.leaves < 5 ? "4개 모이면 새 잎" : !g.flower && g.species != .sprout ? "4개 모이면 꽃" : "많이 받을수록 키가 커요"
        let sunInfo = potMenu.addItem(withTitle: "☀️ 햇빛 \(g.sun % 4)/4 · 집중 25분마다 하나, \(sunNext)",
                                      action: nil, keyEquivalent: "")
        sunInfo.isEnabled = false
        let sow = potMenu.addItem(withTitle: g.canReplant ? "🌱 새로 심기 · \(g.generation + 1)대째를 처음부터" : "🌱 새로 심기 · 진화하고 나면 할 수 있어요",
                                  action: #selector(replant), keyEquivalent: "")
        sow.target = self
        sow.isEnabled = g.canReplant && pet.kept == nil
        if pet.kept != nil { sow.title = "🌱 새로 심기는 키우던 식물로 돌아가서" }
        potMenu.addItem(.separator())

        let speciesMenu = NSMenu()
        speciesMenu.autoenablesItems = false
        let cur = pet.kept ?? g   // 도감 꽃을 꺼내 둔 동안은 쉬고 있는 원래 식물 기준
        for s in Species.allCases {
            let kept = s == cur.species ? cur : pet.garden[s.rawValue]
            let note = kept.map { "잎 \($0.leaves) · 연속 \($0.streak)일" } ?? "새로 심기"
            let item = speciesMenu.addItem(withTitle: "\(s.emoji) \(s.title) — \(s.intro) (\(note))", action: #selector(chooseSpecies(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = s.rawValue
            item.state = s == cur.species ? .on : .off
        }
        potMenu.addItem(withTitle: "🌱 다른 식물 키우기 · 지금 \(g.emoji) \(g.title)", action: nil, keyEquivalent: "").submenu = speciesMenu
        potMenu.addItem(withTitle: "📖 새싹 도감 · \(Dex.countLine(Dex.load()))…", action: #selector(openDex), keyEquivalent: "").target = self
    }

    /// 지금 키우는 식물의 철 모습을 고정하거나(봄·여름·가을·겨울) 시간 따라가기로 되돌린다
    func lockSeason(_ season: Season?) {
        pet.growth.pinnedSeason = season
        pet.saveState()
        pet.say(season.map { "\($0.label) 모습으로 있을게요" } ?? "🕰 계절 따라 모습을 바꿀게요", duration: 5)
    }

    /// 지금 키우는 식물의 이름표 이름. 화분마다 따로 저장돼 다른 식물로 바꿔도 각자 이름을 지닌다
    @objc func setTagName() {
        let g = pet.growth
        guard let text = ask("이름표 이름", "\(g.species.emoji) \(g.species.title)에게 붙일 이름이에요. \(Growth.nameLimit)자까지, 비워 두면 '\(Growth.defaultName)'로 돌아가요.",
                             value: g.name ?? "", placeholder: Growth.defaultName) else { return }
        pet.growth.name = Growth.cleanName(text)
        var note = ""
        if !pet.look.has(.nameTag) {
            if pet.look.isUnlocked(.nameTag) {
                pet.look.set(.nameTag, on: true)
            } else {
                note = "\n(이름표 장식이 생기면 보여요)"
            }
        }
        pet.saveState()
        pet.say("🪧 이제 내 이름은 '\(pet.growth.tagName)'!\(note)", duration: 6)
    }

    @objc func chooseSpecies(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let s = Species(rawValue: raw) else { return }
        pet.switchSpecies(s)
    }
    /// 도감 꽃으로 화분을 바꾸거나 (nil 이면) 키우던 식물로 돌아간다
    func showBloom(_ b: Bloom?) {
        if let b { pet.showBloom(b) } else { pet.restoreKept() }
        settings.refresh()
    }
    @objc func restoreKept() { showBloom(nil) }

    func choosePot(_ d: PotDesign) {
        pet.growth.pot = d
        pet.saveState()
        pet.say("🏺 \(d.name)\(Korean.hasBatchim(d.name) ? "으로" : "로") 바꿨어요!", duration: 5)
    }
    @objc func harvest() { pet.harvestFruit() }
    @objc func evolve() { pet.evolve() }
    @objc func replant() {
        let g = pet.growth
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "\(g.species.withObject) 새로 심을까요?"
        let growText = g.species == .sprout
            ? "새 새싹은 물을 5일 받으면 꽃봉오리가 맺혀요. 무슨 꽃이 필지는 진화해 봐야 알아요 "
                + (Bloom.normal.allSatisfy { Dex.load()[$0.rawValue] != nil } ? "(도감을 다 모아서 이제 모든 꽃이 다시 나와요)." : "(도감에 있는 꽃은 안 나와요).")
            : "잎이 다 차고 연속 \(g.bloomAt)일 물을 주면 꽃이 펴요."
        let fruitText = g.fruit > 0 ? " 달린 열매 \(g.fruit)개는 따서 담아 둘게요." : ""
        alert.informativeText = "\(g.generation + 1)대째가 같은 화분에서 처음부터 자라요. 잎·꽃·연속 기록은 새로 시작하고, 이름·화분·도감은 그대로예요.\(fruitText)\n\n\(growText)"
        alert.addButton(withTitle: "새로 심기")
        alert.addButton(withTitle: "취소")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        pet.replant()
    }

    /// "12월 24일 ~ 12월 31일" (하루면 "12월 24일"). 이미 끝난 휴가는 없는 것으로 본다
    func vacationLabel(_ look: Look) -> String? {
        guard let (s, e) = look.activeVacation(today: pet.dayString(pet.clock())) else { return nil }
        let md = { (d: String) in self.birthdayLabel(String(d.suffix(5))) ?? d }
        return s == e ? md(s) : "\(md(s)) ~ \(md(e))"
    }

    func birthdayLabel(_ mmdd: String) -> String? {
        let parts = mmdd.split(separator: "-").compactMap { Int($0) }
        return parts.count == 2 ? "\(parts[0])월 \(parts[1])일" : nil
    }

    func toggleProp(_ p: Prop) {
        let on = !pet.look.has(p)
        pet.look.set(p, on: on)
        pet.look.save()
        if on { pet.say("\(p.title) 어때요?") }
    }
    @objc func toggleDecor() {
        pet.look.decorOn.toggle()
        pet.look.save()
        pet.say(pet.look.decorOn ? "계절·날씨에 맞춰 꾸밀게요" : "꾸밈 없이 있을게요")
    }
    /// 날씨·배경 그림만 끄고 켜기 (계절·기념일 꾸밈과 날씨 알림은 그대로)
    @objc func toggleSky() {
        pet.look.skyOn.toggle()
        pet.look.save()
        if !pet.look.skyOn { pet.particles.removeAll { Particle.weather.contains($0.text) } }
        pet.say(pet.look.skyOn ? "비·눈·하늘도 같이 그릴게요" : "날씨·배경은 그리지 않을게요\n(날씨 알림은 계속 해요)")
    }
    /// 잎새 창 전체(식물·화분·말풍선)를 반투명하게
    func setOpacity(_ v: Double) {
        pet.look.opacity = Look.clampOpacity(v)
        pet.look.save()
        pet.window.alphaValue = CGFloat(pet.look.opacity)
    }

    func setSize(_ v: Double) {
        pet.setSize(v)
        pet.look.save()
    }
    @objc func toggleDodge() {
        pet.look.dodgeOn.toggle()
        pet.look.save()
        pet.say(pet.look.dodgeOn ? "마우스가 오면 비켜 줄게요\n(⌥ 누르면 만질 수 있어요)" : "이제 안 비키고 있을게요")
    }
    func setHome(_ h: Look.Home) {
        guard h != pet.look.home else { return }
        pet.setHome(h)
        pet.look.save()
    }
    func moveToScreen(_ i: Int) {
        let screens = NSScreen.screens
        guard screens.indices.contains(i) else { return }
        pet.move(to: screens[i], frac: nil)
        pet.rememberScreen()
        pet.look.save()
        pet.say("여기서 지낼게요!")
    }

    @objc func toggleAntics() {
        pet.look.anticsOn.toggle()
        pet.look.save()
        if !pet.look.anticsOn { pet.antic = nil }
        pet.say(pet.look.anticsOn ? "가끔 혼자 놀게요" : "얌전히 있을게요")
    }

    /// 한 줄 입력 창. 취소하면 nil
    func ask(_ title: String, _ info: String, value: String, placeholder: String) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = info
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = value
        field.placeholderString = placeholder
        alert.accessoryView = field
        alert.addButton(withTitle: "확인")
        alert.addButton(withTitle: "취소")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func clearCity() {
        pet.look.city = nil; pet.look.lat = nil; pet.look.lon = nil
        pet.look.save()
        weather.lat = nil; weather.lon = nil
        pet.weatherNow = nil
        pet.updateScene(Date())
        pet.say("날씨 반영을 껐어요")
        settings.refresh()
    }
    func applyCity(_ p: WeatherService.Place) {
        pet.look.city = p.name
        pet.look.lat = p.lat
        pet.look.lon = p.lon
        pet.look.save()
        weather.lat = p.lat
        weather.lon = p.lon
        weather.fetch()
        pet.say("🌦 \(p.name) 날씨에 맞출게요")
        settings.refresh()
    }
    /// 목록에 없는 곳: 이름으로 찾는다 (예: 안동, 김해시)
    @objc func setCity() {
        guard let name = ask("날씨를 볼 지역", "목록에 없는 도시 이름을 적어 주세요.\n날씨는 open-meteo.com 에서 도시 단위로 받아 와요.",
                             value: "", placeholder: "예: 안동") else { return }
        if name.isEmpty { return }
        WeatherService.geocode(name) { [weak self] hit in
            guard let self else { return }
            guard let hit else { self.pet.say("'\(name)'을(를) 못 찾았어요 🤔\n시·군 이름으로 적어 볼래요?"); return }
            self.applyCity((hit.name.isEmpty ? name : hit.name, hit.lat, hit.lon))
        }
    }

    @objc func setBirthday() {
        guard let text = ask("생일", "월-일로 적어 주세요. 비워 두고 확인하면 지워요.",
                             value: pet.look.birthday ?? "", placeholder: "예: 03-14") else { return }
        if text.isEmpty {
            pet.look.birthday = nil
            pet.look.save()
            pet.say("생일을 지웠어요")
            return
        }
        guard let mmdd = AppDelegate.parseBirthday(text) else {
            pet.say("월-일로 적어 주세요\n(예: 03-14)")
            return
        }
        pet.look.birthday = mmdd
        pet.look.save()
        pet.updateScene(Date())
        pet.say("🎂 \(birthdayLabel(mmdd) ?? mmdd), 기억할게요!")
    }

    /// 월급날 정하기: 1~31일, 0이면 말일, 음수면 지운다
    func setPayday(_ v: Int) {
        pet.look.payday = (0...31).contains(v) ? v : nil
        pet.look.save()
        pet.updateScene(pet.clock())
        guard let day = pet.look.payday else { pet.say("월급날을 지웠어요"); return }
        let left = pet.look.daysToPayday(from: pet.clock()) ?? 0
        pet.say("💰 매달 \(AppDelegate.paydayLabel(day)), 기억할게요!\n\(left == 0 ? "마침 오늘이에요!" : "D-\(left)")", duration: 6)
    }

    static func paydayLabel(_ day: Int) -> String { day == 0 ? "말일" : "\(day)일" }

    @objc func toggleWeekendOff() {
        pet.look.weekendOff.toggle()
        pet.look.save()
        pet.updateScene(pet.clock())
        pet.say(pet.look.weekendOff ? "☕ 주말엔 같이 쉬어요\n연속 기록도 안 끊겨요" : "주말에도 같이 있을게요", duration: 6)
    }

    @objc func setOffWork() {
        guard let text = ask("퇴근 시간", "24시간제로 적어 주세요. 비워 두면 17:00으로 돌아가요.\n10분 전에 알려 주고, 그 시각에 퇴근 인사를 해요.",
                             value: AppDelegate.clockLabel(pet.look.offWork), placeholder: "예: 18:30") else { return }
        let minutes = text.isEmpty ? Config.offWorkDefault : AppDelegate.parseClock(text)
        guard let minutes else {
            pet.say("24시간제로 적어 주세요\n(예: 18:30)", duration: 6)
            return
        }
        pet.look.offWork = minutes
        pet.look.save()
        // 바꾼 시각이 오늘 아직 안 지났으면 오늘도 다시 알려 준다
        let now = pet.clock()
        let nowMin = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        if nowMin < minutes - 10 { pet.leaveSoonDay = nil }
        if nowMin < minutes { pet.lastGreetDay = nil }
        pet.say("🎒 \(AppDelegate.clockLabel(minutes)) 퇴근,\n10분 전에 알려 줄게요", duration: 6)
    }

    /// 1050 → "17:30"
    static func clockLabel(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }

    /// "18", "18:30", "18시 30분", "1830", "6:30pm"/"오후 6시 30분" → 자정부터 분
    static func parseClock(_ text: String) -> Int? {
        let n = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        var h: Int, m: Int
        switch n.count {
        case 1 where text.filter(\.isNumber).count >= 3: h = n[0] / 100; m = n[0] % 100
        case 1: h = n[0]; m = 0
        case 2: h = n[0]; m = n[1]
        default: return nil
        }
        let lower = text.lowercased()
        if (lower.contains("pm") || text.contains("오후")), h < 12 { h += 12 }
        if (lower.contains("am") || text.contains("오전")), h == 12 { h = 0 }
        guard (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        return h * 60 + m
    }

    @objc func setVacation() {
        let current = pet.look.activeVacation(today: pet.dayString(pet.clock())).map { "\($0.start.suffix(5)) ~ \($0.end.suffix(5))" } ?? ""
        guard let text = ask("휴가 기간", "첫날 ~ 마지막 날을 적어 주세요. 비워 두고 확인하면 지워요.\n휴가 중엔 목마르지 않고, 연속 물 주기도 끊기지 않아요.\n회의·스트레칭·물·시각 알림도 쉬어요.",
                             value: current, placeholder: "예: 12-24 ~ 12-31") else { return }
        if text.isEmpty {
            pet.look.vacationStart = nil
            pet.look.vacationEnd = nil
            pet.look.save()
            pet.updateScene(pet.clock())
            pet.say("휴가를 지웠어요")
            return
        }
        guard let range = AppDelegate.parseVacation(text, today: pet.clock()) else {
            pet.say("첫날 ~ 마지막 날로 적어 주세요\n(예: 12-24 ~ 12-31)", duration: 6)
            return
        }
        pet.look.vacationStart = range.start
        pet.look.vacationEnd = range.end
        pet.look.vacationNote = nil
        pet.look.save()
        pet.updateScene(pet.clock())
        pet.say("🏖 \(vacationLabel(pet.look) ?? "") 휴가,\n기억할게요!", duration: 6)
    }

    /// "12-24 ~ 12-31", "12/24-1/2", "12-24 ~ 31", "12-24"(하루), "2026-12-24 ~ 2027-01-02" → ("yyyy-MM-dd", "yyyy-MM-dd")
    /// 연도가 없으면 올해로 보고, 끝이 첫날보다 앞이면 끝을 다음 해로, 이미 지난 기간이면 둘 다 다음 해로 넘긴다
    static func parseVacation(_ text: String, today: Date, cal: Calendar = .current) -> (start: String, end: String)? {
        let n = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let year = cal.component(.year, from: today)
        var a: DateComponents, b: DateComponents
        var hasYear = false
        switch n.count {
        case 2: a = DateComponents(year: year, month: n[0], day: n[1]); b = a
        case 3: a = DateComponents(year: year, month: n[0], day: n[1]); b = DateComponents(year: year, month: n[0], day: n[2])
        case 4: a = DateComponents(year: year, month: n[0], day: n[1]); b = DateComponents(year: year, month: n[2], day: n[3])
        case 6: a = DateComponents(year: n[0], month: n[1], day: n[2]); b = DateComponents(year: n[3], month: n[4], day: n[5]); hasYear = true
        default: return nil
        }
        func valid(_ c: DateComponents) -> Date? {
            guard let d = cal.date(from: c) else { return nil }
            let back = cal.dateComponents([.year, .month, .day], from: d)
            return back.year == c.year && back.month == c.month && back.day == c.day ? d : nil
        }
        func shift(_ c: inout DateComponents) { c.year = (c.year ?? year) + 1 }
        guard var s = valid(a), var e = valid(b) else { return nil }
        if !hasYear {
            if e < s { shift(&b); guard let e2 = valid(b) else { return nil }; e = e2 }
            if e < cal.startOfDay(for: today) {
                shift(&a); shift(&b)
                guard let s2 = valid(a), let e2 = valid(b) else { return nil }
                s = s2; e = e2
            }
        }
        guard s <= e, let days = cal.dateComponents([.day], from: s, to: e).day, days < 366 else { return nil }
        return (Pet.dayFormat.string(from: s), Pet.dayFormat.string(from: e))
    }

    /// "3-14", "03/14", "3월 14일", "0314" → "03-14"
    static func parseBirthday(_ text: String) -> String? {
        let nums = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        var m: Int, d: Int
        if nums.count == 2 { m = nums[0]; d = nums[1] }
        else if nums.count == 1, text.filter(\.isNumber).count == 4 { m = nums[0] / 100; d = nums[0] % 100 }
        else { return nil }
        let days = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1...12).contains(m), (1...days[m - 1]).contains(d) else { return nil }
        return String(format: "%02d-%02d", m, d)
    }

    @objc func feed() { pet.feed() }
    @objc func toggleSleep() { pet.toggleSleep() }
    @objc func toggleFollow() {
        pet.followMouse.toggle()
        pet.say(pet.followMouse ? "어디 있든 쳐다볼게요 👀" : "가까이 올 때만 볼게요")
        if pet.state == .sleeping { pet.set(.idle, for: 1) }
    }
    @objc func comeHere() { pet.comeHere() }
    @objc func toggleHidden() { pet.toggleHiddenByUser() }
    @objc func toggleLoginLaunch() {
        let want = !LoginLaunch.isOn
        let now = LoginLaunch.set(want)
        if now == want {
            pet.say(now ? "🚀 Mac을 켜면 저도 같이 켜질게요" : "다음부턴 직접 켜 주세요")
        } else {
            pet.say("로그인 항목을 못 바꿨어요\n시스템 설정 › 일반 › 로그인 항목에서 바꿔 주세요")
        }
    }
    @objc func toggleWork() {
        pet.look.workOn.toggle()
        pet.look.save()
        pet.updateSlack(pet.look.slackOn && pet.look.workOn ? SlackBadge.read() : nil)
        if !pet.look.workOn { pet.overtime = nil }
        pet.say(pet.look.workOn ? "💼 출근했어요!\n스트레칭·물·회의·퇴근 챙겨 줄게요" : "🌿 출근 모드 껐어요\n회사 알림 없이 곁에 있을게요", duration: 6)
    }
    @objc func toggleAutoHide() {
        pet.look.autoHideOn.toggle()
        pet.look.save()
        pet.say(pet.look.autoHideOn ? "화면 공유·미러링·전체화면일 땐 숨을게요" : "화면 공유 중에도 있을게요")
    }
    @objc func toggleSlack() {
        if pet.look.slackOn, !SlackBadge.trusted {
            // 켜져 있는데 권한이 없으면 권한부터
            SlackBadge.askPermission()
            pet.say("손쉬운 사용에서 LastLeaf를\n켜 주세요", duration: 8)
            return
        }
        pet.look.slackOn.toggle()
        pet.look.save()
        if pet.look.slackOn, !SlackBadge.trusted { SlackBadge.askPermission() }
        pet.updateSlack(pet.look.slackOn ? SlackBadge.read() : nil)
        pet.say(pet.look.slackOn ? "슬랙 새 메시지를 보여 줄게요" : "슬랙 표시 껐어요")
    }
    @objc func showLeafHelp() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "터미널에서 잎새 부르기"
        alert.informativeText = """
        leaf say "점심 먹자"        말하기
        leaf done "배포 끝"          ✅ 기뻐하기
        leaf fail "테스트 실패"      ❌ 시무룩
        leaf run pnpm build         실행하고 끝나면 알려 주기

        Claude Code 작업이 끝날 때 알리려면 ~/.claude/settings.json 의 Stop 훅에
        leaf done "Claude 작업 끝!" 을 넣으면 돼요.
        """
        alert.addButton(withTitle: "확인")
        alert.runModal()
    }
    @objc func toggleFocus() { pet.focusEnd == nil ? pet.startFocus() : pet.stopFocus() }
    @objc func showToday() { pet.showToday() }
    @objc func toggleStretch() {
        pet.stretchOn.toggle()
        pet.say(pet.stretchOn ? "1시간 넘게 쉬지 않으면 알려 줄게요" : "스트레칭 알림 껐어요")
    }
    /// 시각 알림 간격 고르기 (0 = 끄기)
    func setChime(_ every: Int) {
        if every == 0 {
            pet.chimeOn = false
            pet.say("시각 알림 껐어요")
            return
        }
        pet.chimeOn = true
        pet.look.chimeEvery = every
        pet.look.save()
        pet.say("\(Pet.chimeLabel(every))마다 시각 알려 줄게요")
    }
    /// 집중 길이 고르기 (지금 하고 있는 집중은 그대로, 다음 집중부터)
    func setFocusMinutes(_ m: Int) {
        pet.look.focusMinutes = Pet.focusStep(m)
        pet.look.save()
        pet.say("🎯 이제 \(pet.look.focusMinutes)분씩 집중해요\n25분마다 햇빛을 하나 받아요", duration: 6)
    }

    /// 물 마시기 알림 간격 고르기 (0 = 끄기)
    func setWater(_ every: Int) {
        guard every > 0 else {
            pet.waterOn = false
            pet.say("물 마시기 알림 껐어요")
            return
        }
        pet.waterOn = true
        pet.waterSince = nil
        pet.look.waterEvery = every
        pet.look.save()
        pet.say("🚰 \(Pet.waterLabel(every))마다 물 마시자고 할게요")
    }
    @objc func quit() { NSApp.terminate(nil) }

    // MARK: 설정 창

    /// ⚙️ 설정…: 꾸미기·알림·일과·동작·날씨를 한 화면에서 (하위 메뉴를 몇 단씩 타고 들어가지 않게)
    @objc func openSettings() {
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(model: settings))
            host.sizingOptions = []   // 내용 높이에 창을 맞추지 않고, 창 안에서 스크롤한다
            let w = SettingsWindow(contentViewController: host)
            w.title = "LastLeaf 설정"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 440, height: 360)
            w.setContentSize(NSSize(width: 500, height: 680))
            if !w.setFrameUsingName("LastLeafSettings") { w.center() }
            w.setFrameAutosaveName("LastLeafSettings")
            // 창을 다시 볼 때마다 잎새 쪽에서 바뀐 것(소품이 열림 등)을 반영
            NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: w, queue: .main) { [weak self] _ in
                self?.settings.refresh()
            }
            settingsWindow = w
        }
        settings.refresh()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// 📖 새싹 도감: 진화해서 만난 꽃과 아직 못 만난 꽃(힌트)
    @objc func openDex() {
        let pot = DexPot { [weak self] in (self?.pet.growth.bloom, self?.pet.kept?.title) }
        let found = Dex.load()
        var icons: [String: NSImage] = [:]
        for b in Bloom.allCases where found[b.rawValue] != nil { icons[b.rawValue] = pet.bloomIcon(b) }
        let host = NSHostingController(rootView: DexView(found: found, icons: icons, pot: pot,
                                                         pick: { [weak self] in self?.showBloom($0) }))
        host.sizingOptions = []
        if dexWindow == nil {
            let w = SettingsWindow(contentViewController: host)
            w.title = "새싹 도감"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 420, height: 360)
            w.setContentSize(NSSize(width: 560, height: 640))
            if !w.setFrameUsingName("LastLeafDex") { w.center() }
            w.setFrameAutosaveName("LastLeafDex")
            dexWindow = w
        } else {
            dexWindow?.contentViewController = host   // 열 때마다 새로 만난 꽃을 반영
        }
        NSApp.activate(ignoringOtherApps: true)
        dexWindow?.makeKeyAndOrderFront(nil)
    }

    /// 지우기 확인 창 (체크 상자: 키운 식물과 설정도 지우기)
    func uninstallAlert() -> (NSAlert, NSButton) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "LastLeaf를 지울까요?"
        alert.informativeText = "앱을 휴지통으로 옮기고, 로그인할 때 켜기와 터미널 leaf 명령도 함께 지워요.\n\n키운 식물과 설정을 남겨 두면 다시 설치했을 때 이어서 키울 수 있어요."
        let wipeBox = NSButton(checkboxWithTitle: "키운 식물과 설정도 지우기 (되돌릴 수 없어요)", target: nil, action: nil)
        wipeBox.state = .off
        alert.accessoryView = wipeBox
        let del = alert.addButton(withTitle: "지우기")
        del.hasDestructiveAction = true
        del.keyEquivalent = ""
        alert.addButton(withTitle: "취소").keyEquivalent = "\r"   // 엔터는 취소
        return (alert, wipeBox)
    }

    /// LastLeaf 지우기: 확인을 받고 자동 실행·leaf 명령·권한 기록을 치운 뒤 앱을 휴지통으로 옮기고 끝낸다
    func uninstall() {
        NSApp.activate(ignoringOtherApps: true)
        let (alert, wipeBox) = uninstallAlert()
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let wipe = wipeBox.state == .on
        uninstalling = true
        settingsWindow?.orderOut(nil)
        pet.window.orderOut(nil)
        let result = Uninstaller.run()

        let done = NSAlert()
        done.messageText = result.problems.isEmpty ? "LastLeaf를 지웠어요 🍂" : "거의 다 지웠어요"
        var lines: [String] = []
        if result.trashed { lines.append("앱은 휴지통에 있어요. 휴지통을 비우면 완전히 없어져요.") }
        lines += result.problems
        lines.append(wipe ? "키운 식물과 설정도 지웠어요."
                          : "키운 식물과 설정은 남겨 뒀어요. 나중에 지우려면 터미널에서:\ndefaults delete \(Uninstaller.domain)")
        lines.append("시스템 설정 › 개인정보 보호 및 보안 › 손쉬운 사용 목록에 LastLeaf가 남아 있으면 선택하고 '−'로 빼 주세요.")
        done.informativeText = lines.joined(separator: "\n\n")
        done.addButton(withTitle: "닫기")
        done.runModal()
        // 알림 창이 떠 있는 동안에도 잎새가 상태를 저장할 수 있으니, 저장 상태는 맨 마지막에 지운다
        if wipe { Uninstaller.wipeData() }
        exit(0)
    }

    func setMeetingLead(_ m: Int) {
        pet.look.meetingLead = Look.clampLead(m)
        pet.look.save()
        pet.say("⏱ 회의 \(pet.look.meetingLead)분 전에 알려 줄게요")
        meetings.check()
    }

    func toggleCalendar(_ id: String) {
        if pet.look.calendarsOff.contains(id) { pet.look.calendarsOff.remove(id) } else { pet.look.calendarsOff.insert(id) }
        pet.look.save()
        meetings.hidden = pet.look.calendarsOff
        let on = meetings.eventCalendars().filter { !pet.look.calendarsOff.contains($0.calendarIdentifier) }.count
        pet.say(on == 0 ? "회의 알림을 받을 캘린더가 없어요" : "📅 캘린더 \(on)개의 회의를 알려 줄게요")
    }

    /// 로그인할 때 켜기: install.sh 로 깔았으면 LaunchAgent 가, DMG 로 깔았으면 로그인 항목(SMAppService, macOS 13+)이 맡는다
enum LoginLaunch {
    static let label = "local.desktoppet.lastleaf"
    static var agentPlist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var viaAgent: Bool { FileManager.default.fileExists(atPath: agentPlist.path) }
    static var viaLoginItem: Bool {
        if #available(macOS 13, *) { return SMAppService.mainApp.status == .enabled }
        return false
    }
    static var isOn: Bool { viaAgent || viaLoginItem }
    /// 켜고 끌 수 있는지 (macOS 12 에선 로그인 항목을 앱이 직접 못 넣는다)
    static var available: Bool {
        if #available(macOS 13, *) { return Bundle.main.bundleIdentifier != nil }
        return viaAgent
    }
    /// 바라는 상태로 바꾸고, 바뀐 뒤 상태를 돌려준다
    @discardableResult static func set(_ on: Bool) -> Bool {
        if on {
            guard !isOn else { return true }
            if #available(macOS 13, *) { try? SMAppService.mainApp.register() }
        } else {
            if viaAgent { try? FileManager.default.removeItem(at: agentPlist) }   // 다음 로그인부터 안 켜진다
            if #available(macOS 13, *), viaLoginItem { try? SMAppService.mainApp.unregister() }
        }
        return isOn
    }
}

/// 구글 캘린더는 macOS 인터넷 계정에 구글을 추가하면 캘린더 앱을 거쳐 들어온다 (따로 로그인할 필요 없음)
    @objc func connectGoogleCalendar() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "구글 캘린더 연결하기"
        alert.informativeText = """
        잎새는 Mac 의 캘린더 앱에 있는 일정을 읽어요.
        구글 계정을 Mac 에 추가하면 구글 캘린더도 함께 들어와요.

        1. 열리는 '인터넷 계정' 설정에서 Google 을 눌러 로그인해요.
        2. 캘린더를 켜요.
        3. 잠시 뒤 설정 창의 '회의 알림 캘린더'에 구글 캘린더가 보여요.
           알림 받을 캘린더만 체크해 두세요.
        """
        alert.addButton(withTitle: "인터넷 계정 열기")
        alert.addButton(withTitle: "닫기")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func openCalendarSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !uninstalling else { return }
        pet.saveState()
    }
}

// MARK: - 지우기

/// 앱 안에서 지우기 (uninstall.sh 와 같은 일 + DMG·한 줄 설치본도). 순서: 자동 실행 → leaf 명령 → 권한 기록 → 앱
enum Uninstaller {
    static var domain: String { Bundle.main.bundleIdentifier ?? AppDelegate.LoginLaunch.label }
    static var leafLink: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/leaf")
    }

    static func run() -> (trashed: Bool, problems: [String]) {
        let fm = FileManager.default
        var problems: [String] = []
        // 1. 로그인할 때 켜기 (LaunchAgent·로그인 항목). 지금 떠 있는 잎새는 아래 exit 로 끝난다
        if AppDelegate.LoginLaunch.isOn, AppDelegate.LoginLaunch.set(false) {
            problems.append("로그인 항목을 못 뺐어요. 시스템 설정 › 일반 › 로그인 항목에서 빼 주세요.")
        }
        // 2. leaf 명령: 이 앱을 가리키는 링크일 때만 지운다 (앱을 옮기기 전에 확인)
        if let me = Bundle.main.executableURL?.resolvingSymlinksInPath().path,
           (try? fm.destinationOfSymbolicLink(atPath: leafLink.path)) != nil,
           leafLink.resolvingSymlinksInPath().path == me {
            try? fm.removeItem(at: leafLink)
        }
        // 3. 캘린더 등 권한 기록 (손쉬운 사용은 시스템 쪽 기록이라 남을 수 있다)
        if let id = Bundle.main.bundleIdentifier {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", "All", id]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            if (try? p.run()) != nil { p.waitUntilExit() }
        }
        // 4. 앱을 휴지통으로 (같은 폴더의 예전 이름 앱도)
        let app = Bundle.main.bundleURL
        var trashed = false
        if app.pathExtension == "app" {
            do {
                try fm.trashItem(at: app, resultingItemURL: nil)
                trashed = true
            } catch {
                problems.append("앱을 휴지통으로 못 옮겼어요. Finder에서 직접 휴지통으로 옮겨 주세요:\n\(app.path)")
            }
            let old = app.deletingLastPathComponent().appendingPathComponent("마지막잎새.app")
            if fm.fileExists(atPath: old.path) { try? fm.trashItem(at: old, resultingItemURL: nil) }
        } else {
            problems.append("앱(.app)으로 실행한 게 아니라 실행 파일은 그대로 뒀어요:\n\(app.path)")
        }
        return (trashed, problems)
    }

    /// 키운 식물·설정(UserDefaults) 지우기
    static func wipeData() {
        UserDefaults.standard.removePersistentDomain(forName: domain)
        UserDefaults.standard.synchronize()
    }
}

// MARK: - 도감 창

/// 도감 창이 보여 주는 지금 화분 상태. 버튼을 누르면 잎새에서 다시 읽는다
/// (@State 는 macOS 27 SDK 에서 매크로라 Command Line Tools 만 있으면 빌드가 안 되어 ObservableObject 로 둔다)
final class DexPot: ObservableObject {
    private(set) var shown: Bloom?      // 지금 화분에 있는 꽃
    private(set) var keptTitle: String? // 쉬고 있는 원래 식물 (꺼낸 꽃이 있을 때)
    private let read: () -> (Bloom?, String?)

    init(read: @escaping () -> (Bloom?, String?)) {
        self.read = read
        (shown, keptTitle) = read()
    }

    func reload() {
        objectWillChange.send()
        (shown, keptTitle) = read()
    }
}

struct DexView: View {
    let found: [String: String]   // Bloom.rawValue → 처음 만난 날
    var icons: [String: NSImage] = [:]   // 만난 꽃의 그림 (Bloom.rawValue)
    @ObservedObject var pot: DexPot
    var pick: (Bloom?) -> Void = { _ in }

    var shown: Bloom? { pot.shown }
    var keptTitle: String? { pot.keptTitle }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("새싹 도감 · \(Dex.countLine(found))").font(.title2.bold())
                    Text("새싹이 다 자라 꽃봉오리가 맺히면 🪴 내 화분 › ✨ 진화하기로 무슨 꽃이 필지 정해요. 도감에 있는 꽃은 다시 나오지 않아요 (다 모으면 모든 꽃이 다시 나와요). 진화하는 때에 맞는 꽃은 더 잘 나와요. 🔒 히든 꽃은 뽑기로는 나오지 않아요. 수수께끼의 때에 진화하면 반드시 펴요.")
                        .font(.callout).foregroundStyle(.secondary)
                    Text("모은 꽃은 🪴 화분에 꺼내 키울 수 있어요. 키우던 식물은 쉬면서 기다리고, 언제든 돌아갈 수 있어요.")
                        .font(.callout).foregroundStyle(.secondary)
                    if let k = keptTitle {
                        HStack {
                            Text("🪴 지금 화분: \(shown.map { "\($0.emoji) \($0.title)" } ?? "") · 🌱 \(k) 쉬는 중").font(.callout.bold())
                            Button("돌아가기") { choose(nil) }.controlSize(.small)
                        }
                        .padding(.top, 2)
                    }
                }
                ForEach(Bloom.Rarity.allCases, id: \.rawValue) { rarity in
                    let blooms = Bloom.allCases.filter { $0.rarity == rarity }
                    Text("\(rarity == .hidden ? "🔒 " : "")\(rarity.label) · \(blooms.filter { found[$0.rawValue] != nil }.count)/\(blooms.count)")
                        .font(.headline).padding(.top, 4)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(blooms, id: \.self) { b in cell(b) }
                    }
                }
            }
            .padding(20)
        }
        .frame(minWidth: 420)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    func cell(_ b: Bloom) -> some View {
        let day = found[b.rawValue]
        return VStack(spacing: 6) {
            if day != nil, let img = icons[b.rawValue] {
                Image(nsImage: img).resizable().interpolation(.high).frame(width: 80, height: 80)
            } else {
                Text(b.rarity == .hidden ? "🔒" : "❔").font(.system(size: 34)).opacity(0.45).frame(height: 80)
            }
            Text(day != nil ? b.title : "???").font(.body.bold())
            Text(day != nil ? b.intro : b.hint)
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let day { Text(DexView.dayLabel(day)).font(.caption2).foregroundStyle(.tertiary) }
            if day != nil {
                if shown == b {
                    Text("🪴 화분에 있어요").font(.caption.bold()).foregroundStyle(Color.accentColor)
                } else {
                    Button("🪴 화분에 꺼내기") { choose(b) }.controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 130)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(day != nil ? 0.06 : 0.03)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: shown == b ? 2 : 0))
    }

    /// 버튼을 누른 뒤 지금 화분 상태를 다시 읽는다 (창은 그대로)
    func choose(_ b: Bloom?) {
        pick(b)
        pot.reload()
    }

    /// "2026-12-09" → "12월 9일에 만남"
    static func dayLabel(_ day: String) -> String {
        let p = day.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1])월 \(p[2])일에 만남" : day
    }
}

// MARK: - 설정 창

/// 메뉴바 앱이라 메인 메뉴가 없으니 ⌘W 는 창이 직접 받는다
final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// 설정 값은 잎새(pet)에 그대로 두고, 창은 읽기만 한다. 바꿀 땐 AppDelegate 의 동작(저장·말풍선 포함)을 부른 뒤 다시 그린다
final class SettingsModel: ObservableObject {
    unowned let app: AppDelegate
    init(app: AppDelegate) { self.app = app }

    func refresh() { objectWillChange.send() }

    /// get 으로 읽고, 값이 바뀌었을 때만 set 을 부른다 (켜고 끄기 동작을 두 번 부르지 않게)
    func bind<T: Equatable>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> {
        Binding(get: get, set: { [weak self] v in
            guard v != get() else { return }
            set(v)
            self?.refresh()
        })
    }

    /// 입력 창(NSAlert)을 띄우는 동작은 버튼 처리가 끝난 뒤에 연다
    func run(_ action: @escaping () -> Void) -> () -> Void {
        { [weak self] in DispatchQueue.main.async { action(); self?.refresh() } }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    var app: AppDelegate { model.app }
    var pet: Pet { model.app.pet }

    var body: some View {
        Form {
            decorSection
            propSection
            workSection
            if pet.look.workOn {
                alertSection
                calendarSection
            }
            routineSection
            behaviorSection
            placeSection
            etcSection
        }
        .formStyle(.grouped)
        .frame(minWidth: 440)
    }

    /// 이름 옆의 지금 값 + 바꾸기 버튼 (입력 창으로 받는 설정)
    func valueRow(_ title: String, _ value: String, button: String = "바꾸기…", _ action: @escaping () -> Void) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(value).foregroundStyle(.secondary)
                Button(button, action: model.run(action))
            }
        }
    }

    @ViewBuilder var decorSection: some View {
        Section("🎀 꾸미기") {
            valueRow("✏️ 이름표 이름", pet.growth.tagName, app.setTagName)
            Picker("🏺 화분 디자인", selection: model.bind({ pet.growth.pot }, app.choosePot)) {
                ForEach(PotDesign.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            Picker("🗓 모습 고정", selection: model.bind({ pet.growth.pinnedSeason }, app.lockSeason)) {
                Text("🕰 시간 따라 (기본)").tag(Season?.none)
                ForEach(Season.allCases, id: \.self) { Text($0.label).tag(Season?.some($0)) }
            }
            Picker("📏 크기", selection: model.bind({ SettingsView.nearest(pet.look.size, in: Look.sizeSteps.map(\.value)) }, app.setSize)) {
                ForEach(Look.sizeSteps, id: \.value) { Text($0.label).tag($0.value) }
            }
            .pickerStyle(.segmented)
            Picker("👻 투명도", selection: model.bind({ SettingsView.nearest(pet.look.opacity, in: Look.opacitySteps) }, app.setOpacity)) {
                ForEach(Look.opacitySteps, id: \.self) { v in
                    Text(v >= 1 ? "100% (또렷하게)" : "\(Int((v * 100).rounded()))%").tag(v)
                }
            }
            Toggle("✨ 계절·시간·날씨·기념일 모습", isOn: model.bind({ pet.look.decorOn }, { _ in app.toggleDecor() }))
            Toggle("🌦 날씨·배경 그림 (비·눈·별·노을·구름)", isOn: model.bind({ pet.look.decorOn && pet.look.skyOn }, { _ in app.toggleSky() }))
                .disabled(!pet.look.decorOn)
        }
    }

    @ViewBuilder var propSection: some View {
        Section {
            ForEach(Prop.allCases, id: \.self) { p in
                if pet.look.isUnlocked(p) {
                    Toggle(p.title, isOn: model.bind({ pet.look.has(p) }, { _ in app.toggleProp(p) }))
                } else {
                    LabeledContent(p.title) {
                        Text("🔒 연속 \(p.unlockStreak ?? 0)일 물 주면 열려요").foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("🎩 소품")
        } footer: {
            Text("모자와 왕관은 하나만 쓸 수 있어요.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder var workSection: some View {
        Section {
            Toggle("💼 출근 모드", isOn: model.bind({ pet.look.workOn }, { _ in app.toggleWork() }))
        } footer: {
            Text(pet.look.workOn
                 ? "회사에서 쓰는 기능 모음이에요. 스트레칭·물·시각·회의 알림, 퇴근·야근 인사, 오늘 일정, 슬랙 표시를 한 번에 켜고 꺼요."
                 : "회사 기능을 모두 쉬고 있어요. 식물 키우기와 집중은 그대로예요.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder var alertSection: some View {
        Section("⏰ 알림") {
            Toggle("🧘 스트레칭 알림 (1시간 계속 쓰면)", isOn: model.bind({ pet.stretchOn }, { _ in app.toggleStretch() }))
            Picker("🚰 물 마시기 알림", selection: model.bind({ pet.waterOn ? Pet.waterStep(pet.look.waterEvery) : 0 }, app.setWater)) {
                Text("끄기").tag(0)
                ForEach(Pet.waterChoices, id: \.self) { Text("\(Pet.waterLabel($0))마다").tag($0) }
            }
            Picker("🕐 시각 알림", selection: model.bind({ pet.chimeOn ? Pet.chimeStep(pet.look.chimeEvery) : 0 }, app.setChime)) {
                Text("끄기").tag(0)
                ForEach(Pet.chimeChoices, id: \.self) { Text("\(Pet.chimeLabel($0))마다").tag($0) }
            }
            Picker("⏱ 회의 알림 시점", selection: model.bind({ pet.look.meetingLead }, app.setMeetingLead)) {
                ForEach(Look.meetingLeadChoices, id: \.self) { Text("\($0)분 전").tag($0) }
            }
        }
    }

    @ViewBuilder var calendarSection: some View {
        Section {
            if !app.meetings.authorized {
                Button("캘린더 접근 허용하기…", action: app.openCalendarSettings)
            } else {
                let cals = app.meetings.eventCalendars()
                if cals.isEmpty {
                    Text("캘린더가 없어요").foregroundStyle(.secondary)
                }
                ForEach(cals, id: \.calendarIdentifier) { c in
                    let id = c.calendarIdentifier
                    Toggle(isOn: model.bind({ !pet.look.calendarsOff.contains(id) }, { _ in app.toggleCalendar(id) })) {
                        HStack(spacing: 8) {
                            Circle().fill(Color(cgColor: c.cgColor)).frame(width: 9, height: 9)
                            Text(c.title)
                            Text(c.source?.title ?? "").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Button("🔗 구글 캘린더 연결하기…", action: model.run(app.connectGoogleCalendar))
        } header: {
            Text("📅 회의 알림 캘린더")
        }
    }

    @ViewBuilder var routineSection: some View {
        Section {
            Picker("🎯 집중 길이", selection: model.bind({ Pet.focusStep(pet.look.focusMinutes) }, app.setFocusMinutes)) {
                ForEach(Pet.focusChoices, id: \.self) { Text("\($0)분").tag($0) }
            }
            .pickerStyle(.segmented)
            if pet.look.workOn {
                valueRow("🎒 퇴근 시간", AppDelegate.clockLabel(pet.look.offWork), app.setOffWork)
            }
            Toggle("☕ 주말은 쉬는 날", isOn: model.bind({ pet.look.weekendOff }, { _ in app.toggleWeekendOff() }))
            let vacation = app.vacationLabel(pet.look)
            valueRow("🏖 휴가", vacation ?? "없음", button: vacation == nil ? "정하기…" : "바꾸기…", app.setVacation)
            Picker("💰 월급날", selection: model.bind({ pet.look.payday ?? -1 }, app.setPayday)) {
                Text("안 정함").tag(-1)
                ForEach(1...31, id: \.self) { Text("\($0)일").tag($0) }
                Text("말일").tag(0)
            }
        } header: {
            Text("🗓 일과")
        } footer: {
            Text("집중은 25분마다 햇빛을 하나 받아요. 쉬는 날·휴가엔 목마르지 않고 연속 물 주기도 끊기지 않아요. 월급날이 주말이면 앞 금요일에 챙겨요.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder var behaviorSection: some View {
        Section("🌿 움직임") {
            Toggle("👀 마우스 따라보기 (표정만)", isOn: model.bind({ pet.followMouse }, { _ in app.toggleFollow() }))
            Toggle("🫥 마우스 오면 비켜주기 (⌥ 누르면 만지기)", isOn: model.bind({ pet.look.dodgeOn }, { _ in app.toggleDodge() }))
            Toggle("🎈 가끔 혼자 놀기", isOn: model.bind({ pet.look.anticsOn }, { _ in app.toggleAntics() }))
            Toggle("📺 화면 공유·미러링·전체화면이면 숨기", isOn: model.bind({ pet.look.autoHideOn }, { _ in app.toggleAutoHide() }))
            if pet.look.workOn {
                Toggle("💬 슬랙 새 메시지 보기", isOn: model.bind({ pet.look.slackOn && SlackBadge.trusted }, { _ in app.toggleSlack() }))
                if pet.look.slackOn && !SlackBadge.trusted {
                    LabeledContent("손쉬운 사용 권한이 필요해요") {
                        Button("권한 주기…", action: app.toggleSlack)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            Toggle("🚀 로그인할 때 켜기", isOn: model.bind({ AppDelegate.LoginLaunch.isOn }, { _ in app.toggleLoginLaunch() }))
                .disabled(!AppDelegate.LoginLaunch.available)
            Picker("📍 사는 곳", selection: model.bind({ pet.look.home }, app.setHome)) {
                ForEach(Look.Home.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            let screens = NSScreen.screens
            if screens.count > 1 {
                Picker("🖥 지낼 모니터", selection: model.bind({ screens.firstIndex { $0 == pet.screenNow } ?? 0 }, app.moveToScreen)) {
                    ForEach(screens.indices, id: \.self) { i in
                        Text(screens[i].localizedName.isEmpty ? "모니터 \(i + 1)" : screens[i].localizedName).tag(i)
                    }
                }
            }
        }
    }

    @ViewBuilder var placeSection: some View {
        Section {
            let presets = WeatherService.presets
            let custom = pet.look.city.flatMap { c in presets.contains { $0.name == c } ? nil : c }
            Picker("🌦 날씨 지역", selection: model.bind({ pet.look.city ?? "" }, { name in
                if name.isEmpty { app.clearCity() }
                else if let p = presets.first(where: { $0.name == name }) { app.applyCity(p) }
            })) {
                Text("날씨 반영 끄기").tag("")
                ForEach(presets.map(\.name), id: \.self) { Text($0).tag($0) }
                if let custom { Text(custom).tag(custom) }
            }
            LabeledContent("목록에 없는 곳") {
                Button("직접 찾기…", action: model.run(app.setCity))
            }
            valueRow("🎂 생일", pet.look.birthday.flatMap(app.birthdayLabel) ?? "없음",
                     button: pet.look.birthday == nil ? "정하기…" : "바꾸기…", app.setBirthday)
        } header: {
            Text("📍 날씨·기념일")
        } footer: {
            Text("날씨는 open-meteo.com 에서 도시 단위로 받아 와요.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder var etcSection: some View {
        Section("기타") {
            LabeledContent("⌨️ 터미널에서 부르기") {
                Button("leaf 명령 보기…", action: model.run(app.showLeafHelp))
            }
            LabeledContent("버전", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "개발판")
            LabeledContent("🗑 LastLeaf 지우기") {
                Button("지우기…", role: .destructive, action: model.run(app.uninstall))
            }
        }
    }

    /// 저장된 값과 가장 가까운 단계 (예전 값이 단계 사이에 있어도 하나가 골라져 보이게)
    static func nearest(_ v: Double, in steps: [Double]) -> Double {
        steps.min { abs($0 - v) < abs($1 - v) } ?? v
    }
}

// `leaf say …` 처럼 명령으로 불리면 알림만 보내고 끝낸다
// (`leaf` 이름으로 불렸으면 인자가 없어도 도움말만 보여 주고, 잎새를 하나 더 띄우지 않는다)
if (CommandLine.arguments.count >= 2 && LeafCLI.commands.contains(CommandLine.arguments[1]))
    || URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent == "leaf" {
    exit(LeafCLI.run(Array(CommandLine.arguments.dropFirst())))
}

let app = NSApplication.shared
// 이미 떠 있으면 (설치본과 DMG 본을 같이 켰을 때 등) 하나만 남긴다
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != getpid() }) {
    exit(0)
}
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

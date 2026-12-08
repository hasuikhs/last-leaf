// 마지막잎새 — 황토색 토분에 잎 세 장, 화면 아래에 사는 데스크톱 펫
// 시키지 않으면 가만히 있고, 회의·집중·휴식 때만 알려 준다. 물을 잘 주면 자라고, 오래 두면 시든다.
import AppKit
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
    static let focusLength: TimeInterval = 25 * 60  // 집중 모드 길이
    static let stretchAfter: TimeInterval = 60 * 60 // 이만큼 계속 쓰면 스트레칭 알림
    static let breakIdle: TimeInterval = 5 * 60     // 입력이 이만큼 없으면 쉰 것으로 본다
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
    var city: String?
    var lat: Double?
    var lon: Double?
    var decorOn = true              // 계절·시간·날씨·기념일 모습
    var anticsOn = true             // 가끔 혼자 놀기
    var autoHideOn = true           // 화면 공유·전체화면이면 숨기
    var loginSetUp = false          // 처음 켰을 때 로그인 시 켜기를 정했는지 (DMG 로 깐 경우 한 번 켜 준다)
    var slackOn = true              // 슬랙 새 메시지 표시
    var chimeEvery = 30             // 시각 알림 간격(분): 10, 15, 30, 60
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
        city = try c.decodeIfPresent(String.self, forKey: .city)
        lat = try c.decodeIfPresent(Double.self, forKey: .lat)
        lon = try c.decodeIfPresent(Double.self, forKey: .lon)
        decorOn = try c.decodeIfPresent(Bool.self, forKey: .decorOn) ?? true
        anticsOn = try c.decodeIfPresent(Bool.self, forKey: .anticsOn) ?? true
        autoHideOn = try c.decodeIfPresent(Bool.self, forKey: .autoHideOn) ?? true
        loginSetUp = (try? c.decodeIfPresent(Bool.self, forKey: .loginSetUp)).flatMap { $0 } ?? false
        slackOn = try c.decodeIfPresent(Bool.self, forKey: .slackOn) ?? true
        chimeEvery = try c.decodeIfPresent(Int.self, forKey: .chimeEvery) ?? 30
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

    /// 휴가가 이미 끝났으면 지운다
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
enum Sky { case clear, cloudy, rain, snow, storm }
enum Holiday { case christmas, seollal, birthday }

struct WeatherNow {
    var sky: Sky
    var temp: Double
    var at: Date
    var wind: Double = 0        // 풍속 km/h (지상 10m)
    var windFrom: Double = 270  // 바람이 불어오는 방향 (도, 북=0·동=90)
    var precip: Double = 0      // 강수량 mm/h (비·눈 모두)
}

/// 지금 잎새가 어떤 모습이어야 하는지 (1초마다 다시 계산)
struct Scene: Equatable {
    var season: Season = .spring
    var part: DayPart = .day
    var sky: Sky?
    var hot = false
    var snowCover = false       // 테두리에 눈이 쌓여 있는지
    var holiday: Holiday?
    var duskProgress: CGFloat = 0   // 해 질 녘이 얼마나 지났는지 (0~1, 해가 그만큼 가라앉는다)
    var wind: Double = 0            // 풍속 km/h
    var windSide: CGFloat = 1       // 바람이 화면에서 부는 쪽: 오른쪽(동쪽으로) 1, 왼쪽 -1
    var precip: Double = 0          // 강수량 mm/h

    /// 바람 세기: 0 잔잔 (12 km/h 미만), 1 산들 (30 미만), 2 강풍
    var windLevel: Int { wind < 12 ? 0 : wind < 30 ? 1 : 2 }
    /// 비·눈 세기: 0 약하게 (1 mm/h 미만), 1 보통 (4 미만), 2 많이
    var precipLevel: Int { precip < 1 ? 0 : precip < 4 ? 1 : 2 }
    /// 눈보라: 눈이 오는데 강풍
    var blizzard: Bool { sky == .snow && windLevel == 2 }

    var rainy: Bool { sky == .rain || sky == .storm }
    /// 해가 보이는 하늘 (날씨를 모르면 맑다고 본다): 별·노을·선글라스·햇살은 이때만
    var sunny: Bool { sky == nil || sky == .clear }


    static func at(_ now: Date, weather: WeatherNow?, birthday: String?) -> Scene {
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
            s.wind = max(0, w.wind)
            // 불어 가는 쪽의 동서 성분: 서풍(270°)이면 동쪽(화면 오른쪽)으로 분다. 남북풍이면 오른쪽으로 본다
            s.windSide = -sin(w.windFrom * .pi / 180) < -0.2 ? -1 : 1
            s.precip = max(0, w.precip)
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
                        URLQueryItem(name: "current", value: "temperature_2m,weather_code,precipitation,wind_speed_10m,wind_direction_10m"),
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
        let num = { (k: String) in (cur[k] as? NSNumber)?.doubleValue }
        var now = sky(code)
        var precip = num("precipitation") ?? 0
        // '지금'이 맑음·흐림이어도 지난 1시간~이번 시간에 어느 모델이든 비·눈이 왔으면 내리는 중으로 본다
        if now == .clear || now == .cloudy, let wet = recentPrecip(json["hourly"] as? [String: Any]) {
            now = wet.code.map(sky) ?? .cloudy
            if now == .clear || now == .cloudy { now = temp <= 1 ? .snow : .rain }   // 코드가 없거나 맑음·흐림이면 기온으로
            precip = max(precip, wet.mm)
        }
        return WeatherNow(sky: now, temp: temp, at: at,
                          wind: num("wind_speed_10m") ?? 0, windFrom: num("wind_direction_10m") ?? 270,
                          precip: precip)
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
        case 95...99: return .storm
        case 51...67, 80...82: return .rain
        default: return .cloudy
        }
    }

    typealias Place = (name: String, lat: Double, lon: Double)

    /// 메뉴에서 바로 고르는 지역 (검색 없이 좌표로 정한다)
    static let presets: [Place] = [
        ("서울", 37.5665, 126.9780), ("인천", 37.4563, 126.7052), ("수원", 37.2636, 127.0286),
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
        static let growth = "leaf.growth", garden = "leaf.garden", unlocked = "leaf.unlocked", freePick = "leaf.freePick"
    }

    /// 지금 키우지 않는 식물들의 기록 (종류별)
    static func loadGarden() -> [String: Growth] {
        guard let data = UserDefaults.standard.data(forKey: Key.garden),
              let g = try? JSONDecoder().decode([String: Growth].self, from: data) else { return [:] }
        // 없어진 종의 화분은 버린다 (이름과 속 종이 어긋난 칸)
        return g.filter { $0.key == $0.value.species.rawValue }
    }

    static func loadUnlocked() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Key.unlocked) ?? [])
    }

    static func saveUnlocked(_ unlocked: Set<String>) {
        UserDefaults.standard.set(unlocked.sorted(), forKey: Key.unlocked)
    }

    /// 처음 한 번은 씨앗 없이 아무 식물이나 열 수 있다 (기록이 없으면 아직 안 쓴 것)
    static func loadFreePick() -> Bool { UserDefaults.standard.object(forKey: Key.freePick) as? Bool ?? true }
    static func saveFreePick(_ v: Bool) { UserDefaults.standard.set(v, forKey: Key.freePick) }

    static func saveGarden(_ garden: [String: Growth]) {
        if let data = try? JSONEncoder().encode(garden) { UserDefaults.standard.set(data, forKey: Key.garden) }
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

/// 키울 수 있는 식물. 종류마다 목마른 속도, 꽃·열매가 열리는 때, 좋아하는 날씨가 다르다
enum Species: String, CaseIterable, Codable {
    case sprout, cactus, sunflower, tomato, pine, cherry

    var title: String {
        switch self {
        case .sprout: return "새싹"
        case .cactus: return "선인장"
        case .sunflower: return "해바라기"
        case .tomato: return "방울토마토"
        case .pine: return "소나무 분재"
        case .cherry: return "벚나무 분재"
        }
    }
    var emoji: String {
        switch self {
        case .sprout: return "🌱"
        case .cactus: return "🌵"
        case .sunflower: return "🌻"
        case .tomato: return "🍅"
        case .pine: return "🌲"
        case .cherry: return "🌸"
        }
    }
    /// 한 줄 소개 (새 화분을 고를 때)
    var intro: String {
        switch self {
        case .sprout: return "무난하게 잘 자라요"
        case .cactus: return "물은 가끔이면 돼요. 비는 별로예요"
        case .sunflower: return "햇빛(집중)을 좋아해요"
        case .tomato: return "물을 자주 마셔요. 열매를 딸 수 있어요"
        case .pine: return "천천히 자라고 사계절 푸르러요"
        case .cherry: return "4월에 분홍 꽃이 흐드러져요"
        }
    }
    /// 목마름이 차오르는 빠르기 (새싹 = 1)
    var thirstRate: CGFloat {
        switch self {
        case .sprout: return 1
        case .cactus: return 0.25
        case .sunflower: return 1.1
        case .tomato: return 1.4
        case .pine: return 0.5
        case .cherry: return 0.8
        }
    }
    /// 목마르지 않은데 또 물을 주면 쌓이는 과습
    var soggyStep: Double {
        switch self {
        case .sprout: return 0.4
        case .cactus: return 0.75
        case .sunflower: return 0.35
        case .tomato: return 0.25
        case .pine: return 0.5
        case .cherry: return 0.4
        }
    }
    var bloomLeaves: Int { self == .tomato ? 4 : 5 }
    /// 꽃이 피는 연속 물 주기
    var bloomStreak: Int {
        switch self {
        case .sprout: return 10
        case .cactus: return 14
        case .sunflower: return 8
        case .tomato: return 5
        case .pine: return 14
        case .cherry: return 10
        }
    }
    /// 열매가 열리기 시작하는 연속 물 주기
    var fruitStreak: Int {
        switch self {
        case .sprout, .sunflower: return 14
        case .cactus: return 20
        case .tomato: return 7
        case .pine: return 21
        case .cherry: return 15
        }
    }
    var maxFruit: Int {
        switch self {
        case .tomato, .cherry: return 3
        case .cactus, .pine: return 2
        case .sprout, .sunflower: return 1
        }
    }
    /// 분재: 굵은 줄기에 구름 모양 잎뭉치가 붙는다
    var isBonsai: Bool { self == .pine || self == .cherry }
    var fruitName: String {
        switch self {
        case .sprout: return "씨앗 꼬투리"
        case .cactus: return "선인장 열매"
        case .sunflower: return "해바라기씨"
        case .tomato: return "방울토마토"
        case .pine: return "솔방울"
        case .cherry: return "버찌"
        }
    }
    var likesRain: Bool { self != .cactus }
    /// 처음부터 키울 수 있는 식물. 나머지는 씨앗 하나로 연다
    var startsOpen: Bool { self == .sprout || self == .cactus || self == .sunflower }
    /// 열려 있는지: 처음부터 열렸거나, 씨앗으로 열었거나, 이미 키운 적 있으면(지금 화분·정원)
    static func isOpen(_ s: Species, unlocked: Set<String>, current: Species, garden: [String: Growth]) -> Bool {
        s.startsOpen || unlocked.contains(s.rawValue) || s == current || garden[s.rawValue] != nil
    }
    /// "새싹을", "해바라기를"
    var withObject: String { title + (Korean.hasBatchim(title) ? "을" : "를") }
    /// "새싹이에요", "해바라기예요"
    var isWord: String { title + (Korean.hasBatchim(title) ? "이에요" : "예요") }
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
    var seeds = 0               // 딴 열매에서 받은 씨앗
    var harvests = 0
    var soggy: Double = 0       // 과습 (0~1). 하루쯤 지나면 마른다
    var potSize = 0             // 분갈이 횟수 (0 작은 화분 … 2 큰 화분)
    var born: String?           // 심은 날
    var generation = 1          // 씨앗으로 이어 심은 세대
    var waterDay: String?       // 손으로 물 준 횟수를 세는 날
    var waterCount = 0
    var springYear = 0          // 봄 새순을 본 해
    var winterYear = 0          // 겨울잠 인사를 한 겨울 (12월이 속한 해)
    var crampedDay: String?     // 화분이 좁다고 말한 날
    var name: String?           // 이름표에 적힌 이름 (식물마다 따로, 없으면 "잎새")
    var lockedSeason: String?   // 모습을 고정한 철 (Season.rawValue). 없으면 시계를 따라간다
    var potDesign: String?      // 고른 화분 디자인 (PotDesign.rawValue). 없으면 토분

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
        case fruited, lostFruit, soggy, overwatered, cramped, spring, winterRest
    }

    init(species: Species = .sprout, born: String? = nil) {
        self.species = species
        self.born = born
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // 없어진 종(단풍·매화 분재 등)으로 저장된 기록은 새싹으로 읽어 나머지 기록을 살린다
        species = (try? c.decodeIfPresent(String.self, forKey: .species)).flatMap { $0.flatMap(Species.init(rawValue:)) } ?? .sprout
        leaves = try c.decodeIfPresent(Int.self, forKey: .leaves) ?? 3
        flower = try c.decodeIfPresent(Bool.self, forKey: .flower) ?? false
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        lastWaterDay = try c.decodeIfPresent(String.self, forKey: .lastWaterDay)
        neglect = try c.decodeIfPresent(TimeInterval.self, forKey: .neglect) ?? 0
        sun = try c.decodeIfPresent(Int.self, forKey: .sun) ?? 0
        fruit = try c.decodeIfPresent(Int.self, forKey: .fruit) ?? 0
        seeds = try c.decodeIfPresent(Int.self, forKey: .seeds) ?? 0
        harvests = try c.decodeIfPresent(Int.self, forKey: .harvests) ?? 0
        soggy = try c.decodeIfPresent(Double.self, forKey: .soggy) ?? 0
        potSize = try c.decodeIfPresent(Int.self, forKey: .potSize) ?? 0
        born = try c.decodeIfPresent(String.self, forKey: .born)
        generation = try c.decodeIfPresent(Int.self, forKey: .generation) ?? 1
        waterDay = try c.decodeIfPresent(String.self, forKey: .waterDay)
        waterCount = try c.decodeIfPresent(Int.self, forKey: .waterCount) ?? 0
        springYear = try c.decodeIfPresent(Int.self, forKey: .springYear) ?? 0
        winterYear = try c.decodeIfPresent(Int.self, forKey: .winterYear) ?? 0
        crampedDay = try c.decodeIfPresent(String.self, forKey: .crampedDay)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        lockedSeason = try c.decodeIfPresent(String.self, forKey: .lockedSeason)
        potDesign = try c.decodeIfPresent(String.self, forKey: .potDesign)
    }

    /// "yyyy-MM-dd" → (해, 달)
    static func yearMonth(_ day: String) -> (Int, Int) {
        let p = day.split(separator: "-").compactMap { Int($0) }
        return p.count >= 2 ? (p[0], p[1]) : (0, 0)
    }

    /// 화분이 좁다: 하루 한 번만 말한다
    mutating func crampedNote(_ today: String) -> Change? {
        guard crampedDay != today else { return nil }
        crampedDay = today
        return .cramped
    }

    /// 물을 줬을 때 (손으로든 비로든). 하루에 한 번만 자란다
    mutating func watered(today: String, yesterday: String) -> Change? {
        neglect = 0
        guard lastWaterDay != today else { return nil }
        streak = lastWaterDay == yesterday ? streak + 1 : 1
        lastWaterDay = today
        if born == nil { born = today }
        let (year, month) = Growth.yearMonth(today)
        // 봄: 해마다 3~5월 첫 물에 새순이 돋는다
        if (3...5).contains(month), springYear < year {
            springYear = year
            if leaves < 5 { leaves += 1 }
            return .spring
        }
        let winter = month == 12 || month == 1 || month == 2
        let change = grow(today: today, winter: winter)
        // 겨울: 천천히 자란다고 한 번 알린다 (그날 다른 변화가 없을 때)
        let winterOf = month == 12 ? year : year - 1
        if winter, winterYear < winterOf, change == nil {
            winterYear = winterOf
            return .winterRest
        }
        return change
    }

    /// 대를 이은 만큼 받는 성장 혜택 (2대째 1 … 5대째부터 4)
    var boost: Int { min(4, max(0, generation - 1)) }
    /// 새 잎이 나는 연속 물 주기 간격: 보통 3일(겨울 5일), 대를 이을수록 짧아진다 (최소 2일)
    func leafEvery(winter: Bool) -> Int { max(2, (winter ? 5 : 3) - (boost + 1) / 2) }
    /// 꽃이 피는 연속 물 주기: 대마다 이틀씩 앞당겨진다 (최소 3일)
    var bloomAt: Int { max(3, species.bloomStreak - boost * 2) }
    /// 열매가 열리기 시작하는 연속 물 주기: 대마다 이틀씩 앞당겨진다 (꽃보다는 뒤)
    var fruitAt: Int { max(bloomAt + 1, species.fruitStreak - boost * 2) }

    private mutating func grow(today: String, winter: Bool) -> Change? {
        if soggy >= 1 { return nil }                                       // 과습: 뿌리가 숨 막혀 자라지 않는다
        if leaves < 3 { leaves += 1; return .newLeaf }                     // 진 잎은 물 준 날마다 하나씩 회복
        if streak % leafEvery(winter: winter) == 0, leaves < 5 { leaves += 1; return .newLeaf }   // 사흘(겨울엔 닷새) 연속마다 새 잎
        if leaves >= species.bloomLeaves, streak >= bloomAt, !flower {
            guard potSize >= 1 else { return crampedNote(today) }        // 꽃은 분갈이한 뒤에
            flower = true; return .bloomed
        }
        if flower, streak >= fruitAt, fruit < species.maxFruit, streak % 2 == 0 {
            guard potSize >= 2 else { return crampedNote(today) }        // 열매는 한 번 더 분갈이한 뒤에
            fruit += 1; return .fruited
        }
        return nil
    }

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

    /// 집중 25분을 마치면 햇빛을 받는다. 4번마다 새 잎, 잎이 다 자랐으면 꽃
    mutating func sunned() -> Change? {
        sun += 1
        guard sun % 4 == 0 else { return nil }
        if leaves < 5 { leaves += 1; return .newLeaf }
        if !flower, potSize >= 1 { flower = true; return .bloomed }
        return nil
    }

    /// 햇빛을 받은 만큼 모양이 달라진다: -0.4 작고 통통 … 0 보통 … 1 키다리.
    /// 하루 평균 집중 0.25번이 보통이고, 0.75번 넘으면 키다리. 심은 지 1주일 동안은 서서히 드러난다
    func stature(today: String) -> CGFloat {
        guard let born, let b = Pet.dayFormat.date(from: born), let t = Pet.dayFormat.date(from: today) else { return 0 }
        let days = max(1, t.timeIntervalSince(b) / 86400 + 1)
        let perDay = Double(sun) / max(3, days)
        let shape = max(-0.4, min(1, (perDay - 0.25) / 0.5))
        return CGFloat(shape * min(1, days / 7))
    }

    /// 분갈이: 작은 화분 → 중간 → 큰 화분
    mutating func repot() -> Bool {
        guard potSize < 2 else { return false }
        potSize += 1
        crampedDay = nil
        return true
    }

    /// 분갈이가 필요한지: 잎이 꽉 찼는데 화분이 작거나, 꽃이 폈는데 열매 맺을 자리가 없을 때
    var needsRepot: Bool {
        (potSize == 0 && leaves >= species.bloomLeaves) || (potSize == 1 && flower)
    }

    /// 열매를 모두 딴다. 열매마다 씨앗 하나
    mutating func harvest() -> Int {
        let n = fruit
        fruit = 0
        seeds += n
        harvests += n
        return n
    }

    /// 씨앗을 심어 다음 세대를 시작한다 (같은 종류, 작은 화분에서 새로)
    func sowed(today: String) -> Growth? {
        guard seeds > 0 else { return nil }
        var next = Growth(species: species, born: today)
        next.generation = generation + 1
        next.seeds = seeds - 1
        next.harvests = harvests
        next.name = name        // 이름과 고정한 모습은 다음 세대가 물려받는다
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
        if flower { flower = false; return .lostFlower }
        guard leaves > 1 else { return nil }
        leaves -= 1
        return leaves == 1 ? .lastLeaf : .lostLeaf
    }
}

/// 식물을 그릴 때 함께 쓰는 자세·상태
/// 화분 디자인 (식물마다 고른다). 모양·재질·무늬가 다르고, 크기와 흙 높이(y 58)·얼굴 자리는 같다.
/// 분갈이 단계는 디자인과 따로: 중간 화분은 테두리 밑 굵은 띠, 큰 화분은 띠 + 받침 접시
enum PotDesign: String, CaseIterable {
    case clay, jar, porcelain, bucket, mug, basket, crate, pedestal, rainbow

    static let stageNames = ["작은 화분", "중간 화분", "큰 화분"]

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
    /// 끝이 말린 바람 줄기
    static let windStreak = "wind"
    /// 눈보라 눈송이: 동그란 눈에 바람 방향 꼬리
    static let gustFlake = "gust"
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
    var activeSince: Date?           // 쉬지 않고 쓰기 시작한 시각
    var thirstNotified = false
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
    var vacation = false             // 오늘이 휴가인지 (updateScene에서 매초 갱신)
    var restDay = false              // 오늘이 쉬는 날(휴가·주말)인지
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
    var garden = SavedState.loadGarden()
    var unlocked = SavedState.loadUnlocked()      // 씨앗으로 연 식물
    var freePick = SavedState.loadFreePick()      // 씨앗 없이 식물을 열 수 있는 첫 한 번이 남았는지
    var plantTop = Config.plantHeight     // 식물 꼭대기 높이 (말풍선을 그 위에 띄운다)   // 지금 키우지 않는 식물들
    var lastTickWall: Date?               // 마지막 tick 의 시계 (잠자기 사이 흐른 시간을 재려고)
    var feedThirsty = true                // 물을 줄 때 목말랐는지 (과습 판단)
    var reviveLeaves: Int?                // 연출 중에는 잎 수를 그대로 보여 준다
    var reviveChange: Growth.Change?      // 연출이 끝나면 보여 줄 변화 (새 잎 등)

    // 모습: 꾸미기·계절·날씨·기념일, 혼자 놀기
    var look = Look.load()
    var weatherNow: WeatherNow?
    var scene = Scene()
    var lastSky: Sky?
    var lastWindLevel = 0
    var lastBlizzard = false
    var lastPrecipLevel = 0
    var windTimer: CGFloat = 0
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
        scene = Scene.at(clock(), weather: nil, birthday: look.birthday)
        if let home = homeScreen, !home.frame.contains(petCenter) { move(to: home, frac: look.screenFrac) }
        window.setFrameOrigin(origin)
        window.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screensChanged()
        }

        startFrames(Pet.fastFrame)
    }

    // MARK: 프레임 속도: 보이는 동안은 초당 60번, 가려지면 쉰다

    static let fastFrame: CGFloat = 1.0 / 60   // 보이는 동안은 늘 부드럽게
    static let sleepFrame: CGFloat = 1.0 / 30  // 자는 중 (숨만 천천히 쉰다)
    static let offFrame: CGFloat = 0.5         // 숨겼거나 다른 창에 완전히 가려짐: 시간만 흐르게

    var frameTimer: Timer?
    var frameEvery: CGFloat = 0
    var lastFrameAt = CACurrentMediaTime()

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

    /// 지금 몇 초마다 다시 그리면 충분한지. 보이는 동안은 끊겨 보이지 않게 60번
    func frameInterval(visible: Bool) -> CGFloat {
        guard visible else { return Pet.offFrame }
        return state == .sleeping && message == nil && particles.isEmpty ? Pet.sleepFrame : Pet.fastFrame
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

    func pet() {
        lastInteraction = clock()
        if let link = pendingLink, pendingMeeting == nil, message == link.message {
            pendingLink = nil
            openURL(link.url)
            say("열어 드렸어요!", duration: 2)
            return
        }
        if growth.fruit > 0, pendingMeeting == nil, state != .sleeping {
            let n = growth.harvest()
            say("\(growth.species == .tomato ? "🍅" : "🧺") \(growth.species.fruitName) \(n)개 수확!\n씨앗 \(n)개를 받았어요", duration: 6)
            for _ in 0..<4 { spawnHeart() }
            jump(height: 300)
            saveState()
            return
        }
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
        for _ in 0..<3 { spawnHeart() }
        say(hunger > 0.75 ? Lines.hungry.randomElement()! : Lines.pet.randomElement()!)
        jump(height: 420)
    }

    /// 회의 알림: 자고 있어도 깨서 폴짝 뛰며 말풍선으로 알린다
    func announceMeeting(title: String, start: Date) {
        if state == .sleeping || state == .dragging { set(.idle, for: .infinity) }
        pendingMeeting = (title, start)
        message = meetingText()
        messageTimer = 1
        nightNap = false
        if isHidden {
            onHiddenAlert?(true)   // 발표·화면 공유 중이면 소리 없이 메뉴바로만 알린다
            return
        }
        if state != .airborne { origin.y = groundY; jump(height: 380) }
        NSSound(named: "Glass")?.play()
    }

    /// 집중 모드·숨김 중에는 스스로 말을 걸지 않는다 (회의 알림만 예외)
    var canChat: Bool { focusEnd == nil && !isHidden && pendingMeeting == nil }

    // MARK: 말풍선 링크

    var pendingLink: (message: String, url: URL)?   // 이 말풍선이 떠 있을 때 누르면 링크를 연다 (슬랙 열기 등)
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }

    // MARK: 집중 모드

    func startFocus() {
        focusEnd = clock().addingTimeInterval(Config.focusLength)
        say("🎯 \(Int(Config.focusLength / 60))분 집중! 조용히 있을게요")
    }

    func stopFocus() {
        focusEnd = nil
        say("집중 끝~ 수고했어요")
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
            if pendingMeeting != nil { NSSound(named: "Glass")?.play() }
        }
    }

    // MARK: 생활 리듬 (1초마다)

    static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    func dayString(_ d: Date) -> String { Pet.dayFormat.string(from: d) }

    static let chimeChoices = [10, 15, 30, 60]
    /// 알 수 없는 값이면 30분으로
    static func chimeStep(_ every: Int) -> Int { chimeChoices.contains(every) ? every : 30 }
    static func chimeLabel(_ every: Int) -> String { every == 60 ? "1시간" : "\(every)분" }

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
            focusEnd = nil
            sunTime = Config.sunDuration
            switch growth.sunned() {
            case .newLeaf?: say("☀️ 햇빛 듬뿍! 새 잎이 났어요\n5분 쉬었다 해요", duration: 10); for _ in 0..<4 { spawnHeart() }
            case .bloomed?: say("☀️ 햇빛 듬뿍! 꽃이 피었어요 🌸\n5분 쉬었다 해요", duration: 10); for _ in 0..<5 { spawnHeart() }
            default: say("🎯 집중 끝! 햇빛 받았어요 ☀️ \(growth.sun % 4)/4\n5분 쉬었다 해요", duration: 10)
            }
            if !isHidden { NSSound(named: "Hero")?.play() }
            if state == .idle { jump(height: 300) }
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
        } else if let since = activeSince, now.timeIntervalSince(since) >= Config.stretchAfter, stretchOn, canChat, !restDay {
            say("🧘 1시간 넘게 일했어요\n스트레칭 하자!", duration: 10)
            activeSince = now
        }

        // 분갈이: 화분이 좁으면 하루 한 번 알린다
        if growth.needsRepot, canChat, !restDay, state != .sleeping, hour >= 10, hour < Config.nightStart {
            applyGrowth(growth.crampedNote(dayString(now)))
        }

        // 물 마시기: 목마름이 차오르면 한 번만 같이 마시자고 한다
        if waterOn, hunger > 0.75, !thirstNotified, canChat, !restDay {
            thirstNotified = true
            say("💧 목말라요…\n우리 같이 물 마실까요?", duration: 8)
        }

        // 시각 알림: 정한 간격(10·15·30·60분)마다 한 번씩. 조용해야 할 때는 그 회차를 건너뛴다
        let minute = Calendar.current.component(.minute, from: now)
        let today = dayString(now)
        let slot = "\(today) \(hour):\(minute)"
        if minute % Pet.chimeStep(look.chimeEvery) == 0, lastChime != slot {
            lastChime = slot
            let night = hour >= Config.nightStart || hour < Config.nightEnd
            if chimeOn, canChat, !night, !restDay, state != .sleeping {
                say(Pet.chimeText(hour: hour, minute: minute), duration: 5)
            }
        }

        // 휴가 인사: 다녀오면 반기고, 휴가 전날 퇴근길엔 배웅한다
        if let end = look.vacationEnd, today > end, look.vacationNote != "back:\(end)", !restDay, canChat, state != .sleeping, hour >= Config.nightEnd {
            look.vacationNote = "back:\(end)"
            _ = look.dropPastVacation(today: today)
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
        let leavingTomorrow = !restDay && look.onVacation(dayString(nextWork))
        let weekendTomorrow = !restDay && look.isRest(tomorrow)

        // 퇴근 10분 전: 하루 한 번, 그 10분 사이에만
        let leaveAt = look.offWork
        let nowMin = hour * 60 + minute
        if nowMin >= leaveAt - 10, nowMin < leaveAt, leaveSoonDay != today, canChat, !restDay, state != .sleeping {
            leaveSoonDay = today
            say("🎒 퇴근 10분 전이에요!\n슬슬 정리해요", duration: 8)
        }

        // 퇴근 인사: 하루 한 번 (휴가 중엔 쉬고, 휴가 전날엔 배웅)
        // 밤 시작 전까지, 늦게 퇴근하는 날도 적어도 1시간은 기다려 준다
        if nowMin >= leaveAt, nowMin < max(Config.nightStart * 60, leaveAt + 60), lastGreetDay != today, canChat, !restDay {
            lastGreetDay = today
            if leavingTomorrow, let end = look.vacationEnd {
                look.vacationNote = "bye:\(end)"
                look.save()
                say(look.onVacation(tomorrow) ? "🏖 내일부터 휴가!\n잘 다녀와요, 물 걱정은 마요" : "🏖 주말 지나면 휴가!\n푹 쉬다 와요, 물 걱정은 마요", duration: 10)
            } else if weekendTomorrow {
                say("🌙 한 주 수고했어요!\n주말 잘 보내요", duration: 8)
            } else {
                say("🌙 오늘도 수고했어요!", duration: 8)
            }
        }

        // 야근: 퇴근 30분이 지났는데 화면 앞에 있으면 피곤한 얼굴로 곁을 지킨다
        let yesterday = dayString(cal.date(byAdding: .day, value: -1, to: now) ?? now)
        let wasOvertime = overtime != nil
        overtime = Pet.overtimeMinutes(nowMin: nowMin, offWork: leaveAt, workdayToday: !restDay,
                                       workdayYesterday: !look.isRest(yesterday), idle: idleSeconds())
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
    }

    /// 계절·시간·날씨·기념일을 다시 보고, 비·눈이 오기 시작하거나 기념일이면 한 번 말한다
    func updateScene(_ now: Date) {
        let todayKey = dayString(now)
        vacation = look.onVacation(todayKey)
        restDay = look.isRest(todayKey)
        scene = Scene.at(now, weather: weatherNow, birthday: look.birthday)
        if let sky = scene.sky, sky != lastSky {
            let wasWet = lastSky == .rain || lastSky == .storm || lastSky == .snow
            lastSky = sky
            if look.decorOn, canChat, state != .sleeping, !wasWet {
                if scene.rainy {
                    say(growth.species.likesRain ? "☔ 비다~ 시원하다!\n오늘 물은 비가 줄게요" : "☔ 비가 와요…\n저는 물 조금이면 되는데", duration: 6)
                }
                if sky == .snow { say("❄️ 밖에 눈이 와요!", duration: 6) }
            }
        }
        // 바람이 세지거나, 비·눈이 많이 오기 시작하면 한 번 알린다
        let windLevel = scene.windLevel
        let wet = scene.rainy || scene.sky == .snow
        let precipLevel = wet ? scene.precipLevel : 0
        if look.decorOn, canChat, state != .sleeping {
            if scene.blizzard, !lastBlizzard {
                say("🌨 눈보라다! 으슬으슬…\n따뜻하게 입고 다녀요", duration: 8)
            } else if scene.blizzard {
                // 눈보라 중엔 다른 날씨 알림은 쉰다
            } else if precipLevel == 2, lastPrecipLevel < 2 {
                say(scene.sky == .snow ? "❄️ 눈이 펑펑 와요!\n길 미끄러우니 조심해요" : "🌧 비가 많이 와요!\n우산 꼭 챙겨요", duration: 7)
            } else if windLevel == 2, lastWindLevel < 2 {
                say("🌬 바람이 세요!\n꽉 버티고 있을게요", duration: 7)
            }
        }
        lastWindLevel = windLevel
        lastBlizzard = scene.blizzard
        lastPrecipLevel = precipLevel
        let today = dayString(now)
        if let h = scene.holiday, look.decorOn, look.greetedDay != today, canChat, state != .sleeping {
            look.greetedDay = today
            switch h {
            case .christmas: say("🎄 메리 크리스마스!", duration: 8)
            case .seollal: say("🧧 새해 복 많이 받으세요!", duration: 8)
            case .birthday: say("🎂 생일 축하해요!\n오늘은 당신의 날 ♥", duration: 10)
            }
            for _ in 0..<5 { spawnHeart() }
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
        guard look.decorOn, !isHidden else { return }
        windStep(dt)
        ambientTimer -= dt
        guard ambientTimer <= 0 else { return }
        let top = Config.windowSize.height - 10
        let gust = CGFloat([0, 1, 2.2][scene.windLevel]) * scene.windSide   // 바람에 밀리는 정도
        if scene.rainy {
            // 강수량만큼 촘촘하고 굵게, 바람만큼 비스듬히
            let level = scene.precipLevel
            ambientTimer = [0.4, 0.14, 0.035][level]
            let fall: CGFloat = [240, 270, 320][level]
            let drift = gust * 60
            let life = (top - gy) / fall
            let side: CGFloat = Bool.random() ? 1 : -1
            particles.append(Particle(
                pos: CGPoint(x: cx + side * .random(in: 56...120) - drift * life / 2, y: top),
                vel: CGPoint(x: drift, y: -fall), life: life, maxLife: life,
                text: Particle.rainStreak, color: Config.canColor.withAlphaComponent(0.75), size: [8, 11, 15][level]))
            if scene.sky == .storm, Int.random(in: 0..<40) == 0 {
                particles.append(Particle(pos: CGPoint(x: cx + .random(in: -100...100), y: top - 30),
                                          vel: .zero, life: 0.35, maxLife: 0.35, text: "⚡", color: .black, size: 18))
            }
        } else if scene.blizzard {
            // 눈보라: 바람 부는 쪽에서 거의 옆으로 몰아친다
            ambientTimer = 0.035
            let side = scene.windSide
            let w = Config.windowSize.width
            let vx = side * .random(in: 110...170)
            let fromTop = Int.random(in: 0..<4) == 0
            let start = fromTop ? CGPoint(x: .random(in: 0...w) - vx * 0.6, y: top)
                                : CGPoint(x: side > 0 ? -8 : w + 8, y: gy + .random(in: 10...(top - gy)))
            let life = (w + 40) / abs(vx)
            particles.append(Particle(
                pos: start, vel: CGPoint(x: vx, y: -.random(in: 25...60)), life: life, maxLife: life,
                text: Particle.gustFlake, color: NSColor(calibratedRed: 0.62, green: 0.76, blue: 0.96, alpha: 1), size: .random(in: 2.2...3.6)))
        } else if scene.sky == .snow || (scene.season == .winter && scene.sky == nil) {
            ambientTimer = scene.sky == .snow ? [0.9, 0.45, 0.2][scene.precipLevel] : 1.8
            let speed = CGFloat.random(in: 18...28)
            let drift = gust * 16
            particles.append(Particle(
                pos: CGPoint(x: cx + .random(in: -120...120) - drift * 4, y: top),
                vel: CGPoint(x: .random(in: -6...6) + drift, y: -speed), life: (top - gy) / speed, maxLife: (top - gy) / speed,
                text: "❄", color: NSColor(calibratedRed: 0.55, green: 0.72, blue: 0.95, alpha: 1), size: .random(in: 10...14)))
        } else if scene.season == .spring, scene.part != .night {
            ambientTimer = .random(in: 4...7)
            particles.append(Particle(
                pos: CGPoint(x: cx + .random(in: -130 ... -40), y: top),
                vel: CGPoint(x: .random(in: 14...24) + gust * 12, y: -30), life: 8, maxLife: 8,
                text: "🌸", color: .black, size: .random(in: 8...10)))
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

    /// 바람이 불면 바람 줄기가 지나가고, 가을엔 낙엽이 하나씩 날아간다
    func windStep(_ dt: CGFloat) {
        let level = scene.windLevel
        // 비·눈이 오면 비스듬히 내리는 것만으로 바람이 보이니 줄기는 그리지 않는다
        guard level > 0, !scene.rainy, scene.sky != .snow else { return }
        windTimer -= dt
        guard windTimer <= 0 else { return }
        windTimer = level == 2 ? .random(in: 0.9...1.6) : .random(in: 3...5)
        let side = scene.windSide
        let speed: CGFloat = level == 2 ? 170 : 110
        let w = Config.windowSize.width
        let fromX = side > 0 ? -10 : w + 10
        let life = (w + 20) / speed
        let leafy = scene.season == .autumn && Int.random(in: 0..<3) == 0
        particles.append(Particle(
            pos: CGPoint(x: fromX, y: gy + .random(in: leafy ? 30...120 : 168...250)),   // 바람 줄기는 잎새 위 하늘로
            vel: CGPoint(x: side * speed * (leafy ? 0.7 : 1), y: leafy ? -8 : 0), life: life / (leafy ? 0.7 : 1), maxLife: life / (leafy ? 0.7 : 1),
            text: leafy ? "🍂" : Particle.windStreak,
            color: leafy ? .black : NSColor(calibratedRed: 0.6, green: 0.68, blue: 0.78, alpha: 0.6), size: leafy ? 11 : 26))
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
        if !isHidden, focusEnd == nil { NSSound(named: kind == "fail" ? "Basso" : "Pop")?.play() }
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
        if !restDay, message == nil || message == pendingLink?.message,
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
        hunger = max(0, hunger - dt / 20 * CGFloat([1, 1.4, 2][scene.precipLevel]))   // 많이 올수록 빨리
        thirstNotified = false
        let now = clock()
        guard growth.lastWaterDay != dayString(now), state != .drinking, revive == 0, message == nil else { return }
        let yesterday = look.streakYesterday(today: now, lastWater: growth.lastWaterDay)
        let wasLastLeaf = growth.leaves == 1
        let wiltBefore = CGFloat(min(1, growth.neglect / Config.neglectPerLeaf))
        let change = growth.watered(today: dayString(now), yesterday: yesterday)
        if let gift = look.recordStreak(growth.streak) { pendingGift = gift }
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
        if !isHidden { NSSound(named: "Purr")?.play() }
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
        case .bloomed?: say("🌸 꽃이 피었어요!"); for _ in 0..<5 { spawnHeart() }
        case .lostFlower?: dropLeaf(); if canChat { say("꽃이 졌어요… 물 주세요") }
        case .lostLeaf?: dropLeaf(); if canChat { say("잎이 떨어졌어요… 물 주세요") }
        case .lastLeaf?: dropLeaf(); if canChat { say("🍂 마지막 잎새예요…\n물 주세요") }
        case .fruited?:
            say("\(growth.species == .tomato ? "🍅" : "🌰") \(growth.species.fruitName)가 열렸어요!\n눌러서 따 주세요", duration: 7)
            for _ in 0..<5 { spawnHeart() }
        case .lostFruit?: dropLeaf(); if canChat { say("열매가 떨어졌어요… 물 주세요") }
        case .soggy?: say("💧 물은 이제 충분해요!\n조금 쉬었다 주세요", duration: 7)
        case .overwatered?: say("😵 물이 너무 많아요…\n뿌리가 숨 막혀요. 하루만 쉬어요", duration: 8)
        case .cramped?: if canChat { say("🪴 화분이 좁아요!\n메뉴에서 분갈이해 주세요", duration: 8) }
        case .spring?: say("🌱 봄이다!\n새순이 돋았어요", duration: 7); for _ in 0..<5 { spawnHeart() }
        case .winterRest?: say("❄️ 겨울엔 천천히 자랄게요\n그래도 물은 잊지 마요", duration: 8)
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

    /// 다른 식물로 바꾼다. 지금 식물은 기록을 그대로 맡겨 두고, 전에 키우던 식물이면 이어서 키운다
    func isOpen(_ s: Species) -> Bool { Species.isOpen(s, unlocked: unlocked, current: growth.species, garden: garden) }

    /// 아직 안 키워 본 식물을 열고 바로 심는다 (지금 식물은 정원에 보관).
    /// 처음 한 번은 공짜, 그 뒤로는 지금 화분의 씨앗 하나가 든다
    @discardableResult
    func openSpecies(_ s: Species) -> Bool {
        guard !isOpen(s) else { switchSpecies(s); return true }
        if freePick {
            freePick = false
            SavedState.saveFreePick(false)
        } else {
            guard growth.seeds > 0 else { say("씨앗이 있어야 열 수 있어요\n열매를 따면 생겨요", duration: 6); return false }
            growth.seeds -= 1
        }
        unlocked.insert(s.rawValue)
        SavedState.saveUnlocked(unlocked)
        switchSpecies(s)
        say("🌱 \(s.emoji) \(s.title)\(Korean.hasBatchim(s.title) ? "을" : "를") 열었어요!\n\(s.intro)", duration: 8)
        for _ in 0..<4 { spawnHeart() }
        return true
    }

    func switchSpecies(_ s: Species) {
        guard s != growth.species, isOpen(s) else { return }
        garden[growth.species.rawValue] = growth
        growth = garden.removeValue(forKey: s.rawValue) ?? Growth(species: s, born: dayString(clock()))
        SavedState.saveGarden(garden)
        hunger = min(hunger, 0.3)
        thirstNotified = false
        antic = nil
        saveState()
        say("\(s.emoji) \(s.withObject) 키워요!\n\(s.intro)", duration: 7)
        jump(height: 320)
    }

    /// 받은 씨앗을 심어 같은 식물의 다음 세대를 시작한다
    func sowSeed() {
        guard let next = growth.sowed(today: dayString(clock())) else { say("아직 씨앗이 없어요\n열매를 따면 생겨요"); return }
        growth = next
        hunger = 0.2
        saveState()
        say("🌰 씨앗을 심었어요!\n\(growth.generation)대째 \(growth.species.isWord) · 조금 더 빨리 자라요", duration: 7)
        for _ in 0..<3 { spawnHeart() }
    }

    func repotPlant() {
        guard growth.potSize < 2 else { say("이미 제일 큰 화분이에요"); return }
        guard growth.needsRepot else { say("아직 화분이 넉넉해요\n더 자라면 옮겨 주세요", duration: 6); return }
        _ = growth.repot()
        saveState()
        say("🪴 \(growth.pot.name), \(PotDesign.stageNames[growth.potSize])으로 이사했어요!\n뿌리가 시원해요", duration: 6)
        for _ in 0..<4 { spawnHeart() }
        jump(height: 300)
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
        say("짜잔!")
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
            say("🎁 선물이 왔어요: \(gift.title)!\n(메뉴 › 꾸미기에서 바꿀 수 있어요)", duration: 8)
            for _ in 0..<4 { spawnHeart() }
        }
        routineTimer -= dt
        if routineTimer <= 0 { routineTimer = 1; routine() }

        blinkTimer -= dt
        if blinkTimer <= 0 { blinking = 0.13; blinkTimer = .random(in: 2...5) }
        blinking = max(0, blinking - dt)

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
                    if impact > 1400 { say(Lines.landed.randomElement()!) }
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
                thirstNotified = false
                let now = clock()
                let yesterday = look.streakYesterday(today: now, lastWater: growth.lastWaterDay)
                let wasLastLeaf = growth.leaves == 1
                let wiltBefore = CGFloat(min(1, growth.neglect / Config.neglectPerLeaf))
                let soggyChange = growth.handWatered(today: dayString(now), thirsty: feedThirsty)
                let change = growth.watered(today: dayString(now), yesterday: yesterday)
                if let gift = look.recordStreak(growth.streak) { pendingGift = gift }
                if let soggyChange {
                    applyGrowth(soggyChange)                     // 물을 너무 자주 주면 그 얘기부터
                } else if wasLastLeaf {
                    startRevive(from: wiltBefore, change: change)
                } else if change != nil {
                    applyGrowth(change)
                } else {
                    say(waterOn ? "시원하다!\n당신도 물 한 잔 마셔요 💧" : Lines.fed.randomElement()!)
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
    func mouseOffset(eyeY: CGFloat) -> CGPoint? {
        let m = NSEvent.mouseLocation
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
            return
        }
        // 더블클릭이면 오늘 일정, 한 번이면 (더블클릭이 아닌 게 확실해진 뒤) 쓰다듬기
        pendingClick?.cancel()
        if e.clickCount >= 2 {
            pendingClick = nil
            showToday()
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.pet() }
        pendingClick = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: work)
    }

    // MARK: 그리기

    func draw() {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bw = Config.bodySize.width, bh = Config.bodySize.height
        let decor = look.decorOn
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
        // 바람: 부는 쪽으로 기울고, 세면 크게 흔들린다 (그림이 facing으로 뒤집히니 곱해 준다)
        if decor, sc.windLevel > 0, state != .sleeping, state != .dragging, state != .airborne {
            let lean: CGFloat = sc.windLevel == 2 ? 0.15 : 0.06
            let shake: CGFloat = sc.windLevel == 2 ? 0.07 : 0.03
            bend = sc.windSide * (lean + sin(time * 2.7) * shake + sin(time * 6.1) * shake * 0.4)
            if sc.blizzard { sway += sin(time * 26) * 0.035; tilt += sin(time * 31) * 0.012 }   // 눈보라: 바들바들
        }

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

        // 배경 장식: 마우스가 빈 자리에 오면 비쳐 보이게 흐려진다
        beginBackFade(ctx)
        if sunTime > 0 { drawSun(ctx, alpha: sunK) }

        // 밤하늘 별, 흐린 날 구름 (창 좌표)
        if decor, sc.part == .night, sc.sunny { drawStars(ctx) }
        // 해 질 녘 해와 구름은 모양이 거의 안 바뀐다: 한 번 그려 둔 그림을 붙인다 (그라데이션·투명 레이어를 매 프레임 다시 그리지 않게)
        if decor, sc.part == .evening, sc.sunny {
            let minute = Int((sc.duskProgress * 120).rounded())   // 해는 1분에 한 번만 내려간다
            drawSprite(ctx, key: "sunset|\(minute)", rect: CGRect(x: cx - 128, y: gy - 6, width: 84, height: 70)) { c in
                drawSunset(c, progress: sc.duskProgress)
            }
        }
        if decor, sc.sky == .cloudy {
            let at = CGPoint(x: cx - 82 + sin(time * 0.25) * 8, y: gy + 178)
            let box = CGRect(x: -32, y: -14, width: 64, height: 40)
            drawSprite(ctx, key: "cloud", rect: box.offsetBy(dx: at.x, dy: at.y), anchor: box) { c in
                drawCloud(c, at: .zero)
            }
        }
        endBackFade(ctx)

        // 해 질 녘에는 잎새 전체에 노을빛을 얹는다
        let dusk = decor && sc.part == .evening && sc.sunny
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
        let rainJoy = decor && sc.rainy && species.likesRain
        if rainJoy, state == .idle || state == .walking { droop -= 0.35 }
        // 과습: 물에 불어 축 처진다
        droop += CGFloat(max(0, growth.soggy - 0.3)) * 0.45

        // 화분 크기는 늘 같다 (화면을 더 차지하지 않게). 모양은 고른 디자인, 분갈이 단계는 띠·받침 접시로 보인다
        ctx.saveGState()
        potToView = ctx.ctm.concatenating(baseCTM.inverted())

        drawPot(ctx, design: growth.pot, stage: growth.potSize, line: potLine)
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
            rainJoy: rainJoy, stature: growth.stature(today: dayString(clock())))
        ctx.saveGState()
        let shape: PlantShape
        switch species {
        case .sprout, .sunflower, .tomato: shape = drawStemPlant(ctx, pose, species: species, sc: sc)
        case .cactus: shape = drawCactus(ctx, pose)
        case .pine, .cherry: shape = drawBonsai(ctx, pose, species: species, sc: sc)
        }
        if rainJoy { drawSplashes(ctx, tip: shape.tip) }
        if decor, sc.holiday == .christmas { drawLights(ctx, along: shape.along) }
        ctx.restoreGState()
        plantTop = shape.top

        // 토분 테두리 꾸미기: 여름 선글라스, 리본, 모자
        ctx.saveGState()
        if decor, sc.season == .summer, sc.part == .day || sc.part == .morning, sc.sunny { drawSunglasses(ctx) }
        if look.has(.ribbon) { drawRibbon(ctx) }
        drawHeadwear(ctx, decor: decor, scene: sc)
        ctx.restoreGState()

        // 바닥 소품: 오른쪽 이름표, 왼쪽 기념일 물건
        if look.has(.nameTag) { drawNameTag(ctx) }
        if decor, sc.holiday == .birthday { drawCake(ctx, at: CGPoint(x: -64, y: 0)) }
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
        if (decor && sc.hot) || cpuBusy, state == .idle || state == .walking, antic == nil {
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
        if look.slackOn, let badge = slackBadge {
            drawPill(ctx, badge.isEmpty ? "💬" : "💬 \(badge)", at: CGPoint(x: cx - 80, y: gy + 66))
        }

        // 파티클
        beginBackFade(ctx)
        for p in particles {
            if p.text == Particle.rainStreak {
                // 빗줄기는 떨어지는 방향과 같은 방향의 짧은 선
                let speed = max(1, hypot(p.vel.x, p.vel.y))
                let d = CGPoint(x: p.vel.x / speed * p.size, y: p.vel.y / speed * p.size)
                ctx.setStrokeColor(p.color.withAlphaComponent(p.color.alphaComponent * min(1, p.life / p.maxLife * 1.5)).cgColor)
                ctx.setLineWidth(2); ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: p.pos.x - d.x / 2, y: p.pos.y - d.y / 2))
                ctx.addLine(to: CGPoint(x: p.pos.x + d.x / 2, y: p.pos.y + d.y / 2))
                ctx.strokePath()
                continue
            }
            if p.text == Particle.gustFlake {
                let a = min(1, p.life / p.maxLife * 3)
                let speed = max(1, hypot(p.vel.x, p.vel.y))
                let tail = CGPoint(x: -p.vel.x / speed * p.size * 5, y: -p.vel.y / speed * p.size * 5)
                ctx.setStrokeColor(p.color.withAlphaComponent(0.45 * a).cgColor)
                ctx.setLineWidth(p.size * 0.8); ctx.setLineCap(.round)
                ctx.move(to: p.pos); ctx.addLine(to: CGPoint(x: p.pos.x + tail.x, y: p.pos.y + tail.y)); ctx.strokePath()
                ctx.setFillColor(NSColor.white.withAlphaComponent(a).cgColor)
                let r = CGRect(x: p.pos.x - p.size, y: p.pos.y - p.size, width: p.size * 2, height: p.size * 2)
                ctx.fillEllipse(in: r)
                ctx.setStrokeColor(p.color.withAlphaComponent(a).cgColor); ctx.setLineWidth(1); ctx.strokeEllipse(in: r)
                continue
            }
            if p.text == Particle.windStreak {
                drawWindStreak(ctx, at: p.pos, length: p.size, side: p.vel.x >= 0 ? 1 : -1,
                               alpha: p.color.alphaComponent * min(1, p.life / p.maxLife * 3, (p.maxLife - p.life) * 4))
                continue
            }
            drawText(p.text, at: p.pos, size: p.size, color: p.color.withAlphaComponent(min(1, p.life / p.maxLife * 1.5)))
        }

        endBackFade(ctx)

        // 말풍선
        if let message {
            drawBubble(message, ctx: ctx, top: gy + bob + (plantTop + 24) * sy,
                       roof: (currentScreen.maxY - origin.y) / scale)
        }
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
    func beginBackFade(_ ctx: CGContext) {
        guard backFade > 0, !backFadeOpen else { return }
        backFadeOpen = true
        ctx.saveGState()
        ctx.setAlpha(1 - 0.85 * backFade)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    }
    func endBackFade(_ ctx: CGContext) {
        guard backFadeOpen else { return }
        backFadeOpen = false
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    enum Eyes { case open, closed, happy, round, half, squeeze }
    enum Mouth { case smile, grin, frown, flat, o, yawn, drink }
    enum Brows { case none, sad, focused }

    /// 얼굴: 상태(잠·물·놀람) > 혼자 놀기 > 기분(회의·집중·목마름·만족) 순서로 정한다
    func drawFace(_ ctx: CGContext, thirst: CGFloat, wilt: CGFloat) {
        var eyes = Eyes.open, mouth = Mouth.smile, brows = Brows.none
        var cheek: CGFloat = 1
        var tired = false
        switch state {
        case .sleeping: eyes = .closed; mouth = .flat
        case .happy: eyes = .happy; mouth = .grin; cheek = 1.5
        case .drinking: eyes = .happy; mouth = .drink
        case .dragging, .airborne: eyes = .round; mouth = .o
        case .idle, .walking:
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
            } else if look.decorOn, scene.blizzard {
                eyes = .squeeze; mouth = .o; cheek = 1.5         // 눈보라: 질끈 감고 브르르
            } else if look.decorOn, scene.rainy, !growth.species.likesRain {
                brows = .sad; mouth = .flat                      // 선인장: 비는 별로
            } else if look.decorOn, scene.rainy {
                mouth = .grin; cheek = 1.5                       // 비: 반갑다
            } else if thirst > 0.5 || wilt > 0.35 {
                brows = .sad; mouth = .frown; cheek = 0.4        // 목마름: 시무룩
            } else if hunger < 0.2 {
                mouth = .grin; cheek = 1.6                       // 물 마신 지 얼마 안 됨: 볼 빨간 미소
            }
            switch antic {
            case .yawn?: eyes = .closed; mouth = .yawn
            case .stretch?: eyes = .happy
            case .hum?: eyes = .happy; mouth = .o
            case .doze?: eyes = .half; mouth = .flat; brows = .none
            case nil: break
            }
            if dodge > 0.25, pendingMeeting == nil {
                eyes = dodge > 0.85 ? .squeeze : .round; mouth = .o; brows = .none; cheek = 1.3   // 이크! 놀라 움찔
            }
        }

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
        }
    }

    // MARK: 꾸미기 그리기 (토분 좌표: 바닥 가운데가 원점, 위가 +y)

    func fillStroke(_ ctx: CGContext, _ path: CGPath, _ fill: NSColor, width: CGFloat = 1.6) {
        ctx.setFillColor(fill.cgColor); ctx.addPath(path); ctx.fillPath()
        ctx.setStrokeColor(Config.potLine.cgColor); ctx.setLineWidth(width); ctx.addPath(path); ctx.strokePath()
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
    func drawWindStreak(_ ctx: CGContext, at c: CGPoint, length: CGFloat, side: CGFloat, alpha: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.scaleBy(x: side, y: 1)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.6, green: 0.68, blue: 0.78, alpha: alpha).cgColor)
        ctx.setLineWidth(2); ctx.setLineCap(.round)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -length, y: 0))
        path.addLine(to: CGPoint(x: 0, y: 0))
        path.addCurve(to: CGPoint(x: 2, y: 8), control1: CGPoint(x: 7, y: 0), control2: CGPoint(x: 8, y: 7))
        path.addCurve(to: CGPoint(x: -2, y: 4), control1: CGPoint(x: -1, y: 8.5), control2: CGPoint(x: -2.5, y: 6))
        path.move(to: CGPoint(x: -length * 0.75, y: -6))
        path.addLine(to: CGPoint(x: -length * 0.15, y: -6))
        ctx.addPath(path); ctx.strokePath()
        ctx.restoreGState()
    }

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
        let corner: CGFloat = 6   // 말풍선처럼 살짝만 둥글게 (알약 모양은 너무 동글동글해 보인다)
        let pill = CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner, transform: nil)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor); ctx.addPath(pill); ctx.fillPath()
        ctx.setStrokeColor(Config.lineColor.withAlphaComponent(0.7).cgColor); ctx.setLineWidth(1.4); ctx.addPath(pill); ctx.strokePath()
        str.draw(at: CGPoint(x: r.minX + 7, y: r.minY + 3))
    }

    /// 비 오는 날: 잎 위로 빗방울이 톡톡 튄다 (자리마다 번갈아)
    func drawSplashes(_ ctx: CGContext, tip: CGPoint) {
        let spots = [CGPoint(x: -38, y: 102), CGPoint(x: 34, y: 118), CGPoint(x: tip.x + 4, y: tip.y + 36)]
        for (i, p) in spots.enumerated() {
            let on = sin(time * 2.6 + CGFloat(i) * 2.1)
            guard on > 0.2 else { continue }
            ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.65, blue: 0.9, alpha: 0.9 * on).cgColor)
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

    /// 화분: 받침 접시(큰 화분) → 몸통과 무늬 → 단계 띠(중간 화분부터) → 손잡이·다리 같은 덧붙이 → 테두리
    func drawPot(_ ctx: CGContext, design d: PotDesign, stage: Int, line: CGColor) {
        let body = d.bodyPath
        if stage >= 2 {
            // 받침 접시
            let saucer = CGPath(roundedRect: CGRect(x: -41, y: -4, width: 82, height: 10), cornerWidth: 5, cornerHeight: 5, transform: nil)
            ctx.setFillColor(d.accent.cgColor); ctx.addPath(saucer); ctx.fillPath()
            ctx.setStrokeColor(line); ctx.setLineWidth(2); ctx.addPath(saucer); ctx.strokePath()
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor); ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: -35, y: 3)); ctx.addLine(to: CGPoint(x: 35, y: 3)); ctx.strokePath()
        }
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
        if stage >= 1 {
            // 단계 띠: 테두리 밑에 굵게
            let top = d.rimRect.minY
            ctx.setFillColor(d.accent.cgColor); ctx.fill(CGRect(x: -40, y: top - 9, width: 80, height: 9))
            ctx.setStrokeColor(line); ctx.setLineWidth(1.8)
            ctx.move(to: CGPoint(x: -40, y: top - 9)); ctx.addLine(to: CGPoint(x: 40, y: top - 9)); ctx.strokePath()
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.8).cgColor)
            for k in 0..<7 { ctx.fillEllipse(in: CGRect(x: -27 + CGFloat(k) * 9 - 1.8, y: top - 6.3, width: 3.6, height: 3.6)) }
        }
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

    func drawSunglasses(_ ctx: CGContext) {
        let dark = NSColor(calibratedWhite: 0.16, alpha: 0.95)
        for x in [CGFloat(-12), 5] {
            let lens = CGPath(roundedRect: CGRect(x: x, y: 47, width: 13, height: 8), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
            ctx.setFillColor(dark.cgColor); ctx.addPath(lens); ctx.fillPath()
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.6).cgColor); ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: x + 3, y: 53)); ctx.addLine(to: CGPoint(x: x + 6, y: 50.5)); ctx.strokePath()
        }
        ctx.setStrokeColor(dark.cgColor); ctx.setLineWidth(1.8)
        ctx.move(to: CGPoint(x: 1, y: 52)); ctx.addQuadCurve(to: CGPoint(x: 5, y: 52), control: CGPoint(x: 3, y: 54)); ctx.strokePath()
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

    /// 줄기가 있는 식물: 새싹, 해바라기, 방울토마토
    func drawStemPlant(_ ctx: CGContext, _ f: PlantPose, species: Species, sc: Scene) -> PlantShape {
        let tall: CGFloat = species == .sunflower ? 140 : species == .tomato ? 116 : 120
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
        let stemBase = species == .tomato ? NSColor(calibratedRed: 0.36, green: 0.56, blue: 0.27, alpha: 1) : Config.stemColor
        let stemColor = stemBase.blended(withFraction: f.wilt * 0.5, of: Config.witheredColor) ?? stemBase
        ctx.setStrokeColor(stemColor.cgColor); ctx.setLineWidth(3 * thick); ctx.addPath(stem); ctx.strokePath()

        // 잎: 기본 세 장(왼쪽 아래·오른쪽 가운데·맨 위), 자라면 4·5번째가 붙고 시들면 맨 위 한 장만 남는다
        let baseLeaf: NSColor
        switch species {
        case .tomato: baseLeaf = NSColor(calibratedRed: 0.34, green: 0.6, blue: 0.29, alpha: 1)
        case .sunflower: baseLeaf = NSColor(calibratedRed: 0.42, green: 0.68, blue: 0.3, alpha: 1)
        default: baseLeaf = Config.leafColor
        }
        let leafColor = f.tint(baseLeaf)
        let size = (species == .sunflower ? 1.18 : species == .tomato ? 0.92 : 1) * (1 - 0.14 * f.stature)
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
            if species == .tomato {
                // 토마토 잎은 작은 잎이 곁에 하나 더 붙은 겹잎
                drawLeaf(ctx, at: p, angle: angle + sag + 0.55 * droopSign, length: length * size * curl * 0.55, color: color, line: line)
            }
            drawLeaf(ctx, at: p, angle: angle + sag, length: length * size * curl, color: color, line: line,
                     tip: f.autumnTip, dew: (f.dew && slot == 2) || f.rainJoy)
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
        } else {
            leaf(2, at: tip, angle: .pi / 2 + 0.2 + droop * 1.6 + sway * 1.5, length: 32, droopSign: 1)
            if species == .sprout, growth.flower { drawFlower(ctx, at: CGPoint(x: tip.x - 2, y: tip.y + 8)) }
        }

        // 방울토마토: 노란 꽃과 빨간 열매 / 새싹: 씨앗 꼬투리
        if species == .tomato {
            if growth.flower {
                let a = onStem(0.52), b = onStem(0.8)
                drawTinyFlower(ctx, at: CGPoint(x: a.x - 13, y: a.y + 6))
                drawTinyFlower(ctx, at: CGPoint(x: b.x + 12, y: b.y + 4))
            }
            let spots = [onStem(0.58), onStem(0.74), onStem(0.45)]
            let offsets = [CGPoint(x: 15, y: -9), CGPoint(x: -15, y: -8), CGPoint(x: -14, y: -9)]
            for i in 0..<min(growth.fruit, 3) {
                drawTomato(ctx, at: CGPoint(x: spots[i].x + offsets[i].x, y: spots[i].y + offsets[i].y), wilt: f.wilt)
            }
        }
        if species == .sprout, growth.fruit > 0 { drawPod(ctx, from: onStem(0.6)) }
        return PlantShape(tip: tip, top: top, along: onStem)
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

    /// 토마토 꽃: 작은 노란 별
    func drawTinyFlower(_ ctx: CGContext, at c: CGPoint) {
        ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.86, blue: 0.25, alpha: 1).cgColor)
        for i in 0..<5 {
            let a = CGFloat(i) / 5 * 2 * .pi
            ctx.fillEllipse(in: CGRect(x: c.x + cos(a) * 3 - 2.2, y: c.y + sin(a) * 3 - 2.2, width: 4.4, height: 4.4))
        }
        ctx.setFillColor(NSColor(calibratedRed: 0.9, green: 0.6, blue: 0.1, alpha: 1).cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - 1.5, y: c.y - 1.5, width: 3, height: 3))
    }

    /// 방울토마토 열매: 꼭지가 달린 빨간 구슬
    func drawTomato(_ ctx: CGContext, at c: CGPoint, wilt: CGFloat) {
        ctx.setStrokeColor(Config.leafLine.cgColor); ctx.setLineWidth(1.5)
        ctx.move(to: CGPoint(x: c.x, y: c.y + 5)); ctx.addLine(to: CGPoint(x: c.x + 1, y: c.y + 11)); ctx.strokePath()
        let red = NSColor(calibratedRed: 0.93, green: 0.26, blue: 0.2, alpha: 1)
        let r = CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)
        fillStroke(ctx, CGPath(ellipseIn: r, transform: nil), red.blended(withFraction: wilt * 0.5, of: Config.witheredColor) ?? red, width: 1.4)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.7).cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - 3.5, y: c.y + 1, width: 3, height: 2.4))
        ctx.setStrokeColor(NSColor(calibratedRed: 0.3, green: 0.55, blue: 0.25, alpha: 1).cgColor); ctx.setLineWidth(1.6)
        for a in [CGFloat(0.4), 1.57, 2.7] {
            ctx.move(to: CGPoint(x: c.x, y: c.y + 5)); ctx.addLine(to: CGPoint(x: c.x + cos(a) * 4, y: c.y + 5 + sin(a) * 1.5 - 1)); ctx.strokePath()
        }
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

    /// 분재: S자로 휜 굵은 줄기에 구름 모양 잎뭉치(가지 수만큼)가 붙는다
    func drawBonsai(_ ctx: CGContext, _ f: PlantPose, species: Species, sc: Scene) -> PlantShape {
        if species == .cherry { return drawCherry(ctx, f, sc: sc) }
        let n = f.n
        let grow = 1 + 0.1 * f.stature
        let lean = f.sway + f.bend
        // 흙선(테두리 윗면) 아래로는 그리지 않는다: 밑동이 화분 앞을 덮지 않고 흙에 박혀 보이게
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: CGRect(x: -200, y: 57.5, width: 400, height: 400))
        // 줄기: 흙에서 왼쪽으로 휘었다가 오른쪽으로 돌아와 꼭대기로
        let p0 = CGPoint(x: 4, y: 55)
        let c1 = CGPoint(x: -24, y: 78)
        let c2 = CGPoint(x: 28 + lean * 6, y: 100 * grow)
        let p3 = CGPoint(x: -4 + lean * 16, y: 56 + 76 * grow - f.droop * 6)
        func trunk(_ t: CGFloat) -> CGPoint {
            let u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            return CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * p3.x, y: a * p0.y + b * c1.y + c * c2.y + d * p3.y)
        }
        let barkBase = NSColor(calibratedRed: 0.52, green: 0.36, blue: 0.23, alpha: 1)
        let bark = barkBase.blended(withFraction: f.wilt * 0.4, of: NSColor(calibratedWhite: 0.55, alpha: 1)) ?? barkBase
        let barkLine = NSColor(calibratedRed: 0.3, green: 0.2, blue: 0.12, alpha: 1)

        // 잎뭉치 자리: 꼭대기, 왼쪽 가운데, 오른쪽 위, 오른쪽 아래, 왼쪽 위 순으로 늘어난다
        let slots: [(t: CGFloat, dx: CGFloat, dy: CGFloat, w: CGFloat, h: CGFloat)] = [
            (1.0, 0, 8, 48, 20), (0.42, -36, 4, 40, 17), (0.7, 32, 6, 38, 16), (0.24, 30, 8, 30, 14), (0.86, -30, 8, 32, 14)]
        var pads: [CGPoint] = []
        for i in 0..<n {
            let s = slots[i]
            let at = trunk(s.t)
            let wobble = sin(time * 1.3 + CGFloat(i) * 1.7) * 1.2
            pads.append(CGPoint(x: at.x + s.dx * grow + f.bend * 12 + wobble, y: at.y + s.dy - f.droop * 6))
        }

        // 가지 (줄기 뒤)
        ctx.setLineCap(.round)
        for i in 1..<max(1, n) {
            let from = trunk(slots[i].t), to = pads[i]
            let mid = CGPoint(x: (from.x + to.x) / 2, y: max(from.y, to.y) + 4)
            let path = CGMutablePath(); path.move(to: from); path.addQuadCurve(to: to, control: mid)
            ctx.setStrokeColor(barkLine.cgColor); ctx.setLineWidth(6.5); ctx.addPath(path); ctx.strokePath()
            ctx.setStrokeColor(bark.cgColor); ctx.setLineWidth(3.8); ctx.addPath(path); ctx.strokePath()
        }
        // 줄기: 아래는 굵고 위로 갈수록 가늘게
        let steps = 24
        for pass in 0..<2 {
            ctx.setStrokeColor((pass == 0 ? barkLine : bark).cgColor)
            for i in 0..<steps {
                let t0 = CGFloat(i) / CGFloat(steps), t1 = CGFloat(i + 1) / CGFloat(steps)
                ctx.setLineWidth((15 - 10 * t0) + (pass == 0 ? 3 : 0))
                ctx.move(to: trunk(t0)); ctx.addLine(to: trunk(t1)); ctx.strokePath()
            }
        }
        // 드러난 뿌리
        ctx.setStrokeColor(barkLine.cgColor); ctx.setLineWidth(2.2)
        for dx in [CGFloat(-9), 15] {
            ctx.move(to: CGPoint(x: p0.x + dx * 0.3, y: 60)); ctx.addQuadCurve(to: CGPoint(x: p0.x + dx, y: 58), control: CGPoint(x: p0.x + dx * 0.7, y: 61)); ctx.strokePath()
        }
        // 나무껍질 무늬: 비스듬한 갈라짐
        ctx.setStrokeColor(barkLine.withAlphaComponent(0.45).cgColor); ctx.setLineWidth(1)
        for t in [CGFloat(0.12), 0.3, 0.52] {
            let a = trunk(t)
            ctx.move(to: CGPoint(x: a.x - 3, y: a.y - 2)); ctx.addLine(to: CGPoint(x: a.x + 2, y: a.y + 3)); ctx.strokePath()
        }

        // 철마다: 봄 연두 새순과 송홧가루, 여름 짙고 풍성, 가을 묵은 솔잎이 누레져 떨어짐, 겨울 청록에 눈 모자
        let ps = plantSeason(sc)
        let season: Season? = ps.on ? ps.season : nil
        let padBase: NSColor
        switch season {
        case .summer?: padBase = NSColor(calibratedRed: 0.16, green: 0.5, blue: 0.26, alpha: 1)
        case .winter?: padBase = NSColor(calibratedRed: 0.18, green: 0.4, blue: 0.34, alpha: 1)
        case .spring?: padBase = NSColor(calibratedRed: 0.28, green: 0.52, blue: 0.3, alpha: 1)
        case .autumn?: padBase = NSColor(calibratedRed: 0.34, green: 0.48, blue: 0.26, alpha: 1)
        default: padBase = NSColor(calibratedRed: 0.22, green: 0.46, blue: 0.28, alpha: 1)
        }
        let lush: CGFloat = season == .summer ? 1.08 : 1
        for (i, c) in pads.enumerated() {
            let s = slots[i]
            let doomed = i == n - 1 && n > 1
            let w = s.w * grow * lush * (1 - f.wilt * 0.15), h = s.h * lush * (1 - f.droop * 0.2)
            var color = f.tint(padBase)
            if doomed { color = color.blended(withFraction: f.wilt * 0.7, of: Config.witheredColor) ?? color }
            if season == .autumn {
                // 안쪽 묵은 솔잎: 잎뭉치 아래로 누런 솔잎이 비친다
                ctx.setStrokeColor(NSColor(calibratedRed: 0.82, green: 0.66, blue: 0.3, alpha: 1).cgColor); ctx.setLineWidth(1.6)
                for k in 0..<6 {
                    let x = c.x + (CGFloat(k) - 2.5) * w * 0.15
                    ctx.move(to: CGPoint(x: x, y: c.y - h * 0.2)); ctx.addLine(to: CGPoint(x: x + (k % 2 == 0 ? -2.5 : 2.5), y: c.y - h * 0.2 - 5)); ctx.strokePath()
                }
            }
            drawPad(ctx, at: c, w: w, h: h, color: color,
                    line: Config.leafLine.blended(withFraction: f.wilt * 0.6, of: Config.potLine) ?? Config.leafLine, needles: true)
            if season == .autumn {
                // 겉에도 누런 솔잎 몇 가닥
                ctx.setStrokeColor(NSColor(calibratedRed: 0.88, green: 0.72, blue: 0.32, alpha: 1).cgColor); ctx.setLineWidth(1.2)
                for k in [-0.3, 0.05, 0.28] as [CGFloat] {
                    let x = c.x + w * k
                    ctx.move(to: CGPoint(x: x, y: c.y - 1)); ctx.addLine(to: CGPoint(x: x - 3, y: c.y + 3)); ctx.strokePath()
                    ctx.move(to: CGPoint(x: x, y: c.y - 1)); ctx.addLine(to: CGPoint(x: x + 3, y: c.y + 3)); ctx.strokePath()
                }
            }
            if season == .winter { drawSnowCap(ctx, at: c, w: w, h: h) }
            if growth.flower || season == .spring {
                // 새순(솔순): 잎뭉치 위로 솟은 연두색 촛대
                ctx.setStrokeColor(NSColor(calibratedRed: 0.78, green: 0.86, blue: 0.5, alpha: 1).cgColor); ctx.setLineWidth(3)
                for k in [-0.25, 0.1, 0.32] as [CGFloat] {
                    ctx.move(to: CGPoint(x: c.x + s.w * k, y: c.y + s.h * 0.45)); ctx.addLine(to: CGPoint(x: c.x + s.w * k, y: c.y + s.h * 0.45 + 6)); ctx.strokePath()
                }
            }
        }
        // 열매: 잎뭉치 아래에 매달린다
        for i in 0..<min(growth.fruit, min(3, pads.count)) {
            let c = pads[i]
            let at = CGPoint(x: c.x + (i % 2 == 0 ? 8 : -8), y: c.y - slots[i].h * 0.45 - 6)
            // 솔방울
            let cone = CGPath(ellipseIn: CGRect(x: at.x - 4.5, y: at.y - 6, width: 9, height: 12), transform: nil)
            fillStroke(ctx, cone, NSColor(calibratedRed: 0.6, green: 0.42, blue: 0.24, alpha: 1), width: 1.2)
            ctx.setStrokeColor(barkLine.withAlphaComponent(0.6).cgColor); ctx.setLineWidth(0.9)
            for y in [CGFloat(-2.5), 1, 4] { ctx.move(to: CGPoint(x: at.x - 3.5, y: at.y + y)); ctx.addLine(to: CGPoint(x: at.x + 3.5, y: at.y + y - 1.5)); ctx.strokePath() }
        }
        if season == .spring {
            // 송홧가루: 노란 가루가 잎뭉치 둘레에서 살랑 떠다닌다
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.86, blue: 0.3, alpha: 0.85).cgColor)
            for k in 0..<10 {
                let phase = (time * 0.12 + CGFloat(k) * 0.29).truncatingRemainder(dividingBy: 1)
                let base = pads[k % pads.count]
                let x = base.x - 20 + CGFloat((k * 31) % 40) + sin(time * 0.8 + CGFloat(k)) * 8 + phase * 30
                let y = base.y + 10 + sin(time * 0.6 + CGFloat(k) * 2) * 10 - phase * 20
                let r: CGFloat = 1.2 + CGFloat(k % 3) * 0.5
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        } else if season == .autumn {
            // 떨어지는 갈색 솔잎 (두 가닥이 붙은 V자)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.66, green: 0.46, blue: 0.24, alpha: 0.9).cgColor); ctx.setLineWidth(1.1)
            for k in 0..<5 {
                let phase = (time * 0.13 + CGFloat(k) * 0.21).truncatingRemainder(dividingBy: 1)
                let x = -45 + CGFloat((k * 41) % 90) + sin(time * 1.2 + CGFloat(k)) * 6
                let y = 140 - phase * 80
                ctx.saveGState(); ctx.translateBy(x: x, y: y); ctx.rotate(by: time * 1.5 + CGFloat(k))
                ctx.move(to: CGPoint(x: -3, y: 4)); ctx.addLine(to: .zero); ctx.addLine(to: CGPoint(x: 3, y: 4)); ctx.strokePath()
                ctx.restoreGState()
            }
        }
        let apex = pads.first ?? p3
        return PlantShape(tip: apex, top: apex.y + (season == .winter ? 20 : 16), along: trunk)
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

        let trunk = bez(CGPoint(x: 6, y: 55), CGPoint(x: -34, y: 72), CGPoint(x: 30 + lean * 6, y: 92 * grow),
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
        let spring = decor && ps.season == .spring && !bare
        if bloom || spring {
            petalCarpet(ctx)
            // 봄바람에 휘날리는 벚꽃잎: 오른쪽으로 비스듬히 흘러가며 뱅글뱅글 돈다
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
        ctx.setLineCap(.round)
        for pass in 0..<2 {
            ctx.setStrokeColor((pass == 0 ? line : bark).cgColor)
            for i in 0..<(pts.count - 1) {
                let t = CGFloat(i) / CGFloat(pts.count - 1)
                ctx.setLineWidth(w0 + (w1 - w0) * t + (pass == 0 ? 3 : 0))
                ctx.move(to: pts[i]); ctx.addLine(to: pts[i + 1]); ctx.strokePath()
            }
        }
        ctx.setStrokeColor(NSColor(calibratedRed: 0.8, green: 0.64, blue: 0.58, alpha: 0.85).cgColor); ctx.setLineWidth(1.1)
        for i in stride(from: 1, to: pts.count - 1, by: 2) {
            let t = CGFloat(i) / CGFloat(pts.count - 1), half = (w0 + (w1 - w0) * t) * 0.3
            ctx.move(to: CGPoint(x: pts[i].x - half, y: pts[i].y)); ctx.addLine(to: CGPoint(x: pts[i].x + half, y: pts[i].y)); ctx.strokePath()
        }
    }

    /// 3차 베지어 곡선을 n등분한 점들
    func bez(_ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p3: CGPoint, _ n: Int = 18) -> [CGPoint] {
        (0...n).map { i in
            let t = CGFloat(i) / CGFloat(n), u = 1 - t
            return CGPoint(x: u * u * u * p0.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p3.x,
                           y: u * u * u * p0.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p3.y)
        }
    }

    /// 겨울 소나무: 잎뭉치 봉우리마다 소복이 얹힌 눈
    func drawSnowCap(_ ctx: CGContext, at c: CGPoint, w: CGFloat, h: CGFloat) {
        let cap = CGMutablePath()
        for k in 0..<4 {
            let x = c.x + (CGFloat(k) - 1.5) * w * 0.24
            let y = c.y + h * 0.32 + (k % 2 == 0 ? 0 : 3)
            cap.addEllipse(in: CGRect(x: x - w * 0.15, y: y - 2, width: w * 0.3, height: h * 0.4))
        }
        cap.addRoundedRect(in: CGRect(x: c.x - w * 0.42, y: c.y + h * 0.26, width: w * 0.84, height: h * 0.2), cornerWidth: 3, cornerHeight: 3)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.7, green: 0.8, blue: 0.92, alpha: 1).cgColor); ctx.setLineWidth(2.2); ctx.addPath(cap); ctx.strokePath()
        ctx.setFillColor(NSColor.white.cgColor); ctx.addPath(cap); ctx.fillPath()
        ctx.endTransparencyLayer()
    }

    /// 분재 잎뭉치: 둥근 봉우리 네 개를 겹친 구름 모양. 소나무는 솔잎 결을 긋는다
    func drawPad(_ ctx: CGContext, at c: CGPoint, w: CGFloat, h: CGFloat, color: NSColor, line: NSColor, needles: Bool) {
        let pad = CGMutablePath()
        pad.addEllipse(in: CGRect(x: c.x - w / 2, y: c.y - h * 0.45, width: w, height: h * 0.7))
        for k in 0..<4 {
            let x = c.x + (CGFloat(k) - 1.5) * w * 0.24
            let y = c.y + (k % 2 == 0 ? 0 : 3)
            pad.addEllipse(in: CGRect(x: x - w * 0.19, y: y - h * 0.4, width: w * 0.38, height: h * 0.85))
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setStrokeColor(line.cgColor); ctx.setLineWidth(3.4); ctx.addPath(pad); ctx.strokePath()   // 바깥선만 남도록 굵게 긋고
        ctx.setFillColor(color.cgColor); ctx.addPath(pad); ctx.fillPath()
        ctx.endTransparencyLayer()
        let light = color.blended(withFraction: 0.3, of: .white) ?? color
        ctx.setStrokeColor(light.cgColor); ctx.setLineWidth(1.1)
        if needles {
            for k in 0..<7 {
                let x = c.x + (CGFloat(k) - 3) * w * 0.12
                let y = c.y + (k % 2 == 0 ? 1 : 4)
                ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x - 3, y: y + 4)); ctx.strokePath()
                ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x + 3, y: y + 4)); ctx.strokePath()
            }
        } else {
            ctx.setFillColor(light.cgColor)
            for k in 0..<5 {
                ctx.fillEllipse(in: CGRect(x: c.x + (CGFloat(k) - 2) * w * 0.17 - 1.5, y: c.y + (k % 2 == 0 ? 2 : -1), width: 3, height: 3))
            }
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
    private(set) var authorized = false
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
        let handler: (Bool, Error?) -> Void = { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.authorized = granted
                self?.check()
            }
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

/// 창 목록(이름은 보지 않고 위치·층·주인 앱만)으로 발표·전체화면·화면 공유를 알아챈다. 화면 기록 권한이 필요 없다
enum PresentationDetector {
    /// 화면 공유 중에 화면 전체를 테두리로 덮는 앱들
    static let sharingApps = ["zoom.us", "Microsoft Teams", "Slack", "Webex", "Cisco Webex Meetings", "Discord", "Around", "Tuple", "Pop"]
    /// 늘 화면 전체를 덮는 시스템 창은 빼고 본다
    static let systemOwners: Set<String> = ["Window Server", "Dock", "WindowManager", "Control Center", "Notification Center",
                                            "SystemUIServer", "Spotlight", "loginwindow", "screencaptureui", "TextInputMenuAgent"]

    static func isPresenting(windows: [[String: Any]], screen: CGRect, ownPID: pid_t, frontPID: pid_t?) -> Bool {
        for w in windows {
            guard let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != ownPID,
                  let owner = w[kCGWindowOwnerName as String] as? String, !systemOwners.contains(owner),
                  let layer = (w[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            let alpha = (w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            guard alpha > 0, abs(bounds.minX - screen.minX) <= 2, abs(bounds.minY - screen.minY) <= 2,
                  abs(bounds.width - screen.width) <= 2, abs(bounds.height - screen.height) <= 2 else { continue }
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

    static func check(petCenter: CGPoint) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(petCenter) }) ?? NSScreen.main,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        return isPresenting(windows: list, screen: cgFrame(of: screen), ownPID: ProcessInfo.processInfo.processIdentifier,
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
    var focusItem: NSMenuItem!
    var hideItem: NSMenuItem!
    var growthItem: NSMenuItem!
    var waterItem: NSMenuItem!
    var hotKey: HotKey?
    // 하위 메뉴: 내 화분(돌보기) · 꾸미기(모습) · 알림·일과 · 설정. 메뉴를 열 때마다 새로 채운다
    let potMenu = NSMenu()
    let decorMenu = NSMenu()
    let routineMenu = NSMenu()
    let settingsMenu = NSMenu()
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
            guard self?.pet.restDay == false else { return }   // 쉬는 날엔 회의 알림도 쉰다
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

    /// 메뉴바 메뉴: 상태 한 줄 → 자주 하는 일 → 일정 → 하위 메뉴 넷 → 종료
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
        menu.addItem(withTitle: "📋 오늘 일정 보기 (더블클릭)", action: #selector(showToday), keyEquivalent: "").target = self
        nextMeetingItem = menu.addItem(withTitle: "📅 다음 회의", action: #selector(openCalendarSettings), keyEquivalent: "")
        nextMeetingItem.target = self
        menu.addItem(.separator())
        for (title, sub) in [("🪴 내 화분", potMenu), ("🎀 꾸미기", decorMenu), ("⏰ 알림·일과", routineMenu), ("⚙️ 설정", settingsMenu)] {
            sub.autoenablesItems = false
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sub
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "잎새 보내기 (종료)", action: #selector(quit), keyEquivalent: "q").target = self
        return menu
    }

    func monitor() {
        pet.updateSlack(pet.look.slackOn ? SlackBadge.read() : nil)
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
            focusItem.title = "🎯 집중 \(Int(Config.focusLength / 60))분"
        }
        growthItem.title = AppDelegate.growthLine(pet.growth)
        waterItem.title = AppDelegate.waterTitle(hunger: pet.hunger, rate: pet.growth.species.thirstRate,
                                                 restDay: pet.restDay, neglect: pet.growth.neglect)
        rebuildPotMenu()
        rebuildDecorMenu()
        rebuildRoutineMenu()
        rebuildSettingsMenu()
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

    /// 꾸미기 하위 메뉴: 소품(잠긴 것은 조건 표시), 모습 켜고 끄기, 날씨 지역, 생일
    /// "🌵 선인장 2대째 · 잎 4장 · 🌸 · 🍅 2 · 연속 5일 · ☀️ 1/4 · 💧 과습"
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

    static func growthLine(_ g: Growth) -> String {
        var parts = ["\(g.species.emoji) \(g.species.title)\(g.generation > 1 ? " \(g.generation)대째" : "")"]
        let branchy = g.species == .cactus || g.species.isBonsai
        parts.append("\(branchy ? "가지" : "잎") \(g.leaves)\(branchy ? "개" : "장")")
        if g.flower { parts.append("🌸") }
        if g.fruit > 0 { parts.append("\(g.species == .tomato ? "🍅" : "🌰") \(g.fruit)") }
        parts.append("연속 \(g.streak)일")
        parts.append("☀️ \(g.sun % 4)/4")
        if g.soggy >= 0.4 { parts.append("💧 과습") }
        if g.needsRepot { parts.append("🪴 좁아요") }
        return parts.joined(separator: " · ")
    }

    /// 내 화분: 열매 따기 · 분갈이 · 씨앗 심기 → 다른 식물 키우기 (식물 목록은 하위 메뉴)
    func rebuildPotMenu() {
        potMenu.removeAllItems()
        let g = pet.growth
        let fruit = potMenu.addItem(withTitle: g.fruit > 0 ? "🧺 열매 따기 · \(g.fruit)개 (잎새를 눌러도 돼요)" : "🧺 딸 열매 없음",
                                    action: #selector(harvest), keyEquivalent: "")
        fruit.target = self
        fruit.isEnabled = g.fruit > 0
        let potNames = PotDesign.stageNames
        let repot = potMenu.addItem(withTitle: g.potSize >= 2 ? "🪴 분갈이 끝 (큰 화분)"
                                    : "🪴 분갈이하기 (\(potNames[g.potSize]) → \(potNames[g.potSize + 1]))\(g.needsRepot ? " ← 좁아요!" : "")",
                                    action: #selector(repot), keyEquivalent: "")
        repot.target = self
        repot.isEnabled = g.potSize < 2
        let sow = potMenu.addItem(withTitle: g.seeds > 0 ? "🌰 씨앗 심기 · \(g.generation + 1)대째 시작, 더 빨리 자라요 (씨앗 \(g.seeds)개)" : "🌰 씨앗 없음 (열매를 따면 생겨요)",
                                  action: #selector(sowSeed), keyEquivalent: "")
        sow.target = self
        sow.isEnabled = g.seeds > 0
        potMenu.addItem(.separator())

        let speciesMenu = NSMenu()
        speciesMenu.autoenablesItems = false
        for s in Species.allCases {
            let item: NSMenuItem
            if pet.isOpen(s) {
                let kept = s == g.species ? g : pet.garden[s.rawValue]
                let note = kept.map { "잎 \($0.leaves) · 연속 \($0.streak)일" } ?? "새로 심기"
                item = speciesMenu.addItem(withTitle: "\(s.emoji) \(s.title) — \(s.intro) (\(note))", action: #selector(chooseSpecies(_:)), keyEquivalent: "")
            } else {
                // 아직 안 키워 본 식물: 처음 한 번은 공짜, 그 뒤엔 씨앗 하나로 연다
                let can = pet.freePick || g.seeds > 0
                let how = pet.freePick ? "처음 한 번은 씨앗 없이 열기" : g.seeds > 0 ? "씨앗 1개로 열기" : "열매를 따서 씨앗을 모으면 열려요"
                item = speciesMenu.addItem(withTitle: "🔒 \(s.emoji) \(s.title) — \(s.intro) (\(how))", action: can ? #selector(openSpecies(_:)) : nil, keyEquivalent: "")
                item.isEnabled = can
            }
            item.target = self
            item.representedObject = s.rawValue
            item.state = s == g.species ? .on : .off
        }
        potMenu.addItem(withTitle: "🌱 다른 식물 키우기 · 지금 \(g.species.emoji) \(g.species.title)", action: nil, keyEquivalent: "").submenu = speciesMenu
    }

    /// 지금 키우는 식물의 철 모습을 고정하거나(봄·여름·가을·겨울) 시간 따라가기로 되돌린다
    @objc func lockSeason(_ sender: NSMenuItem) {
        let season = (sender.representedObject as? String).flatMap(Season.init(rawValue:))
        pet.growth.pinnedSeason = season
        pet.saveState()
        pet.say(season.map { "\($0.label) 모습으로 있을게요" } ?? "🕰 계절 따라 모습을 바꿀게요", duration: 5)
        rebuildDecorMenu()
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
        rebuildDecorMenu()
    }

    /// 잠긴 식물을 씨앗 하나로 열기 (확인을 받고)
    @objc func openSpecies(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let s = Species(rawValue: raw) else { return }
        let g = pet.growth
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        let free = pet.freePick
        alert.messageText = free ? "\(s.emoji) \(s.withObject) 열까요?" : "씨앗 하나로 \(s.emoji) \(s.withObject) 열까요?"
        let cost = free ? "처음 한 번은 씨앗 없이 열 수 있어요. 다음부터는 열매에서 받은 씨앗이 하나씩 들어요."
                        : "남는 씨앗 \(g.seeds - 1)개."
        alert.informativeText = "\(s.intro)\n지금 \(g.species.title)\(Korean.hasBatchim(g.species.title) ? "은" : "는") 그대로 정원에 보관되고, 한 번 연 식물은 언제든 다시 고를 수 있어요.\n\(cost)"
        alert.addButton(withTitle: "열고 심기")
        alert.addButton(withTitle: "취소")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        pet.openSpecies(s)
        rebuildPotMenu()
    }

    @objc func chooseSpecies(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let s = Species(rawValue: raw) else { return }
        pet.switchSpecies(s)
    }
    /// 분갈이: 옮길 수 있을 때 새 화분 디자인을 고르게 한 뒤 옮긴다 (지금 디자인이 기본값)
    @objc func repot() {
        let g = pet.growth
        guard g.potSize < 2, g.needsRepot else { pet.repotPlant(); return }   // 못 옮기는 까닭은 잎새가 말해 준다
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "\(PotDesign.stageNames[g.potSize + 1])으로 분갈이할까요?"
        alert.informativeText = "옮겨 심을 화분을 골라 주세요. 크기는 그대로고, 단계 표시(띠·받침)가 붙어요."
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 220, height: 26), pullsDown: false)
        for d in PotDesign.allCases { popup.addItem(withTitle: d.name); popup.lastItem?.representedObject = d.rawValue }
        popup.selectItem(withTitle: g.pot.name)
        alert.accessoryView = popup
        alert.addButton(withTitle: "옮기기")
        alert.addButton(withTitle: "취소")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let raw = popup.selectedItem?.representedObject as? String, let d = PotDesign(rawValue: raw) { pet.growth.pot = d }
        pet.repotPlant()
    }

    @objc func choosePot(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let d = PotDesign(rawValue: raw) else { return }
        pet.growth.pot = d
        pet.saveState()
        pet.say("🏺 \(d.name)\(Korean.hasBatchim(d.name) ? "으로" : "로") 바꿨어요!", duration: 5)
        rebuildDecorMenu()
    }
    @objc func harvest() { pet.pet() }
    @objc func sowSeed() {
        let g = pet.growth
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "씨앗을 심을까요?"
        var next = g; next.generation += 1
        alert.informativeText = "지금 \(g.species.title)\(Korean.hasBatchim(g.species.title) ? "은" : "는") 씨앗에게 자리를 내주고, \(next.generation)대째가 작은 화분에서 새로 자라요. 잎·꽃·연속 기록은 처음부터 시작해요.\n\n대를 이은 만큼 더 빨리 자라요: 새 잎은 \(next.leafEvery(winter: false))일마다, 꽃은 연속 \(next.bloomAt)일, 열매는 연속 \(next.fruitAt)일부터. (지금 \(g.leafEvery(winter: false))일 · \(g.bloomAt)일 · \(g.fruitAt)일)\n씨앗은 아직 안 키워 본 식물을 여는 데도 쓸 수 있어요."
        alert.addButton(withTitle: "심기")
        alert.addButton(withTitle: "취소")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        pet.sowSeed()
    }

    /// 꾸미기: 이 화분의 모습(이름표·화분 디자인·모습 고정) → 소품 → 전체 모습(계절 꾸밈·투명도)
    func rebuildDecorMenu() {
        decorMenu.removeAllItems()
        let look = pet.look
        let g = pet.growth
        decorMenu.addItem(withTitle: "✏️ 이름표 이름 · \(g.tagName)…", action: #selector(setTagName), keyEquivalent: "").target = self
        let designMenu = NSMenu()
        for d in PotDesign.allCases {
            let item = designMenu.addItem(withTitle: d.name, action: #selector(choosePot(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = d.rawValue
            item.state = g.pot == d ? .on : .off
        }
        decorMenu.addItem(withTitle: "🏺 화분 디자인 · \(g.pot.name)", action: nil, keyEquivalent: "").submenu = designMenu
        let lockMenu = NSMenu()
        let follow = lockMenu.addItem(withTitle: "🕰 시간 따라 (기본)", action: #selector(lockSeason(_:)), keyEquivalent: "")
        follow.target = self
        follow.state = g.pinnedSeason == nil ? .on : .off
        lockMenu.addItem(.separator())
        for season in Season.allCases {
            let item = lockMenu.addItem(withTitle: season.label, action: #selector(lockSeason(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = season.rawValue
            item.state = g.pinnedSeason == season ? .on : .off
        }
        decorMenu.addItem(withTitle: "🗓 모습 고정 · \(g.pinnedSeason?.label ?? "시간 따라")", action: nil, keyEquivalent: "").submenu = lockMenu
        decorMenu.addItem(.separator())
        for p in Prop.allCases {
            if look.isUnlocked(p) {
                let item = decorMenu.addItem(withTitle: p.title, action: #selector(toggleProp(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = p.rawValue
                item.state = look.has(p) ? .on : .off
            } else {
                let item = decorMenu.addItem(withTitle: "🔒 \(p.title) · 연속 \(p.unlockStreak ?? 0)일 물 주면", action: nil, keyEquivalent: "")
                item.isEnabled = false
            }
        }
        decorMenu.addItem(.separator())
        let decorItem = decorMenu.addItem(withTitle: "✨ 계절·시간·날씨·기념일 모습", action: #selector(toggleDecor), keyEquivalent: "")
        decorItem.target = self
        decorItem.state = look.decorOn ? .on : .off
        let opacityMenu = NSMenu()
        for v in Look.opacitySteps {
            let item = opacityMenu.addItem(withTitle: v >= 1 ? "100% (또렷하게)" : "\(Int((v * 100).rounded()))%",
                                           action: #selector(setOpacity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = v
            item.state = abs(look.opacity - v) < 0.01 ? .on : .off
        }
        decorMenu.addItem(withTitle: "👻 투명도 · \(Int((look.opacity * 100).rounded()))%", action: nil, keyEquivalent: "").submenu = opacityMenu
        let sizeMenu = NSMenu()
        for step in Look.sizeSteps {
            let item = sizeMenu.addItem(withTitle: step.label, action: #selector(setSize(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = step.value
            item.state = abs(look.size - step.value) < 0.01 ? .on : .off
        }
        decorMenu.addItem(withTitle: "📏 크기 · \(Look.sizeLabel(look.size))", action: nil, keyEquivalent: "").submenu = sizeMenu
    }

    /// 알림·일과: 몸 챙기기 알림 → 시각 알림 → 일하는 리듬(퇴근·주말·휴가)
    func rebuildRoutineMenu() {
        routineMenu.removeAllItems()
        let look = pet.look
        let stretch = routineMenu.addItem(withTitle: "🧘 스트레칭 알림 (1시간 계속 쓰면)", action: #selector(toggleStretch), keyEquivalent: "")
        stretch.target = self
        stretch.state = pet.stretchOn ? .on : .off
        let water = routineMenu.addItem(withTitle: "🚰 물 마시기 알림 (잎새가 목마를 때)", action: #selector(toggleWater), keyEquivalent: "")
        water.target = self
        water.state = pet.waterOn ? .on : .off
        let chimeMenu = NSMenu()
        let off = chimeMenu.addItem(withTitle: "끄기", action: #selector(setChime(_:)), keyEquivalent: "")
        off.target = self; off.tag = 0; off.state = pet.chimeOn ? .off : .on
        chimeMenu.addItem(.separator())
        for every in Pet.chimeChoices {
            let item = chimeMenu.addItem(withTitle: "\(Pet.chimeLabel(every))마다", action: #selector(setChime(_:)), keyEquivalent: "")
            item.target = self; item.tag = every
            item.state = pet.chimeOn && Pet.chimeStep(pet.look.chimeEvery) == every ? .on : .off
        }
        routineMenu.addItem(withTitle: pet.chimeOn ? "🕐 시각 알림 · \(Pet.chimeLabel(Pet.chimeStep(look.chimeEvery)))마다" : "🕐 시각 알림 · 끔",
                            action: nil, keyEquivalent: "").submenu = chimeMenu
        routineMenu.addItem(.separator())
        let cals = meetings.eventCalendars()
        let onCount = cals.filter { !look.calendarsOff.contains($0.calendarIdentifier) }.count
        let leadMenu = NSMenu()
        for m in Look.meetingLeadChoices {
            let item = leadMenu.addItem(withTitle: "\(m)분 전", action: #selector(setMeetingLead(_:)), keyEquivalent: "")
            item.target = self
            item.tag = m
            item.state = look.meetingLead == m ? .on : .off
        }
        routineMenu.addItem(withTitle: "⏱ 회의 알림 시점 · \(look.meetingLead)분 전", action: nil, keyEquivalent: "").submenu = leadMenu
        routineMenu.addItem(withTitle: meetings.authorized ? "📅 회의 알림 캘린더 · \(onCount)/\(cals.count)개" : "📅 회의 알림 캘린더",
                            action: nil, keyEquivalent: "").submenu = calendarSubmenu()
        routineMenu.addItem(.separator())
        routineMenu.addItem(withTitle: "🎒 퇴근 시간 · \(AppDelegate.clockLabel(look.offWork))…",
                            action: #selector(setOffWork), keyEquivalent: "").target = self
        let weekendItem = routineMenu.addItem(withTitle: "☕ 주말은 쉬는 날", action: #selector(toggleWeekendOff), keyEquivalent: "")
        weekendItem.target = self
        weekendItem.state = look.weekendOff ? .on : .off
        routineMenu.addItem(withTitle: vacationLabel(look).map { "🏖 휴가 · \($0)…" } ?? "🏖 휴가 기간 정하기…",
                            action: #selector(setVacation), keyEquivalent: "").target = self
    }

    /// 설정: 움직임 → 자동으로 하는 일 → 정보(날씨 지역·생일) → leaf 명령
    func rebuildSettingsMenu() {
        settingsMenu.removeAllItems()
        let look = pet.look
        let followItem = settingsMenu.addItem(withTitle: "👀 마우스 따라보기 (표정만)", action: #selector(toggleFollow), keyEquivalent: "")
        followItem.target = self
        followItem.state = pet.followMouse ? .on : .off
        let dodgeItem = settingsMenu.addItem(withTitle: "🫥 마우스 오면 비켜주기 (⌥ 누르면 만지기)", action: #selector(toggleDodge), keyEquivalent: "")
        dodgeItem.target = self
        dodgeItem.state = look.dodgeOn ? .on : .off
        let anticItem = settingsMenu.addItem(withTitle: "🎈 가끔 혼자 놀기", action: #selector(toggleAntics), keyEquivalent: "")
        anticItem.target = self
        anticItem.state = look.anticsOn ? .on : .off
        let autoItem = settingsMenu.addItem(withTitle: "📺 화면 공유·전체화면이면 숨기", action: #selector(toggleAutoHide), keyEquivalent: "")
        autoItem.target = self
        autoItem.state = look.autoHideOn ? .on : .off
        let slackTitle = look.slackOn && !SlackBadge.trusted ? "💬 슬랙 새 메시지 보기 (권한 필요…)" : "💬 슬랙 새 메시지 보기"
        let slackItem = settingsMenu.addItem(withTitle: slackTitle, action: #selector(toggleSlack), keyEquivalent: "")
        slackItem.target = self
        slackItem.state = look.slackOn && SlackBadge.trusted ? .on : .off
        let loginItem = settingsMenu.addItem(withTitle: "🚀 로그인할 때 켜기", action: LoginLaunch.available ? #selector(toggleLoginLaunch) : nil, keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LoginLaunch.isOn ? .on : .off
        settingsMenu.addItem(.separator())
        let homeMenu = NSMenu()
        for h in Look.Home.allCases {
            let item = homeMenu.addItem(withTitle: h.label, action: #selector(setHome(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = h.rawValue
            item.state = look.home == h ? .on : .off
        }
        settingsMenu.addItem(withTitle: "📍 사는 곳 · \(look.home == .floor ? "바닥" : "위 선반")", action: nil, keyEquivalent: "").submenu = homeMenu
        let screens = NSScreen.screens
        if screens.count > 1 {
            let screenMenu = NSMenu()
            let here = pet.screenNow
            for (i, s) in screens.enumerated() {
                let item = screenMenu.addItem(withTitle: s.localizedName.isEmpty ? "모니터 \(i + 1)" : s.localizedName,
                                              action: #selector(moveToScreen(_:)), keyEquivalent: "")
                item.target = self
                item.tag = i
                item.state = s == here ? .on : .off
            }
            settingsMenu.addItem(withTitle: "🖥 지낼 모니터", action: nil, keyEquivalent: "").submenu = screenMenu
        }
        settingsMenu.addItem(.separator())
        let cityMenu = NSMenu()
        for (i, p) in WeatherService.presets.enumerated() {
            let item = cityMenu.addItem(withTitle: p.name, action: #selector(pickCity(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = look.city == p.name ? .on : .off
        }
        cityMenu.addItem(.separator())
        let custom = look.city.flatMap { c in WeatherService.presets.contains { $0.name == c } ? nil : c }
        let customItem = cityMenu.addItem(withTitle: custom.map { "직접 찾기 · \($0)…" } ?? "목록에 없으면 직접 찾기…",
                                          action: #selector(setCity), keyEquivalent: "")
        customItem.target = self
        customItem.state = custom != nil ? .on : .off
        let offItem = cityMenu.addItem(withTitle: "날씨 반영 끄기", action: #selector(clearCity), keyEquivalent: "")
        offItem.target = self
        offItem.state = look.city == nil ? .on : .off
        settingsMenu.addItem(withTitle: "🌦 날씨 지역 · \(look.city ?? "끔")", action: nil, keyEquivalent: "").submenu = cityMenu
        settingsMenu.addItem(withTitle: look.birthday.flatMap(birthdayLabel).map { "🎂 생일 · \($0)…" } ?? "🎂 생일 정하기…",
                             action: #selector(setBirthday), keyEquivalent: "").target = self
        settingsMenu.addItem(.separator())
        settingsMenu.addItem(withTitle: "⌨️ 터미널에서 부르기 (leaf 명령)…", action: #selector(showLeafHelp), keyEquivalent: "").target = self
    }

    /// "12월 24일 ~ 12월 31일" (하루면 "12월 24일")
    func vacationLabel(_ look: Look) -> String? {
        guard let s = look.vacationStart, let e = look.vacationEnd else { return nil }
        let md = { (d: String) in self.birthdayLabel(String(d.suffix(5))) ?? d }
        return s == e ? md(s) : "\(md(s)) ~ \(md(e))"
    }

    func birthdayLabel(_ mmdd: String) -> String? {
        let parts = mmdd.split(separator: "-").compactMap { Int($0) }
        return parts.count == 2 ? "\(parts[0])월 \(parts[1])일" : nil
    }

    @objc func toggleProp(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let p = Prop(rawValue: raw) else { return }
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
    /// 잎새 창 전체(식물·화분·말풍선)를 반투명하게
    @objc func setOpacity(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? Double else { return }
        pet.look.opacity = Look.clampOpacity(v)
        pet.look.save()
        pet.window.alphaValue = CGFloat(pet.look.opacity)
    }

    @objc func setSize(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? Double else { return }
        pet.setSize(v)
        pet.look.save()
        rebuildDecorMenu()
    }
    @objc func toggleDodge() {
        pet.look.dodgeOn.toggle()
        pet.look.save()
        pet.say(pet.look.dodgeOn ? "마우스가 오면 비켜 줄게요\n(⌥ 누르면 만질 수 있어요)" : "이제 안 비키고 있을게요")
        rebuildSettingsMenu()
    }
    @objc func setHome(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let h = Look.Home(rawValue: raw), h != pet.look.home else { return }
        pet.setHome(h)
        pet.look.save()
        rebuildSettingsMenu()
    }
    @objc func moveToScreen(_ sender: NSMenuItem) {
        let screens = NSScreen.screens
        guard screens.indices.contains(sender.tag) else { return }
        pet.move(to: screens[sender.tag], frac: nil)
        pet.rememberScreen()
        pet.look.save()
        pet.say("여기서 지낼게요!")
        rebuildSettingsMenu()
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

    @objc func pickCity(_ sender: NSMenuItem) {
        guard WeatherService.presets.indices.contains(sender.tag) else { return }
        applyCity(WeatherService.presets[sender.tag])
    }
    @objc func clearCity() {
        pet.look.city = nil; pet.look.lat = nil; pet.look.lon = nil
        pet.look.save()
        weather.lat = nil; weather.lon = nil
        pet.weatherNow = nil
        pet.updateScene(Date())
        pet.say("날씨 반영을 껐어요")
        rebuildSettingsMenu()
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
        rebuildSettingsMenu()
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
        let current = pet.look.vacationStart.flatMap { s in pet.look.vacationEnd.map { "\(s.suffix(5)) ~ \($0.suffix(5))" } } ?? ""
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
        rebuildSettingsMenu()
    }
    @objc func toggleAutoHide() {
        pet.look.autoHideOn.toggle()
        pet.look.save()
        pet.say(pet.look.autoHideOn ? "화면 공유·전체화면일 땐 숨을게요" : "화면 공유 중에도 있을게요")
    }
    @objc func toggleSlack() {
        if pet.look.slackOn, !SlackBadge.trusted {
            // 켜져 있는데 권한이 없으면 권한부터
            SlackBadge.askPermission()
            pet.say("손쉬운 사용에서 마지막잎새를\n켜 주세요", duration: 8)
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
    /// 시각 알림 간격 고르기 (tag 0 = 끄기)
    @objc func setChime(_ sender: NSMenuItem) {
        if sender.tag == 0 {
            pet.chimeOn = false
            pet.say("시각 알림 껐어요")
            return
        }
        pet.chimeOn = true
        pet.look.chimeEvery = sender.tag
        pet.look.save()
        pet.say("\(Pet.chimeLabel(sender.tag))마다 시각 알려 줄게요")
    }
    @objc func toggleWater() {
        pet.waterOn.toggle()
        pet.say(pet.waterOn ? "목마를 때 같이 물 마시자고 할게요" : "물 마시기 알림 껐어요")
    }
    @objc func quit() { NSApp.terminate(nil) }
    // MARK: 캘린더 고르기

    /// 알림·일과 › 캘린더: 회의 알림에 쓸 캘린더 고르기 + 구글 캘린더 연결 안내
    func calendarSubmenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let cals = meetings.eventCalendars()
        if !meetings.authorized {
            m.addItem(withTitle: "캘린더 접근 허용하기…", action: #selector(openCalendarSettings), keyEquivalent: "").target = self
        } else if cals.isEmpty {
            m.addItem(withTitle: "캘린더가 없어요", action: nil, keyEquivalent: "").isEnabled = false
        } else {
            var lastSource: String?
            for c in cals {
                let src = c.source?.title ?? "기타"
                if src != lastSource {
                    if lastSource != nil { m.addItem(.separator()) }
                    m.addItem(withTitle: src, action: nil, keyEquivalent: "").isEnabled = false
                    lastSource = src
                }
                let item = m.addItem(withTitle: "   " + c.title, action: #selector(toggleCalendar(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = c.calendarIdentifier
                item.state = pet.look.calendarsOff.contains(c.calendarIdentifier) ? .off : .on
            }
        }
        m.addItem(.separator())
        m.addItem(withTitle: "🔗 구글 캘린더 연결하기…", action: #selector(connectGoogleCalendar), keyEquivalent: "").target = self
        return m
    }

    @objc func setMeetingLead(_ sender: NSMenuItem) {
        pet.look.meetingLead = Look.clampLead(sender.tag)
        pet.look.save()
        pet.say("⏱ 회의 \(pet.look.meetingLead)분 전에 알려 줄게요")
        meetings.check()
        rebuildRoutineMenu()
    }

    @objc func toggleCalendar(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        if pet.look.calendarsOff.contains(id) { pet.look.calendarsOff.remove(id) } else { pet.look.calendarsOff.insert(id) }
        pet.look.save()
        meetings.hidden = pet.look.calendarsOff
        let on = meetings.eventCalendars().filter { !pet.look.calendarsOff.contains($0.calendarIdentifier) }.count
        pet.say(on == 0 ? "회의 알림을 받을 캘린더가 없어요" : "📅 캘린더 \(on)개의 회의를 알려 줄게요")
        rebuildRoutineMenu()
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
        3. 잠시 뒤 메뉴 › 알림·일과 › 캘린더에 구글 캘린더가 보여요.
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
        pet.saveState()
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

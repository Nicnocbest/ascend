import Foundation

enum DayKind: String, Codable, CaseIterable {
    case training, football, both, rest
    var label: String {
        switch self {
        case .training: return "Training"
        case .football: return "Fußball"
        case .both: return "Beides"
        case .rest: return "Pause"
        }
    }
    var trains: Bool { self == .training || self == .both }
    var plays: Bool { self == .football || self == .both }

    static func of(trains: Bool, plays: Bool) -> DayKind {
        trains ? (plays ? .both : .training) : (plays ? .football : .rest)
    }
}

struct ExerciseState: Codable, Equatable {
    var load: Double
    var target: Int
    var level = 0
    /// So viele Trainings wird nicht gesteigert (Schulter beruhigen)
    var hold = 0
    var stall = 0
}

struct SetLog: Codable, Equatable {
    var reps: Int
    var load: Double
    var level: Int
}

struct ExerciseLog: Codable, Equatable {
    var id: String
    var target: Int
    var sets: [SetLog]
    /// nil = nicht gefragt
    var pain: Bool? = nil
    /// Geplante Sätze, falls es nicht die üblichen waren
    var planned: Int? = nil
    /// Locker trainiert: zählt nicht als Rückschritt
    var light: Bool? = nil
}

struct Session: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var focus: Focus
    var place: Place
    var minutes: Int
    var logs: [ExerciseLog]
    var light: Bool? = nil
}

struct HealthDay: Codable, Equatable {
    var sleep: Double? = nil        // Stunden
    var restingHR: Double? = nil    // Schläge pro Minute
    var respiration: Double? = nil  // Atemzüge pro Minute
    var hrv: Double? = nil          // ms
    var steps: Double? = nil
    // Nur mit der Fitbit: wann und wie du geschlafen hast
    /// Eingeschlafen und aufgewacht, in Stunden ab der Mitternacht vor dem Aufwachen. 22:30 am Abend davor ist −1,5.
    var bed: Double? = nil
    var wake: Double? = nil
    /// Stunden im Tiefschlaf, im Traumschlaf und wach dazwischen
    var deep: Double? = nil
    var rem: Double? = nil
    var awake: Double? = nil

    var isEmpty: Bool { self == HealthDay() }

    /// Neue Werte gewinnen, fehlende bleiben stehen.
    mutating func merge(_ o: HealthDay) {
        // Zeiten und Phasen gehören zu genau einer Nacht. Kommt eine andere, auch von Hand, gelten die alten nicht mehr.
        if let s = o.sleep, s != sleep || o.bed != nil { (bed, wake, deep, rem, awake) = (nil, nil, nil, nil, nil) }
        sleep = o.sleep ?? sleep
        restingHR = o.restingHR ?? restingHR
        respiration = o.respiration ?? respiration
        hrv = o.hrv ?? hrv
        steps = o.steps ?? steps
        bed = o.bed ?? bed
        wake = o.wake ?? wake
        deep = o.deep ?? deep
        rem = o.rem ?? rem
        awake = o.awake ?? awake
    }
}

enum Angle: String, Codable, CaseIterable, Identifiable {
    case front, left, right
    var id: String { rawValue }
    var label: String {
        switch self {
        case .front: return "Vorne"
        case .left: return "Links"
        case .right: return "Rechts"
        }
    }
}

struct FaceMetrics: Codable, Equatable {
    /// Wie viel dunkler die Haut unter den Augen ist als die Wange (Helligkeitsstufen)
    var eyes: Double? = nil
    /// Wie unruhig die Haut ist (Flecken und Rötungen), kleiner ist glatter
    var skin: Double? = nil
    /// Wie weit die Haare seitlich unter die Augenbraue reichen, in cm
    var hair: Double? = nil
    /// Wie verschieden das Licht auf beiden Wangen war. 0 heißt gleich, ab 1 deutlich verschieden. nil: Foto von vor Version 1.6
    var light: Double? = nil

    /// Nur Fotos mit gleichmäßigem Licht lassen sich vergleichen. Sonst misst man den Schatten statt der Haut.
    var fair: Bool { light.map { $0 < 0.7 } ?? false }
}

struct FaceEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var angle: Angle
    /// true = mit der geführten Kamera der App aufgenommen
    var guided: Bool
    var file: String
    var metrics = FaceMetrics()
    /// So, wie die Kamera es gemacht hat. nil: Bis 1.5 hat die App Fotos von vorne umgerechnet.
    var plain: Bool? = nil
    /// Von der Seite: welcher Ausschnitt gezeigt wird, linke obere Ecke und Breite als Anteil vom Bild. nil: noch nicht nachgesehen.
    var view: [Double]? = nil
}

struct BodyMetrics: Codable, Equatable {
    var shoulders: Double? = nil
    var chest: Double? = nil
    var chestDepth: Double? = nil
    var arm: Double? = nil
}

struct BodyEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var height: Double
    var metrics: BodyMetrics
    /// Streuung der Einzelbilder in cm
    var spread: Double
    /// Umriss in cm, x von der Körpermitte, y von den Füßen nach oben; abwechselnd x, y
    var front: [Double]
    var side: [Double]
}

struct Draft: Codable, Equatable {
    var day: Day
    var focus: Focus
    var place: Place
    var started: Date
    var index: Int
    var logs: [ExerciseLog]
    var doses: [Dose]? = nil
    /// So viele Sätze davon kamen wegen der Haltung dazu, je Übung
    var extra: [String: Int]? = nil
}

struct DayChecks: Codable, Equatable {
    var creatine = false
    /// An diesem Tag war alles drin
    var star: Bool? = nil
    /// Welche Pflege an diesem Tag gemacht wurde
    var care: [CareMoment]? = nil
    /// Parfüm drauf
    var perfume: Bool? = nil
    /// Was an diesem Tag war und auf die Haut gehen kann
    var habits: [SkinHabit]? = nil
    /// Kissenbezug gewechselt
    var pillow: Bool? = nil
    /// Welche Schritte vom Waschtag für die Haare abgehakt sind, siehe `ModCut.wash`
    var hair: [Int]? = nil
}

struct Settings: Codable, Equatable {
    var creatineGrams: Double = 4
    var faceLock = true
    var morningReminder = false
    var reminderHour = 7
    var reminderMinute = 0
    var sundayReminder = false
    var lastCut = Day(2026, 12, 9)
    /// Termin vom früheren Haarziel. Bleibt gespeichert, damit alte und neue Daten zusammenpassen, zählt aber nicht mehr.
    var modCut = Day(2027, 2, 10)
    var onboarded = false
    /// Uhrzeit am Wochenende und in den Ferien. nil heißt: 9:30
    var weekendHour: Int? = nil
    var weekendMinute: Int? = nil
    /// Meldung, wenn du krank werden könntest. nil heißt: an
    var sickNews: Bool? = nil
    /// Meldung, sobald deine Nacht da ist. nil heißt: an
    var nightNews: Bool? = nil
    /// Abends ans Schlafengehen erinnern. nil heißt: aus
    var bedtime: Bool? = nil
    /// Wann du aufstehst, in Stunden, für Werktage und fürs Wochenende. nil heißt: wie in deinen letzten Nächten
    var wakeWork: Double? = nil
    var wakeFree: Double? = nil
    /// So oft hintereinander das Aufwärmen übersprungen
    var warmSkips: Int? = nil
    /// Morgens an Parfüm erinnern. nil heißt: an
    var perfume: Bool? = nil
    /// Morgens erst melden, wenn die Fitbit sagt, dass du wach bist. nil heißt: an
    var whenAwake: Bool? = nil
    /// Wann du an Schultagen das Foto machst, in Stunden. nil heißt: 16 Uhr
    var photoWork: Double? = nil
    /// Wie viele Scheiben es zuhause gibt, Gewicht in kg zu Stück. nil heißt: `Rack.home`
    var plates: [String: Int]? = nil
    /// Dasselbe für die Langhantel bei Papa. nil heißt: noch nicht eingetragen
    var dadPlates: [String: Int]? = nil
    /// Wann die AirPods vor krummer Haltung warnen. nil heißt: wie in `PostureRules` vorgegeben
    var posture: PostureRules? = nil
    /// Auf dem Weg zum Haarziel: Nacken zuletzt gekürzt, Friseurtermin (nur im früheren Plan), Schnitt fertig
    var neckCut: Day? = nil
    var cutBooked: Day? = nil
    var modDone: Day? = nil
    /// Wann das Haarziel dran ist. nil heißt: Ende März, wie im Zeitplan in `ModCut`
    var cutGoal: Day? = nil
    /// Jedes Mal, das der Nacken gekürzt wurde. Der letzte Tag steht auch in `neckCut`.
    var neckCuts: [Day]? = nil
    /// Nachgesehen, ob die Seiten bis ans Ohr reichen
    var earsChecked: Day? = nil
    /// Der erste Besuch beim Friseur: Pony über die Augenbrauen, Stufen und Nacken
    var frontCut: Day? = nil
    /// An Nacken, Seiten und Friseur erinnern. nil heißt: an
    var hairNews: Bool? = nil
    /// Der Wecker. nil heißt: aus
    var wake: Wake? = nil
    /// Wann du zuletzt eine Sicherung gespeichert hast
    var saved: Date? = nil
    /// Lampen, die mit dem Wecker angehen. nil heißt: keine
    var lamps: [Bulb]? = nil
    /// Stimme im Training. nil heißt: an, sobald Kopfhörer drin sind. true: immer
    var coach: Bool? = nil
    /// Nicken statt tippen im Training. nil heißt: an, sobald AirPods drin sind, die Bewegung messen
    var nod: Bool? = nil
    /// Gehört das Gesichtsfoto jeden Tag dazu? nil heißt: ja, wie früher. Seit 1.13 ist es freiwillig.
    var dailyFace: Bool? = nil
    /// An die Körperbilder erinnern. nil heißt: an
    var poseNews: Bool? = nil
}

struct AppData: Codable, Equatable {
    var version = 1
    var startDay: Day
    var journeyStart = Day(2025, 1, 1)
    var goalDay = Day(2027, 8, 2)
    var height: Double? = nil
    var heightDay: Day? = nil
    /// Montag … Sonntag
    var week: [DayKind] = [.football, .training, .training, .rest, .training, .training, .rest]
    /// Wo du an einzelnen Tagen bist. Steht nichts da, bist du zuhause.
    var placeFor: [String: Place] = [:]
    /// Montag der Woche, für die deine Papa-Tage eingetragen sind
    var dadWeek: Day? = nil
    /// Tage, an denen du selbst gewählt hast, wie hart es wird
    var formFor: [String: Form]? = nil
    var states: [String: ExerciseState] = [:]
    var swaps: [String: String] = [:]
    var sessions: [Session] = []
    var checks: [String: DayChecks] = [:]
    var health: [String: HealthDay] = [:]
    var faces: [FaceEntry] = []
    var bodies: [BodyEntry] = []
    var settings = Settings()
    /// Angefangenes Training, falls die App zwischendurch zugeht
    var draft: Draft? = nil
    /// Pflege fürs Gesicht. nil heißt: noch nicht eingerichtet
    var care: Care? = nil
    /// Was du nicht isst, damit kein Vorschlag damit kommt
    var avoid: [FoodKind]? = nil
    /// Bei welcher Idee du nach „Andere Idee“ bist, zum Beispiel "2026-12-24-lunch": 2
    var foodTurn: [String: Int]? = nil
    /// Startfoto je Blickwinkel, falls du selbst eins gewählt hast
    var anchor: [String: UUID]? = nil
    /// Tag, dessen Nacht du schon als Mitteilung bekommen oder in der App gesehen hast
    var told: Day? = nil
    /// Seit wann du heute wach bist
    var up: Up? = nil
    /// Tag, an dem du zuletzt gewarnt wurdest, dass du krank werden könntest
    var warned: Day? = nil
    /// Wann du dich krank gemeldet hast, die ältesten zuerst
    var ill: [Ill]? = nil
    /// Wie gerade du an jedem Tag gesessen hast
    var posture: [String: PostureDay]? = nil
    /// Wie deine AirPods im Ohr stecken, wenn du gerade sitzt. nil heißt: noch nicht eingemessen
    var fit: PostureFit? = nil
    /// Fotos von ganz nah und was darauf zu sehen war
    var skin: [SkinEntry]? = nil
    /// Berge und Abzeichen, die du schon gefeiert hast. nil heißt: noch nie nachgesehen
    var feats: [String]? = nil
    /// Scans vom Kopf aus 1.8 und 1.9. Den Scan gibt es nicht mehr, das Feld bleibt nur, damit nichts verloren geht.
    var heads: [HeadScan]? = nil
    /// Tag, an dem die Aufgabe vom Wecker erledigt oder ausgelassen war
    var tasked: Day? = nil
    /// Handstand, Handstand-Push-up und Elbow Lever. nil heißt: noch nicht angefangen
    var skill: SkillState? = nil
    /// Was du gegessen und eingetragen hast, die ältesten zuerst
    var eaten: [Eaten]? = nil
    /// So sieht dein Kreatin-Becher aus, und was ihm nur ähnlich sah. Keine Fotos, nur Zahlen.
    var cups: [Data]? = nil
    var notCups: [Data]? = nil
    /// Posen für die Körperbilder, in ihrer Reihenfolge, und die Bilder dazu
    var poses: [BodyPose]? = nil
    var poseShots: [PoseShot]? = nil

    init(startDay: Day) { self.startDay = startDay }

    // MARK: Kurze Wege

    func key(_ day: Day) -> String { day.iso }

    func place(on day: Day) -> Place {
        placeFor[day.iso] ?? .home
    }

    func state(_ id: String) -> ExerciseState {
        if let s = states[id] { return s }
        let e = Library.get(id)
        // Zum ersten Mal mit der Langhantel bei Papa: so schwer wie zuhause, am Boden etwas leichter. Geht nur weniger, dann mit mehr Wiederholungen.
        if let home = Library.twin[id] {
            let want = state(home).load * (id == "pressDad" ? 0.9 : 1), load = Progression.fit(e, want)
            return ExerciseState(load: load, target: load < want * 0.8 ? e.hi : e.start)
        }
        return ExerciseState(load: e.load, target: e.start, hold: id == "bench" ? 2 : 0)
    }

    func session(on day: Day) -> Session? { sessions.last { $0.day == day } }

    func faces(_ angle: Angle) -> [FaceEntry] {
        faces.filter { $0.angle == angle }.sorted { ($0.day, $0.guided ? 1 : 0) < ($1.day, $1.guided ? 1 : 0) }
    }

    func hasFace(on day: Day, _ angle: Angle = .front) -> Bool {
        faces.contains { $0.day == day && $0.angle == angle && $0.guided }
    }

    var healthDays: [(day: Day, value: HealthDay)] {
        health.compactMap { k, v in Day(iso: k).map { ($0, v) } }.sorted { $0.0 < $1.0 }
    }

    var bodiesSorted: [BodyEntry] { bodies.sorted { $0.day < $1.day } }

    /// Nächster Körper-Scan: einmal im Monat, so wie die Körperbilder
    func nextBodyScan(from today: Day) -> Day {
        guard let last = bodiesSorted.last else { return today }
        return max(Poses.month(after: last.day), today)
    }
}

struct HeadScan: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var file: String
    var back: Bool? = nil
}

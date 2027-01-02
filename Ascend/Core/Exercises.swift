import Foundation

enum Place: String, Codable, CaseIterable {
    case home, dad
    var label: String { self == .home ? "Zuhause" : "Bei Papa" }
}

enum Focus: String, Codable, CaseIterable {
    case push, pull
    var title: String { self == .push ? "Brust und Trizeps" : "Rücken und Bizeps" }
    var short: String { self == .push ? "Brust" : "Rücken" }
    var other: Focus { self == .push ? .pull : .push }
}

enum LoadKind: String, Codable { case weight, reps, hold }

/// Wofür der Plan die Sätze pro Woche zählt
enum Muscle: String, CaseIterable {
    case chest, triceps, back, biceps, front, rear, forearm, abs
    var label: String {
        switch self {
        case .chest: return "Brust"
        case .triceps: return "Trizeps"
        case .back: return "Rücken"
        case .biceps: return "Bizeps"
        case .front: return "Schulter vorn"
        case .rear: return "Schulter hinten"
        case .forearm: return "Unterarm"
        case .abs: return "Bauch"
        }
    }
}

struct Exercise: Identifiable, Hashable {
    let id: String
    let name: String
    let muscles: String
    let kind: LoadKind
    /// Sätze bei vier Trainings pro Woche. Beim Tauschen gilt die Zahl vom Platz im Plan.
    var sets: Int
    /// Wiederholungen oder Sekunden: von … bis
    let lo: Int
    let hi: Int
    /// Startwert der Wiederholungen oder Sekunden
    let start: Int
    /// Startgewicht in kg (nur bei .weight)
    var load: Double = 0
    /// Kleinster Schritt nach oben (kg oder Sekunden)
    var step: Double = 1
    /// Was hinter dem Wert steht, z. B. "pro Seite"
    var note: String = ""
    var rest: Int = 90
    var shoulder = false
    var abs = false
    /// Schwerer machen ohne Gewicht
    var levels: [String] = ["normal"]
    let setup: String
    let steps: [String]
    let mistake: String
    var tip: String? = nil
    /// Womit man tauschen kann
    var swaps: [String] = []

    /// Mit der Langhantel bei Papa. Dort liegen andere Scheiben, deshalb hat sie ihr eigenes Gewicht.
    var atDad: Bool { Library.twin[id] != nil }

    static func == (l: Exercise, r: Exercise) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Library {
    static let slower = ["normal", "3 Sekunden runter", "mit Rucksack"]
    static let slowerTop = ["normal", "3 Sekunden runter", "oben 2 Sekunden halten"]

    static let all: [Exercise] = [
        // MARK: Brust und Trizeps
        Exercise(
            id: "bench", name: "Bankdrücken", muscles: "Brust, Trizeps", kind: .weight,
            sets: 3, lo: 8, hi: 12, start: 8, load: 18.75, step: 1.25, note: "pro Seite", rest: 120, shoulder: true,
            setup: "Augen unter der Stange, Füße fest am Boden. Griff etwas breiter als die Schultern.",
            steps: [
                "Zieh die Schulterblätter nach hinten unten und lass sie da.",
                "Senk die Stange langsam zur unteren Brust, Ellbogen etwa 45 Grad vom Körper weg.",
                "Drück hoch, bis die Arme fast gestreckt sind.",
            ],
            mistake: "Ellbogen seitlich ganz raus. Das geht direkt auf die Schulter.",
            tip: "Wärm dich mit der leeren Stange auf. Lass immer zwei Wiederholungen übrig und drück am besten nur, wenn jemand da ist.",
            swaps: ["floorPress", "pushUp"]),
        Exercise(
            id: "floorPress", name: "Bodendrücken", muscles: "Brust, Trizeps", kind: .weight,
            sets: 3, lo: 8, hi: 12, start: 8, load: 17.5, step: 1.25, note: "pro Seite", rest: 120,
            setup: "Leg dich auf den Boden, Knie angewinkelt, Stange über der Brust.",
            steps: [
                "Senk die Stange, bis die Oberarme den Boden berühren.",
                "Kurz ablegen, nicht aufprallen lassen.",
                "Drück hoch, bis die Arme fast gestreckt sind.",
            ],
            mistake: "Die Ellbogen auf den Boden knallen lassen.",
            tip: "Der Boden stoppt die Ellbogen, deshalb schont das die Schulter.",
            swaps: ["bench", "pushUp"]),
        Exercise(
            id: "pushUpFeet", name: "Liegestütze, Füße hoch", muscles: "Obere Brust, Schulter, Trizeps", kind: .reps,
            sets: 3, lo: 10, hi: 20, start: 12, rest: 90, levels: slower,
            setup: "Füße aufs Bett oder einen stabilen Stuhl, Hände unter den Schultern.",
            steps: [
                "Spann Bauch und Po an, dein Körper bleibt ein Brett.",
                "Geh runter, bis die Brust fast den Boden berührt.",
                "Drück dich gerade wieder hoch.",
            ],
            mistake: "Die Hüfte hängt durch. Dann arbeitet der Rücken statt der Brust.",
            tip: "Trifft die obere Brust, also genau die Stelle, die dir von der Seite fehlt.",
            swaps: ["pushUp"]),
        Exercise(
            id: "pushUp", name: "Liegestütze", muscles: "Brust, Trizeps", kind: .reps,
            sets: 3, lo: 12, hi: 25, start: 15, rest: 90, levels: slower,
            setup: "Hände etwas breiter als die Schultern, Körper gerade.",
            steps: [
                "Spann Bauch und Po an.",
                "Geh runter, bis die Brust fast den Boden berührt.",
                "Drück dich gerade wieder hoch.",
            ],
            mistake: "Nur halb runtergehen. Lieber weniger, aber ganz.",
            swaps: ["pushUpFeet"]),
        Exercise(
            id: "pushUpClose", name: "Enge Liegestütze", muscles: "Trizeps, innere Brust", kind: .reps,
            sets: 3, lo: 8, hi: 15, start: 8, rest: 75, levels: slower,
            setup: "Hände direkt unter der Brust, etwa schulterbreit oder enger.",
            steps: [
                "Ellbogen bleiben nah am Körper.",
                "Langsam runter, Brust Richtung Hände.",
                "Hochdrücken und den Trizeps oben kurz anspannen.",
            ],
            mistake: "Hände so eng, dass die Handgelenke wehtun. Dann ein Stück breiter.",
            swaps: ["dips", "triceps"]),
        Exercise(
            id: "dips", name: "Dips", muscles: "Untere Brust, Trizeps", kind: .reps,
            sets: 2, lo: 6, hi: 12, start: 8, rest: 105, shoulder: true, levels: slower,
            setup: "Stütz dich auf die Holme, Arme gestreckt, Schultern weg von den Ohren.",
            steps: [
                "Lehn den Oberkörper leicht nach vorne.",
                "Geh runter, bis die Oberarme waagerecht sind, nicht tiefer.",
                "Drück dich hoch, ohne zu schwingen.",
            ],
            mistake: "Zu tief gehen. Unter waagerecht zieht es an der Schulter.",
            swaps: ["pushUpClose"]),
        Exercise(
            id: "triceps", name: "Trizeps über Kopf", muscles: "Trizeps", kind: .reps,
            sets: 3, lo: 10, hi: 16, start: 12, note: "8-kg-Kettlebell", rest: 75, shoulder: true,
            levels: slowerTop,
            setup: "Steh stabil und halt die Kettlebell mit beiden Händen über dem Kopf.",
            steps: [
                "Oberarme bleiben senkrecht neben dem Kopf.",
                "Senk die Kettlebell langsam hinter den Kopf.",
                "Streck die Arme wieder ganz durch.",
            ],
            mistake: "Ins Hohlkreuz gehen. Spann den Bauch an.",
            swaps: ["pushUpClose"]),

        // MARK: Rücken und Bizeps
        Exercise(
            id: "pullUp", name: "Klimmzüge", muscles: "Breiter Rücken, Bizeps", kind: .reps,
            sets: 4, lo: 5, hi: 12, start: 6, rest: 120, levels: slower,
            setup: "Griff etwas breiter als die Schultern, ganz aushängen.",
            steps: [
                "Zieh zuerst die Schultern nach unten.",
                "Zieh die Ellbogen Richtung Hosentasche, bis das Kinn über der Stange ist.",
                "Lass dich langsam wieder ganz ab.",
            ],
            mistake: "Mit den Beinen Schwung holen.",
            swaps: ["rowDB"]),
        Exercise(
            id: "row", name: "Langhantelrudern", muscles: "Oberer Rücken, hintere Schulter", kind: .weight,
            sets: 3, lo: 8, hi: 12, start: 8, load: 12.5, step: 1.25, note: "pro Seite", rest: 105,
            setup: "Knie leicht gebeugt, Oberkörper nach vorne geneigt, Rücken gerade.",
            steps: [
                "Zieh die Stange zum Bauchnabel, nicht zur Brust.",
                "Drück oben kurz die Schulterblätter zusammen.",
                "Lass sie langsam wieder runter.",
            ],
            mistake: "Runder Rücken. Dann Gewicht runter oder zur Kurzhantel wechseln.",
            tip: "Meldet sich dein unterer Rücken, nimm heute das Rudern mit einem Arm.",
            swaps: ["rowDB"]),
        Exercise(
            id: "rowDB", name: "Rudern mit einem Arm", muscles: "Breiter Rücken, Bizeps", kind: .reps,
            sets: 3, lo: 10, hi: 20, start: 10, note: "10\u{00A0}kg, je Arm", rest: 90,
            levels: slowerTop,
            setup: "Eine Hand auf einem Stuhl abstützen, Rücken gerade wie ein Tisch.",
            steps: [
                "Lass die Hantel ganz aushängen.",
                "Zieh den Ellbogen eng am Körper nach hinten oben.",
                "Langsam ablassen, dann die Seite wechseln.",
            ],
            mistake: "Den Oberkörper aufdrehen, um Schwung zu holen.",
            swaps: ["pullUp"]),
        Exercise(
            id: "curl", name: "Bizeps-Curls", muscles: "Bizeps", kind: .weight,
            sets: 2, lo: 8, hi: 12, start: 8, load: 12.5, step: 2.5, note: "plus Stange", rest: 75,
            setup: "Steh gerade, Ellbogen fest am Körper.",
            steps: [
                "Beug die Arme, ohne die Ellbogen nach vorne zu schieben.",
                "Oben kurz anspannen.",
                "Drei Sekunden runterlassen, da arbeitet der Bizeps weiter.",
            ],
            mistake: "Aus dem Rücken schwingen.",
            swaps: ["curlDB"]),
        Exercise(
            id: "curlDB", name: "Kurzhantel-Curls", muscles: "Bizeps", kind: .reps,
            sets: 2, lo: 8, hi: 16, start: 8, note: "10\u{00A0}kg, je Arm", rest: 75,
            levels: slowerTop,
            setup: "Steh gerade, Ellbogen fest am Körper.",
            steps: [
                "Dreh die Handfläche beim Hochgehen nach oben.",
                "Oben kurz anspannen.",
                "Drei Sekunden runterlassen.",
            ],
            mistake: "Aus dem Rücken schwingen.",
            swaps: ["hammer"]),
        Exercise(
            id: "hammer", name: "Hammer Curls", muscles: "Oberarm außen, Unterarm", kind: .reps,
            sets: 2, lo: 8, hi: 14, start: 10, note: "Kurzhanteln, je Arm", rest: 75,
            levels: slowerTop,
            setup: "Handflächen zeigen zueinander, wie beim Hämmern.",
            steps: [
                "Beug einen Arm nach dem anderen.",
                "Die Handfläche dreht sich nicht mit.",
                "Langsam ablassen.",
            ],
            mistake: "Die Schulter mit hochziehen.",
            tip: "Macht den Arm von der Seite breiter.",
            swaps: ["curlDB"]),

        Exercise(
            id: "wristCurl", name: "Unterarm-Curls", muscles: "Unterarm, Griffkraft", kind: .reps,
            sets: 3, lo: 12, hi: 20, start: 12, note: "Kurzhantel, je Arm", rest: 75,
            levels: ["normal", "3 Sekunden runter", "oben 2 Sekunden halten"],
            setup: "Setz dich hin, Unterarm auf dem Oberschenkel, Handfläche nach oben. Die Hand hängt über dem Knie.",
            steps: [
                "Lass die Hantel langsam Richtung Finger rollen.",
                "Mach die Faust zu und zieh das Handgelenk hoch.",
                "Oben kurz halten, dann die Seite wechseln.",
            ],
            mistake: "Den ganzen Arm anheben. Nur das Handgelenk bewegt sich.",
            tip: "Zu schwer? Nimm auf jeder Seite eine Scheibe ab.",
            swaps: ["hammer"]),

        // MARK: Aufrecht stehen
        Exercise(
            id: "prone", name: "Y-Heben im Liegen", muscles: "Oberer Rücken, hintere Schulter", kind: .reps,
            sets: 2, lo: 10, hi: 18, start: 10, rest: 75, levels: ["normal", "oben 3 Sekunden halten", "mit kleiner Scheibe"],
            setup: "Leg dich auf den Bauch, Arme schräg nach vorne wie ein Y, Daumen nach oben.",
            steps: [
                "Zieh die Schulterblätter nach hinten unten.",
                "Heb die Arme, so hoch es geht, die Stirn bleibt am Boden.",
                "Kurz halten und langsam ablegen.",
            ],
            mistake: "Mit Schwung ins Hohlkreuz gehen. Nur die Arme heben ab.",
            tip: "Das zieht die Schultern nach hinten. Damit stehst du gerader, und deine Brust kommt von der Seite besser raus.",
            swaps: ["rowDB"]),

        // MARK: Langhantel bei Papa
        Exercise(
            id: "pressDad", name: "Drücken am Boden", muscles: "Brust, Trizeps", kind: .weight,
            sets: 3, lo: 8, hi: 12, start: 8, load: 12.5, step: 1.25, note: "pro Seite", rest: 120,
            setup: "Leg dich auf den Boden, Knie angewinkelt. Lass dir die Stange am besten geben.",
            steps: [
                "Senk die Stange, bis die Oberarme den Boden berühren.",
                "Kurz ablegen, nicht aufprallen lassen.",
                "Drück hoch, bis die Arme fast gestreckt sind.",
            ],
            mistake: "Die Ellbogen auf den Boden knallen lassen.",
            tip: "Der Boden stoppt die Ellbogen, deshalb schont das die Schulter. Bist du allein, mach lieber Liegestütze.",
            swaps: ["pushUp"]),
        Exercise(
            id: "rowDad", name: "Rudern mit Langhantel", muscles: "Oberer Rücken, hintere Schulter", kind: .weight,
            sets: 3, lo: 8, hi: 12, start: 8, load: 10, step: 1.25, note: "pro Seite", rest: 105,
            setup: "Knie leicht gebeugt, Oberkörper nach vorne geneigt, Rücken gerade.",
            steps: [
                "Zieh die Stange zum Bauchnabel, nicht zur Brust.",
                "Drück oben kurz die Schulterblätter zusammen.",
                "Lass sie langsam wieder runter.",
            ],
            mistake: "Runder Rücken. Dann Gewicht runter oder zur Kurzhantel wechseln.",
            tip: "Meldet sich dein unterer Rücken, nimm heute das Rudern mit einem Arm.",
            swaps: ["rowDB"]),
        Exercise(
            id: "curlDad", name: "Curls mit Langhantel", muscles: "Bizeps", kind: .weight,
            sets: 2, lo: 8, hi: 12, start: 8, load: 10, step: 2.5, note: "plus Stange", rest: 75,
            setup: "Steh gerade, Ellbogen fest am Körper.",
            steps: [
                "Beug die Arme, ohne die Ellbogen nach vorne zu schieben.",
                "Oben kurz anspannen.",
                "Drei Sekunden runterlassen, da arbeitet der Bizeps weiter.",
            ],
            mistake: "Aus dem Rücken schwingen.",
            swaps: ["curlDB"]),

        // MARK: Bauch
        Exercise(
            id: "dragon", name: "Dragon Flags", muscles: "Ganzer Bauch", kind: .reps,
            sets: 3, lo: 5, hi: 12, start: 8, rest: 90, abs: true, levels: ["normal", "4 Sekunden runter", "unten 2 Sekunden halten"],
            setup: "Leg dich hin und halt dich hinter dem Kopf an etwas Festem fest.",
            steps: [
                "Heb den Körper als gerades Brett an, nur die Schultern liegen auf.",
                "Lass ihn langsam ab, ohne dass die Hüfte abknickt.",
                "Kurz über dem Boden stoppen und wieder hoch.",
            ],
            mistake: "Hohlkreuz. Merkst du den unteren Rücken, zieh die Knie an.",
            swaps: ["plank", "flutter"]),
        Exercise(
            id: "flutter", name: "Butterfly Kicks", muscles: "Unterer Bauch", kind: .hold,
            sets: 2, lo: 30, hi: 60, start: 30, step: 5, rest: 60, abs: true, levels: ["normal", "Schultern angehoben"],
            setup: "Leg dich auf den Rücken, Hände unter den Po.",
            steps: [
                "Drück den unteren Rücken in den Boden.",
                "Beine gestreckt anheben und klein auf und ab schlagen.",
                "Ruhig weiteratmen.",
            ],
            mistake: "Der Rücken hebt ab. Dann die Beine höher nehmen.",
            swaps: ["dragon", "plank"]),
        Exercise(
            id: "plank", name: "Plank", muscles: "Bauch, unterer Rücken", kind: .hold,
            sets: 3, lo: 40, hi: 90, start: 45, step: 5, rest: 60, abs: true, levels: ["normal", "ein Bein angehoben", "mit Rucksack"],
            setup: "Ellbogen unter den Schultern, Körper gerade.",
            steps: [
                "Spann Bauch und Po an.",
                "Zieh die Ellbogen gedanklich Richtung Füße.",
                "Ruhig weiteratmen.",
            ],
            mistake: "Der Po steht hoch oder hängt durch.",
            swaps: ["flutter"]),
    ]

    static let byID: [String: Exercise] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func get(_ id: String) -> Exercise { byID[id] ?? all[0] }

    /// Hauptmuskel und Helfer. Ein Satz zählt für den Hauptmuskel ganz und für die Helfer halb, so wie in der größten Auswertung (Pelland 2025).
    static let work: [String: (main: Muscle, help: [Muscle])] = [
        "bench": (.chest, [.triceps, .front]), "floorPress": (.chest, [.triceps, .front]), "pushUp": (.chest, [.triceps, .front]),
        "pushUpFeet": (.chest, [.triceps, .front]), "dips": (.chest, [.triceps, .front]), "pushUpClose": (.triceps, [.chest, .front]), "triceps": (.triceps, []),
        "pullUp": (.back, [.biceps]), "row": (.back, [.biceps, .rear]), "rowDB": (.back, [.biceps, .rear]),
        "curl": (.biceps, []), "curlDB": (.biceps, []), "hammer": (.biceps, [.forearm]), "wristCurl": (.forearm, []), "prone": (.rear, []),
        "pressDad": (.chest, [.triceps, .front]), "rowDad": (.back, [.biceps, .rear]), "curlDad": (.biceps, []),
        "dragon": (.abs, []), "flutter": (.abs, []), "plank": (.abs, []),
    ]

    /// Was dafür einspringt, wenn die Schulter wiederholt zwickt
    static func gentle(_ id: String) -> String? { get(id).shoulder ? get(id).swaps.first { !get($0).shoulder } : nil }

    /// Welche Übungen an welchem Ort zum Tag gehören. Bei vier Trainings pro Woche bekommt damit jeder Muskel 12 bis 20 Sätze.
    static func base(_ focus: Focus, _ place: Place) -> [String] {
        switch (focus, place) {
        case (.push, .home): return ["bench", "pushUpFeet", "dips", "triceps", "dragon", "flutter", "prone"]
        case (.pull, .home): return ["pullUp", "row", "curl", "hammer", "plank", "prone", "wristCurl"]
        // Am Boden drücken lohnt sich erst, wenn es schwerer ist als ein Liegestütz
        case (.push, .dad): return [Rack.dad.reduce(0, +) >= heavy ? "pressDad" : "pushUp", "pushUpFeet", "pushUpClose", "flutter", "plank", "prone"]
        case (.pull, .dad):
            let bar = !Rack.dad.isEmpty
            return ["pullUp", bar ? "rowDad" : "rowDB", bar ? "curlDad" : "curlDB", "hammer", "plank", "prone", "wristCurl"]
        }
    }

    /// kg pro Seite, ab denen sich das Drücken am Boden lohnt
    static let heavy = 12.5

    /// Langhantel bei Papa und dieselbe Übung zuhause. Von dort kommt das erste Gewicht.
    static let twin = ["pressDad": "bench", "rowDad": "row", "curlDad": "curl"]

    /// Geht die Übung an diesem Ort? Bei Papa gibt es keine Kettlebell und keine Dip-Holme, und eine Langhantel erst, wenn ihre Scheiben eingetragen sind.
    static func available(_ id: String, at place: Place) -> Bool {
        if twin[id] != nil { return place == .dad && !Rack.dad.isEmpty }
        return place == .home || !["bench", "floorPress", "row", "curl", "triceps", "dips", "dragon"].contains(id)
    }
}

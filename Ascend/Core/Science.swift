import Foundation

/// Ein Ergebnis aus einer Studie und was Ascend daraus macht
struct Finding: Identifiable, Hashable {
    var id: String
    /// Kurze Überschrift, zum Beispiel „Sätze pro Woche“
    var topic: String
    /// Was die Studie gezeigt hat
    var claim: String
    /// Was die App deshalb tut
    var meaning: String
    /// „Autor Jahr, Zeitschrift“
    var source: String
    /// https://doi.org/… oder die Seite der Fachgesellschaft
    var url: String
}

/// Worauf sich Ascend stützt. Die Listen stehen in ScienceTraining, ScienceFood und ScienceSkin.
enum Science {}

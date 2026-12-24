import Foundation

extension Science {
    /// Warum die Uhr merkt, dass du krank wirst, und wie oft sie danebenliegt. Untersucht wurden nur Erwachsene.
    static let health: [Finding] = [
        Finding(
            id: "ill-alert", topic: "Wie gut das klappt",
            claim: "3318 Erwachsene machten mit. Die Uhr warnte sie, wenn der Puls zwei Nächte hintereinander mindestens vier Schläge höher war als sonst. Von 84 mit Corona bekamen 67 die Warnung, spätestens als sie krank wurden oder positiv getestet waren. Ohne Corona schlug sie trotzdem an etwa einem von 21 Tagen an, oft nach Stress, hartem Sport oder Alkohol.",
            meaning: "Ascend vergleicht dich genauso nur mit dir selbst. Zwei auffällige Nächte hintereinander zählen mehr als eine. Es bleibt eine Schätzung, keine Diagnose.",
            source: "Alavi 2022, Nature Medicine", url: "https://doi.org/10.1038/s41591-021-01593-2"),
        Finding(
            id: "ill-breath", topic: "Puls und Atmung",
            claim: "Fitbit hat die Nächte von 2745 Menschen mit Corona ausgewertet. Wurden sie krank, schlug das Herz schneller und sie atmeten schneller, am deutlichsten war es bei der Atmung. Ein Programm erkannte an den Werten 44\u{00A0}% der kranken Tage. Dabei lag es an einem von zwanzig gesunden Tagen falsch.",
            meaning: "Deshalb schaut Ascend auf beides. Sind Puls und Atem zusammen höher als sonst, kommt die Warnung eher. Ist alles ruhig, kannst du trotzdem krank werden.",
            source: "Natarajan 2020, npj Digital Medicine", url: "https://doi.org/10.1038/s41746-020-00363-7"),
        Finding(
            id: "ill-football", topic: "Nach dem Fußball",
            claim: "17 Fußballerinnen, im Schnitt etwa 22 Jahre alt, trugen nachts einen Pulsmesser. Nach Training am Abend schlug ihr Herz im Schlaf vier Schläge pro Minute schneller als nach freien Tagen, nach Spielen drei.",
            meaning: "Nach dem Fußball warnt Ascend dich erst, wenn dein Puls noch deutlich höher ist als das. Auch nach Krafttraining und sehr kurzen Nächten ist es vorsichtiger und sagt dir, woran es liegen kann.",
            source: "Costa 2019, Chronobiology International", url: "https://doi.org/10.1080/07420528.2018.1545782"),
        Finding(
            id: "ill-flu", topic: "Grippewellen",
            claim: "Forscher haben die Werte von 47.249 Menschen mit Fitbit aus fünf US-Bundesstaaten verglichen. In Wochen, in denen der Ruhepuls bei vielen höher war als sonst, gab es meist auch mehr Arztbesuche mit Grippesymptomen.",
            meaning: "Das geht also nicht nur bei Corona. Für einen einzelnen Menschen ist es aber nur ein Hinweis.",
            source: "Radin 2020, The Lancet Digital Health", url: "https://doi.org/10.1016/S2589-7500(19)30222-5"),
    ]
}
